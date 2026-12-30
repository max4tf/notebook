import AVFoundation

final class Microphone: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "de.elou.notebook.microphone")
    private let lock = NSLock()
    private var samples: [Float] = []
    private var loudest: Float = 0

    func start() -> Bool {
        guard let device = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return false }
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Loudness.rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        queue.async { self.session.startRunning() }
        return true
    }

    func stop() -> [Float] {
        queue.sync { session.stopRunning() }
        return lock.withLock { samples }
    }

    var count: Int { lock.withLock { samples.count } }

    func samples(from start: Int) -> [Float] { lock.withLock { Array(samples.dropFirst(start)) } }

    func takeLevel() -> Float {
        lock.withLock {
            defer { loudest = 0 }
            return loudest
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
        guard count > 0 else { return }
        var part = [Float](repeating: 0, count: count)
        let status = part.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
        guard status == noErr else { return }
        let level = (part.reduce(0) { $0 + $1 * $1 } / Float(count)).squareRoot()
        lock.withLock {
            samples.append(contentsOf: part)
            loudest = max(loudest, level)
        }
    }
}
