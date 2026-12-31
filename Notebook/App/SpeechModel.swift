import CryptoKit
import Foundation
import Observation

struct ModelSource: Sendable {
    let name: String
    let hash: String
    let sizeText: String
    let url: URL

    static let dictation = ModelSource(
        name: "ggml-large-v3-turbo-q5_0.bin",
        hash: "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2",
        sizeText: "574 MB",
        url: URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin")!
    )

    var file: URL { SpeechModel.folder.appendingPathComponent(name) }

    func install(_ download: URL) throws {
        let files = FileManager.default
        guard SpeechModel.isValid(download, hash: hash) else { throw CocoaError(.fileReadCorruptFile) }
        try files.createDirectory(at: SpeechModel.folder, withIntermediateDirectories: true)
        try? files.removeItem(at: file)
        try files.moveItem(at: download, to: file)
    }
}

@Observable
@MainActor
final class SpeechModel: NSObject {
    enum State: Equatable {
        case missing, ready
        case loading(Double)
        case checking
        case failed(String)
    }

    let source: ModelSource
    var state = State.missing
    @ObservationIgnored private var session: URLSession?
    @ObservationIgnored private var resumeData: Data?

    nonisolated static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("de.elou.notebook", isDirectory: true)
    }

    static func removeOldVoices() {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("stimmen-supertonic-3"))
        for key in ["stimme", "tempo"] { UserDefaults.standard.removeObject(forKey: key) }
    }

    init(_ source: ModelSource) {
        self.source = source
        super.init()
        if FileManager.default.fileExists(atPath: source.file.path) { state = .ready }
    }

    var installed: URL? { state == .ready ? source.file : nil }

    var isLoading: Bool {
        switch state {
        case .loading, .checking: true
        default: false
        }
    }

    var progressText: String? {
        switch state {
        case .loading(let part): "\(Int(part * 100)) %"
        case .checking: "fast fertig"
        default: nil
        }
    }

    func start(onAnyNetwork: Bool = false) {
        guard !isLoading, state != .ready else { return }
        if FileManager.default.fileExists(atPath: source.file.path) {
            state = .ready
            return
        }
        state = .loading(0)
        let settings = URLSessionConfiguration.default
        settings.allowsExpensiveNetworkAccess = onAnyNetwork
        settings.allowsConstrainedNetworkAccess = onAnyNetwork
        settings.waitsForConnectivity = !onAnyNetwork
        settings.timeoutIntervalForResource = 6 * 60 * 60
        let session = URLSession(configuration: settings, delegate: self, delegateQueue: nil)
        self.session = session
        if let resumeData {
            session.downloadTask(withResumeData: resumeData).resume()
        } else {
            session.downloadTask(with: source.url).resume()
        }
        resumeData = nil
    }

    private func end(_ state: State) {
        self.state = state
        session?.finishTasksAndInvalidate()
        session = nil
    }

    private func fail(_ error: Error) {
        guard isLoading else { return }
        resumeData = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        end(.failed(error.localizedDescription))
    }

    nonisolated static func isValid(_ file: URL, hash: String) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        var digest = SHA256()
        while let part = autoreleasepool(invoking: { try? handle.read(upToCount: 4 << 20) }), !part.isEmpty { digest.update(data: part) }
        return digest.finalize().map { String(format: "%02x", $0) }.joined() == hash
    }
}

extension SpeechModel: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let part = (Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) * 100).rounded(.down) / 100
        Task { @MainActor in
            if case .loading(let old) = state, part > old { state = .loading(part) }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        Task { @MainActor in if isLoading { state = .checking } }
        do {
            try source.install(location)
            Task { @MainActor in end(.ready) }
        } catch {
            Task { @MainActor in fail(error) }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        Task { @MainActor in fail(error) }
    }
}
