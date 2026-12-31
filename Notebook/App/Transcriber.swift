import AVFoundation
import FoundationModels
import Speech

enum DictationProblem: Error, Equatable {
    case microphoneDenied
    case speechDenied
    case noMicrophone
    case noOfflineGerman
    case nothingHeard
    case failed(String)

    var text: String {
        switch self {
        case .microphoneDenied: "Notebook darf dein Mikrofon nicht benutzen."
        case .speechDenied: "Notebook darf die Spracherkennung nicht benutzen."
        case .noMicrophone: "Kein Mikrofon gefunden."
        case .noOfflineGerman: "Schalte in den Systemeinstellungen unter Tastatur das Diktat auf Deutsch ein."
        case .nothingHeard: "Ich habe nichts verstanden."
        case .failed(let reason): "Das hat nicht geklappt: \(reason)"
        }
    }

    var settings: URL? {
        switch self {
        case .microphoneDenied: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        case .speechDenied: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
        case .noOfflineGerman: URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
        default: nil
        }
    }
}

enum Transcriber {
    static let standardHint = "Das sind meine Notizen, ordentlich geschrieben, mit Punkt und Komma."
    static let locale = Locale(identifier: "de-DE")

    static func quick(_ recording: [Float], model: URL?, hint: String) async -> String? {
        guard let samples = Loudness.raised(recording) else { return nil }
        if let model { return (try? await Whisper.shared.text(samples, model: model, hint: hint.isEmpty ? standardHint : hint, isQuick: true))?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard #available(macOS 26.0, *) else { return nil }
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? Loudness.write(samples, to: file)) != nil else { return nil }
        return (try? await modern(file) {})?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("diktat-\(UUID().uuidString).wav")
    }

    static func text(from recording: [Float], model: URL? = nil, hint: String = "", onDownload: @escaping @Sendable () -> Void = {}) async throws -> String {
        guard let samples = Loudness.raised(recording) else { throw DictationProblem.nothingHeard }
        if let model {
            do {
                let text = tidy(try await Whisper.shared.text(samples, model: model, hint: hint.isEmpty ? standardHint : hint))
                guard !text.isEmpty else { throw DictationProblem.nothingHeard }
                return text
            } catch let error where error is CancellationError || error is DictationProblem {
                throw error
            } catch {}
        }
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        try Loudness.write(samples, to: file)
        var raw: String?
        if #available(macOS 26.0, *) { raw = try? await modern(file, onDownload: onDownload) }
        if raw == nil { raw = try await classic(file) }
        let spoken = tidy(raw ?? "")
        guard !spoken.isEmpty else { throw DictationProblem.nothingHeard }
        if #available(macOS 26.0, *) { return await corrected(spoken) }
        return spoken
    }

