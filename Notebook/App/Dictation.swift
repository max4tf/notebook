import AVFoundation
import Observation

@Observable
@MainActor
final class Dictation {
    enum Phase: Equatable {
        case idle, starting, recording, writing, downloading
        case failed(DictationProblem)
    }

    static let bars = 28

    var phase = Phase.idle
    var target: UUID?
    var levels = [CGFloat](repeating: 0, count: Dictation.bars)
    var seconds = 0
    let model = SpeechModel()
    @ObservationIgnored private var hint = ""
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var file: URL?
    @ObservationIgnored private var onText: ((String) -> Void)?
    @ObservationIgnored private var meter: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?

    var isBusy: Bool {
        switch phase {
        case .idle, .failed: false
        default: true
        }
    }

    var canRetry: Bool { file != nil }

    static func join(_ old: String, _ new: String) -> String {
        guard let last = old.last else { return new }
        return last.isWhitespace ? old + new : old + " " + new
    }

    func start(_ key: UUID, hint: String, onText: @escaping (String) -> Void) {
        guard !isBusy else { return }
        discard()
        target = key
        self.onText = onText
        self.hint = hint
        model.start()
        if let file = model.installed { Whisper.shared.prepare(file) }
        phase = .starting
        work = Task {
            let isAllowed = await AVCaptureDevice.requestAccess(for: .audio)
            guard !Task.isCancelled, target == key, phase == .starting else { return }
            guard isAllowed else { return phase = .failed(.microphoneDenied) }
            record()
        }
    }

    private func record() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("diktat-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false
        ]
        guard AVCaptureDevice.default(for: .audio) != nil, let recorder = try? AVAudioRecorder(url: url, settings: settings) else {
            phase = .failed(.noMicrophone)
            return
        }
        recorder.isMeteringEnabled = true
        file = url
        guard recorder.record() else {
            removeFile()
            phase = .failed(.noMicrophone)
            return
        }
        self.recorder = recorder
        levels = Array(repeating: 0, count: Self.bars)
        seconds = 0
        phase = .recording
        meter = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(80))
                guard let self, let recorder = self.recorder else { return }
                recorder.updateMeters()
                let level = max(0, min(1, (CGFloat(recorder.averagePower(forChannel: 0)) + 65) / 55))
                levels = Array(levels.dropFirst()) + [level]
                let now = Int(recorder.currentTime)
                if now != seconds { seconds = now }
            }
        }
    }

    func finish(_ key: UUID) {
        guard target == key else { return }
        if phase == .starting { return discard() }
        guard phase == .recording, let recorder else { return }
        let length = recorder.currentTime
        stopRecorder()
        if length < 0.4 { return discard() }
        write()
    }

    func write() {
        guard let file else { return discard() }
        phase = .writing
        work = Task {
            do {
                let text = try await Transcriber.text(from: file, model: model.installed, hint: hint) { [weak self] in
                    Task { @MainActor in if self?.phase == .writing { self?.phase = .downloading } }
                }
                guard !Task.isCancelled else { return }
                onText?(text)
                discard()
            } catch {
                guard !Task.isCancelled else { return }
                let problem = error as? DictationProblem ?? .failed(error.localizedDescription)
                if problem == .nothingHeard { removeFile() }
                phase = .failed(problem)
            }
        }
    }

    func discard() {
        work?.cancel()
        work = nil
        stopRecorder()
        removeFile()
        onText = nil
        target = nil
        phase = .idle
    }

    private func stopRecorder() {
        meter?.cancel()
        meter = nil
        recorder?.stop()
        recorder = nil
    }

    private func removeFile() {
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
    }
}
