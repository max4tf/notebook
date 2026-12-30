import AVFoundation

enum Loudness {
    static let rate = 16000.0

    static func samples(from url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: file.processingFormat, to: format) else { throw CocoaError(.fileReadCorruptFile) }
        var result: [Float] = []
        var isDone = false
        while !isDone {
            guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16000) else { throw CocoaError(.fileReadCorruptFile) }
            var problem: NSError?
            let status = converter.convert(to: output, error: &problem) { count, state in
                guard file.framePosition < file.length, let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count),
                      (try? file.read(into: input, frameCount: count)) != nil, input.frameLength > 0 else {
                    state.pointee = .endOfStream
                    return nil
                }
                state.pointee = .haveData
                return input
            }
            if let problem { throw problem }
            if let data = output.floatChannelData { result.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(output.frameLength))) }
            isDone = status == .endOfStream || status == .error
        }
        return result
    }

    static func raised(_ input: [Float]) -> [Float]? {
        var output = highPass(input)
        let levels = stride(from: 0, to: output.count, by: 480).map { start -> Float in
            let part = output[start..<min(start + 480, output.count)]
            return (part.reduce(0) { $0 + $1 * $1 } / Float(part.count)).squareRoot()
        }.sorted()
        guard !levels.isEmpty else { return nil }
        let speech = levels[min(levels.count - 1, levels.count * 9 / 10)]
        guard speech > 0.00004 else { return nil }
        let gain = min(300, max(0.5, 0.1 / speech))
        for index in output.indices {
            let value = output[index] * gain
            output[index] = abs(value) < 0.7 ? value : (value < 0 ? -1 : 1) * (0.7 + 0.29 * tanhf((abs(value) - 0.7) / 0.29))
        }
        return output
    }

    static func pause(in samples: [Float]) -> Int? {
        let second = Int(rate)
        guard samples.count >= second * 18 else { return nil }
        let width = second * 3 / 10
        var best = (start: second * 8, energy: Float.infinity)
        for start in stride(from: second * 8, to: samples.count - second, by: width / 3) {
            let energy = samples[start..<start + width].reduce(0) { $0 + $1 * $1 }
            if energy < best.energy { best = (start, energy) }
        }
        return best.start + width / 2
    }

    private static func highPass(_ input: [Float]) -> [Float] {
        let factor = Float(exp(-2 * Double.pi * 70 / rate))
        var last: Float = 0
        var value: Float = 0
        return input.map { sample in
            value = factor * (value + sample - last)
            last = sample
            return value
        }
    }

    static func write(_ samples: [Float], to url: URL) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(max(1, samples.count))),
              let data = buffer.floatChannelData else { throw CocoaError(.fileWriteUnknown) }
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { data[0].update(from: base, count: samples.count) }
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        try file.write(from: buffer)
    }
}