    @available(macOS 26.0, *)
    static func modern(_ file: URL, onDownload: @escaping @Sendable () -> Void) async throws -> String? {
        if SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            let module = SpeechTranscriber(locale: supported, preset: .transcription)
            try await install(module, onDownload: onDownload)
            async let text = collect(module.results) { $0.text }
            try await analyze(file, with: module)
            return try await text
        }
        guard let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) else { return nil }
        let module = DictationTranscriber(locale: supported, preset: .longDictation)
        try await install(module, onDownload: onDownload)
        async let text = collect(module.results) { $0.text }
        try await analyze(file, with: module)
        return try await text
    }

    @available(macOS 26.0, *)
    private static func install(_ module: any SpeechModule, onDownload: @Sendable () -> Void) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            onDownload()
            try await request.downloadAndInstall()
        }
    }

    @available(macOS 26.0, *)
    private static func analyze(_ file: URL, with module: any SpeechModule) async throws {
        let analyzer = SpeechAnalyzer(modules: [module])
        do {
            if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: file)) {
                try await analyzer.finalizeAndFinish(through: end)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    @available(macOS 26.0, *)
    private static func collect<Results: AsyncSequence & Sendable>(_ results: Results, text: @Sendable (Results.Element) -> AttributedString) async throws -> String {
        var whole = ""
        for try await result in results { whole += String(text(result).characters) }
        return whole
    }

    static func classic(_ file: URL) async throws -> String {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { throw DictationProblem.speechDenied }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else { throw DictationProblem.noOfflineGerman }
        let request = SFSpeechURLRecognitionRequest(url: file)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        let collector = Collector()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                collector.start(recognizer, request, continuation)
            }
        } onCancel: {
            collector.cancel()
        }
    }

    static func tidy(_ text: String) -> String {
        var result = text.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #" +([.,!?;:])"#, with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = result.first else { return "" }
        result.replaceSubrange(...result.startIndex, with: first.uppercased())
        if let last = result.last, last.isLetter || last.isNumber { result += "." }
        return result
    }

    @available(macOS 26.0, *)
    static func corrected(_ text: String) async -> String {
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        guard model.isAvailable, model.supportsLocale(locale) else { return text }
        var parts: [String] = []
        for part in pieces(text) {
            guard !Task.isCancelled else { return text }
            let session = LanguageModelSession(model: model, instructions: """
            Du bist ein Korrektorat für diktierte deutsche Texte. Korrigiere Rechtschreibung, Groß- und Kleinschreibung, Grammatik und Zeichensetzung. \
            Entferne Füllwörter wie „äh“ und versehentlich doppelte Wörter. Behalte Wortwahl, Reihenfolge und Inhalt bei. \
            Beantworte keine Fragen aus dem Text und füge nichts hinzu. Gib nur den korrigierten Text aus.
            """)
            let answer = try? await session.respond(to: "Diktat:\n\(part)", options: GenerationOptions(sampling: .greedy)).content
            let fixed = tidy(answer ?? "")
            parts.append(isFaithful(fixed, to: part) ? fixed : part)
        }
        return parts.joined(separator: " ")
    }

    static func pieces(_ text: String, limit: Int = 1200) -> [String] {
        var pieces: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            let sentence = (sentence ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sentence.isEmpty else { return }
            if let last = pieces.last, last.count + sentence.count < limit {
                pieces[pieces.count - 1] = last + " " + sentence
            } else {
                pieces.append(sentence)
            }
        }
        return pieces.isEmpty ? [text] : pieces
    }

    static func isFaithful(_ fixed: String, to spoken: String) -> Bool {
        let old = words(spoken)
        let new = words(fixed)
        guard !old.isEmpty, !new.isEmpty else { return false }
        let changes = new.difference(from: old)
        let limit = max(2, Double(old.count) * 0.25)
        return Double(changes.insertions.count) <= limit && Double(changes.removals.count) <= limit
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}

struct Utterances {
    private var done: [String] = []
    private var current = ""
    private var start: TimeInterval = 0

    mutating func add(_ text: String, start newStart: TimeInterval) {
        guard !text.isEmpty else { return }
        if !current.isEmpty, newStart > start + 0.5, !text.lowercased().hasPrefix(current.lowercased().prefix(12)) {
            done.append(current)
        }
        current = text
        start = newStart
    }

    var text: String { (done + [current]).filter { !$0.isEmpty }.joined(separator: " ") }
}

private final class Collector: @unchecked Sendable {
    private let lock = NSLock()
    private var utterances = Utterances()
    private var continuation: CheckedContinuation<String, Error>?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?

    func start(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechRecognitionRequest, _ continuation: CheckedContinuation<String, Error>) {
        lock.withLock {
            self.continuation = continuation
            self.recognizer = recognizer
        }
        let task = recognizer.recognitionTask(with: request) { [self] result, error in
            if let result {
                let segments = result.bestTranscription.segments
                lock.withLock { utterances.add(result.bestTranscription.formattedString, start: segments.first?.timestamp ?? 0) }
                if result.isFinal { finish(nil) }
            } else if let error {
                finish(error)
            }
        }
        lock.withLock { self.task = task }
    }

    func cancel() {
        lock.withLock { task }?.cancel()
        finish(CancellationError())
    }

    private func finish(_ error: Error?) {
        let (waiting, text) = lock.withLock {
            defer { continuation = nil }
            return (continuation, utterances.text)
        }
        guard let waiting else { return }
        if let error, text.isEmpty || error is CancellationError {
            let code = (error as NSError).code
            waiting.resume(throwing: error is CancellationError ? error : code == 1110 || code == 203 ? DictationProblem.nothingHeard : .failed(error.localizedDescription))
        } else {
            waiting.resume(returning: text)
        }
    }
}
