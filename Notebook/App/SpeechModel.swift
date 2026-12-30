import CryptoKit
import Foundation
import Observation

@Observable
@MainActor
final class SpeechModel: NSObject {
    enum State: Equatable {
        case missing, ready
        case loading(Double)
        case checking
        case failed(String)
    }

    nonisolated static let name = "ggml-large-v3-q5_0.bin"
    nonisolated static let hash = "d75795ecff3f83b5faa89d1900604ad8c780abd5739fae406de19f23ecd98ad1"
    nonisolated static let sizeText = "1,1 GB"
    nonisolated static let source = URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(name)")!

    var state = State.missing
    @ObservationIgnored private var session: URLSession?
    @ObservationIgnored private var resumeData: Data?

    nonisolated static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("de.elou.notebook", isDirectory: true)
    }

    nonisolated static var file: URL { folder.appendingPathComponent(name) }

    var installed: URL? { state == .ready ? Self.file : nil }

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
        if FileManager.default.fileExists(atPath: Self.file.path) {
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
            session.downloadTask(with: Self.source).resume()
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
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            guard Self.isValid(location, hash: Self.hash) else { throw CocoaError(.fileReadCorruptFile) }
            try? FileManager.default.removeItem(at: Self.file)
            try FileManager.default.moveItem(at: location, to: Self.file)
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
