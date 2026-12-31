import Foundation
import SherpaOnnx

struct Voice: Identifiable, Equatable {
    let id: Int
    let name: String
    let detail: String

    static let all = [
        Voice(id: 0, name: "Lena", detail: "Frau, hell"),
        Voice(id: 1, name: "Mia", detail: "Frau, hell"),
        Voice(id: 2, name: "Clara", detail: "Frau, mittel"),
        Voice(id: 3, name: "Hanna", detail: "Frau, hell und zügig"),
        Voice(id: 4, name: "Greta", detail: "Frau, tief"),
        Voice(id: 5, name: "Jonas", detail: "Mann, hell"),
        Voice(id: 6, name: "Paul", detail: "Mann, tief"),
        Voice(id: 7, name: "Emil", detail: "Mann, tief und zügig"),
        Voice(id: 8, name: "Anton", detail: "Mann, hell"),
        Voice(id: 9, name: "Theo", detail: "Mann, tief")
    ]

    static func named(_ id: Int) -> Voice { all.first { $0.id == id } ?? all[0] }
}

final class Speaker: @unchecked Sendable {
    static let shared = Speaker()
    private let queue = DispatchQueue(label: "de.elou.notebook.speaker", qos: .userInitiated)
    private var engine: OpaquePointer?
    private var useCount = 0

    func wave(_ text: String, voice: Int, speed: Double, folder: URL) async -> Data? {
        await withCheckedContinuation { continuation in
            queue.async {
                defer { self.unloadLater() }
                continuation.resume(returning: self.load(folder) ? self.generate(text, voice: voice, speed: speed) : nil)
            }
        }
    }

    private func load(_ folder: URL) -> Bool {
        if engine != nil { return true }
        var strings: [UnsafeMutablePointer<CChar>?] = []
        defer { strings.forEach { free($0) } }
        func text(_ value: String) -> UnsafePointer<CChar>? {
            let copy = strdup(value)
            strings.append(copy)
            return UnsafePointer(copy)
        }
        func path(_ name: String) -> UnsafePointer<CChar>? { text(folder.appendingPathComponent(name).path) }
        var settings = SherpaOnnxOfflineTtsConfig()
        settings.model.supertonic.duration_predictor = path("duration_predictor.int8.onnx")
        settings.model.supertonic.text_encoder = path("text_encoder.int8.onnx")
        settings.model.supertonic.vector_estimator = path("vector_estimator.int8.onnx")
        settings.model.supertonic.vocoder = path("vocoder.int8.onnx")
        settings.model.supertonic.tts_json = path("tts.json")
        settings.model.supertonic.unicode_indexer = path("unicode_indexer.bin")
        settings.model.supertonic.voice_style = path("voice.bin")
        settings.model.num_threads = Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))
        settings.model.provider = text("cpu")
        settings.max_num_sentences = 1
        settings.silence_scale = 0.2
        engine = SherpaOnnxCreateOfflineTts(&settings)
        return engine != nil
    }

    private func generate(_ text: String, voice: Int, speed: Double) -> Data? {
        guard let engine else { return nil }
        var settings = SherpaOnnxGenerationConfig()
        settings.sid = Int32(voice)
        settings.speed = Float(speed)
        settings.num_steps = 8
        settings.silence_scale = 0.2
        let audio = #"{"lang": "de"}"#.withCString { extra in
            settings.extra = extra
            return SherpaOnnxOfflineTtsGenerateWithConfig(engine, text, &settings, nil, nil)
        }
        guard let audio else { return nil }
        defer { SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio) }
        guard audio.pointee.n > 0, let samples = audio.pointee.samples else { return nil }
        return Self.wave(UnsafeBufferPointer(start: samples, count: Int(audio.pointee.n)), rate: Int(audio.pointee.sample_rate))
    }

    private func unloadLater() {
        useCount += 1
        let current = useCount
        queue.asyncAfter(deadline: .now() + 300) {
            guard self.useCount == current, let engine = self.engine else { return }
            SherpaOnnxDestroyOfflineTts(engine)
            self.engine = nil
        }
    }

    static func wave(_ samples: UnsafeBufferPointer<Float>, rate: Int) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func add<Number: FixedWidthInteger>(_ value: Number) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8)
        add(UInt32(36 + samples.count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        add(UInt32(16))
        add(UInt16(1))
        add(UInt16(1))
        add(UInt32(rate))
        add(UInt32(rate * 2))
        add(UInt16(2))
        add(UInt16(16))
        data.append(contentsOf: "data".utf8)
        add(UInt32(samples.count * 2))
        for sample in samples { add(Int16(max(-1, min(1, sample)) * 32767)) }
        return data
    }
}
