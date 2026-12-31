import AVFoundation
import Observation

@Observable
@MainActor
final class Dictation {
    enum Phase: Equatable {
        case idle, starting, recording, writing, downloading
        case failed(DictationProblem)
    }

    static let bars = 34

    var phase = Phase.idle
    var target: UUID?
    var live = ""
    var levels = [CGFloat](repeating: 0, count: Dictation.bars)
    var seconds = 0
    let model = SpeechModel(.dictation)
    @ObservationIgnored private var hint = ""
    @ObservationIgnored private var microphone: Microphone?
    @ObservationIgnored private var recording: [Float]?
    @ObservationIgnored private var onText: ((String) -> Void)?
    @ObservationIgnored private var meter: Task<Void, Never>?
    @ObservationIgnored private var follower: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?

    var isBusy: Bool {
        switch phase {
        case .idle, .failed: false
        default: true
        }
    }

    var canRetry: Bool { recording != nil }

    func isShowing(_ key: UUID) -> Bool { target == key && isBusy }

    static func join(_ old: String, _ new: String) -> String {
        guard let last = old.last else { return new }
        return last.isWhitespace || new.isEmpty ? old + new : old + " " + new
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
        let microphone = Microphone()
        guard microphone.start() else { return phase = .failed(.noMicrophone) }
        self.microphone = microphone
        levels = Array(repeating: 0, count: Self.bars)
        seconds = 0
        phase = .recording
        meter = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(90))
                guard let self, !Task.isCancelled else { return }
                let decibels = 20 * log10(max(microphone.takeLevel(), 0.000001))
                levels = Array(levels.dropFirst()) + [max(0, min(1, CGFloat(decibels + 58) / 45))]
                let now = microphone.count / Int(Loudness.rate)
                if now != seconds { seconds = now }
            }
        }
        follower = Task { [weak self] in await self?.follow(microphone) }
    }

    private func follow(_ microphone: Microphone) async {
        var settled = ""
        var offset = 0
        var seen = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(300))
            let count = microphone.count
            guard !Task.isCancelled, count - seen > 11000 else { continue }
            seen = count
            var window = microphone.samples(from: offset)
            let cut = Loudness.pause(in: window)
            if let cut { window = Array(window.prefix(cut)) }
            guard let text = await Transcriber.quick(window, model: model.installed, hint: Self.join(hint, String(settled.suffix(200)))), !Task.isCancelled else { continue }
            let whole = Self.join(settled, text)
            if let cut {
                settled = whole
                offset += cut
                seen = 0
            }
            if !whole.isEmpty { live = whole }
        }
    }

    func finish(_ key: UUID) {
        guard target == key else { return }
        if phase == .starting { return discard() }
        guard phase == .recording, let microphone else { return }
        let samples = microphone.stop()
        stopRecording()
        if Double(samples.count) < Loudness.rate * 0.4 { return discard() }
        recording = samples
        write()
    }

    func write() {
        guard let recording else { return discard() }
        phase = .writing
        work = Task {
            do {
                let text = try await Transcriber.text(from: recording, model: model.installed, hint: hint) { [weak self] in
                    Task { @MainActor in if self?.phase == .writing { self?.phase = .downloading } }
                }
                guard !Task.isCancelled else { return }
                onText?(text)
                discard()
            } catch {
                guard !Task.isCancelled else { return }
                let problem = error as? DictationProblem ?? .failed(error.localizedDescription)
                if problem == .nothingHeard { self.recording = nil }
                phase = .failed(problem)
            }
        }
    }

    func discard() {
        work?.cancel()
        work = nil
        _ = microphone?.stop()
        stopRecording()
        recording = nil
        onText = nil
        target = nil
        live = ""
        phase = .idle
    }

    private func stopRecording() {
        meter?.cancel()
        follower?.cancel()
        meter = nil
        follower = nil
        microphone = nil
    }
}
