import Foundation
import whisper

final class Whisper: @unchecked Sendable {
    static let shared = Whisper()
    private let queue = DispatchQueue(label: "de.elou.notebook.whisper", qos: .userInitiated)
    private var context: OpaquePointer?
    private var loadedPath = ""
    private var useCount = 0

    private final class Stop: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isSet: Bool { lock.withLock { value } }
        func set() { lock.withLock { value = true } }
    }

    func prepare(_ model: URL) {
        queue.async {
            self.load(model)
            self.unloadLater()
        }
    }

    func text(_ samples: [Float], model: URL, hint: String, isQuick: Bool = false) async throws -> String {
        let stop = Stop()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    defer { self.unloadLater() }
                    if stop.isSet { return continuation.resume(throwing: CancellationError()) }
                    guard self.load(model), let text = self.run(samples, hint: hint, isQuick: isQuick, stop: stop) else {
                        return continuation.resume(throwing: stop.isSet ? CancellationError() : CocoaError(.fileReadCorruptFile))
                    }
                    continuation.resume(returning: text)
                }
            }
        } onCancel: {
            stop.set()
        }
    }

    @discardableResult
    private func load(_ model: URL) -> Bool {
        if context != nil, loadedPath == model.path { return true }
        if let context { whisper_free(context) }
        whisper_log_set({ _, _, _ in }, nil)
        var settings = whisper_context_default_params()
        settings.use_gpu = ProcessInfo.processInfo.environment["NOTEBOOK_CPU"] == nil
        settings.flash_attn = settings.use_gpu
        context = whisper_init_from_file_with_params(model.path, settings)
        loadedPath = model.path
        return context != nil
    }

    private func unloadLater() {
        useCount += 1
        let current = useCount
        queue.asyncAfter(deadline: .now() + 300) {
            guard self.useCount == current, let context = self.context else { return }
            whisper_free(context)
            self.context = nil
        }
    }

    private func run(_ samples: [Float], hint: String, isQuick: Bool, stop: Stop) -> String? {
        guard let context else { return nil }
        var settings = whisper_full_default_params(isQuick ? WHISPER_SAMPLING_GREEDY : WHISPER_SAMPLING_BEAM_SEARCH)
        if isQuick {
            settings.greedy.best_of = 1
            settings.temperature_inc = 0
            settings.no_timestamps = true
        } else {
            settings.beam_search.beam_size = 5
        }
        settings.n_threads = Int32(max(2, min(8, ProcessInfo.processInfo.activeProcessorCount - 2)))
        settings.no_context = true
        settings.carry_initial_prompt = true
        settings.suppress_blank = true
        settings.suppress_nst = true
        settings.print_progress = false
        settings.print_realtime = false
        settings.print_timestamps = false
        settings.print_special = false
        settings.abort_callback = { Unmanaged<Stop>.fromOpaque($0!).takeUnretainedValue().isSet }
        settings.abort_callback_user_data = Unmanaged.passUnretained(stop).toOpaque()
        let padded = samples.count < 20000 ? samples + [Float](repeating: 0, count: 20000 - samples.count) : samples
        let status = "de".withCString { language in
            hint.withCString { prompt in
                settings.language = language
                settings.initial_prompt = hint.isEmpty ? nil : prompt
                return whisper_full(context, settings, padded, Int32(padded.count))
            }
        }
        guard status == 0, !stop.isSet else { return nil }
        let parts = (0..<whisper_full_n_segments(context)).compactMap { index in
            whisper_full_get_segment_text(context, index).map { String(cString: $0) }
        }
        return Self.withoutInventions(parts).joined()
    }

    static func withoutInventions(_ parts: [String]) -> [String] {
        let inventions = ["amara.org", "untertitelung", "untertitel im auftrag", "untertitel von", "untertitel der", "copyright wdr", "swr 20", "vielen dank fürs zuschauen", "vielen dank für's zuschauen", "bis zum nächsten mal."]
        return parts.filter { part in
            let text = part.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return !(text.count < 90 && inventions.contains { text.contains($0) } && !(text.hasPrefix("bis zum") && parts.count > 1))
        }
    }
}
