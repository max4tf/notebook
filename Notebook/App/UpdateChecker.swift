import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class UpdateChecker {
    static let shared = UpdateChecker()

    enum State: Equatable {
        case idle
        case checking
        case downloading(version: String)
        case ready(version: String)
        case upToDate
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var latestVersion: String?

    @ObservationIgnored private var stagedApp: URL?
    @ObservationIgnored private var automaticTask: Task<Void, Never>?
    @ObservationIgnored private var lastCheck: Date?
    @ObservationIgnored private var didWarn = false
    @ObservationIgnored private let releaseURL = URL(string: "https://api.github.com/repos/max4tf/notebook/releases/latest")!

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    var message: String? {
        switch state {
        case .upToDate: "Du hast die neueste Version (\(currentVersion))."
        case .failed(let text): text
        default: nil
        }
    }

    var isReady: Bool {
        if case .ready = state { return true }
        return false
    }

    var canInstall: Bool {
        let path = Bundle.main.bundlePath
        guard !path.contains("/AppTranslocation/"), !path.hasPrefix("/Volumes/") else { return false }
        return FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path)
    }

    func startAutomaticChecks() {
        guard automaticTask == nil else { return }
        automaticTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.checkIfDue()
                try? await Task.sleep(for: .seconds(1800))
            }
        }
    }

    func checkIfDue() {
        if let lastCheck, Date.now.timeIntervalSince(lastCheck) < 900 { return }
        lastCheck = .now
        Task { await check(userInitiated: false) }
    }

    func check(userInitiated: Bool) async {
        switch state {
        case .checking, .downloading, .ready:
            return
        default:
            break
        }
        state = .checking
        do {
            var request = URLRequest(url: releaseURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("Notebook/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw UpdateError.noRelease
            }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let release = try decoder.decode(Release.self, from: data)
            let latest = String(release.tagName.trimmingPrefix("v"))
            latestVersion = latest

            guard Self.isNewer(latest, than: currentVersion) else {
                state = userInitiated ? .upToDate : .idle
                return
            }
            guard let asset = release.assets.first(where: { $0.name.hasSuffix(".dmg") }) else {
                throw UpdateError.noAsset
            }
            guard canInstall else {
                throw UpdateError.notInstallable
            }

            state = .downloading(version: latest)
            stagedApp = try await stage(asset.browserDownloadUrl)
            state = .ready(version: latest)
        } catch {
            var warn = userInitiated
            if case UpdateError.notInstallable = error, !didWarn {
                didWarn = true
                warn = true
            }
            state = warn ? .failed(Self.describe(error)) : .idle
        }
    }

    var isUpToDate: Bool {
        guard let latestVersion else { return false }
        return !Self.isNewer(latestVersion, than: currentVersion)
    }

    func dismissMessage() {
        if message != nil {
            state = .idle
        }
    }

    func installAndRelaunch() {
        install(relaunch: true)
        NSApp.terminate(nil)
    }

    func installOnQuitIfReady() {
        if case .ready = state {
            install(relaunch: false)
        }
    }

    private func install(relaunch: Bool) {
        guard let stagedApp else { return }
        let target = Bundle.main.bundleURL
        let pid = ProcessInfo.processInfo.processIdentifier
        let reopen = relaunch ? "/usr/bin/open \"$2\"" : ""
        let script = """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.3; done
        rm -rf "$2"
        /usr/bin/ditto "$1" "$2"
        rm -rf "$1"
        \(reopen)
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "notebook-update", stagedApp.path, target.path]
        try? process.run()
        self.stagedApp = nil
        state = .idle
    }

    private func stage(_ url: URL) async throws -> URL {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("de.elou.notebook/Update", isDirectory: true)
        try? fileManager.removeItem(at: base)
        try fileManager.createDirectory(at: base, withIntermediateDirectories: true)

        let (temporary, _) = try await URLSession.shared.download(from: url)
        let dmg = base.appendingPathComponent("Notebook.dmg")
        try fileManager.moveItem(at: temporary, to: dmg)

        let mount = base.appendingPathComponent("mount", isDirectory: true)
        try fileManager.createDirectory(at: mount, withIntermediateDirectories: true)
        try await Self.run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noverify", "-mountpoint", mount.path])

        let staged = base.appendingPathComponent("Notebook.app")
        do {
            try await Self.run("/usr/bin/ditto", [mount.appendingPathComponent("Notebook.app").path, staged.path])
        } catch {
            try? await Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"])
            throw error
        }
        try? await Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"])
        try? await Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", staged.path])
        try? fileManager.removeItem(at: dmg)

        guard let bundle = Bundle(url: staged), bundle.bundleIdentifier == Bundle.main.bundleIdentifier else {
            throw UpdateError.invalidBundle
        }
        return staged
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: UpdateError.tool(URL(fileURLWithPath: tool).lastPathComponent))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ version: String) -> [Int] {
            let core = version.split(separator: "-").first.map(String.init) ?? version
            return core.split(separator: ".").map { Int($0) ?? 0 }
        }
        let a = parts(candidate)
        let b = parts(current)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? UpdateError {
            return error.text
        }
        return "Update fehlgeschlagen: \(error.localizedDescription)"
    }
}

private enum UpdateError: Error {
    case noRelease
    case noAsset
    case notInstallable
    case invalidBundle
    case tool(String)

    var text: String {
        switch self {
        case .noRelease: "Auf GitHub wurde noch kein Release gefunden."
        case .noAsset: "Das neueste Release enthält keine DMG-Datei."
        case .notInstallable: "Notebook kann sich hier nicht selbst aktualisieren. Verschieb die App in den Ordner „Programme“ und starte sie neu."
        case .invalidBundle: "Die heruntergeladene Datei ist keine gültige Notebook-App."
        case .tool(let name): "Update fehlgeschlagen (\(name))."
        }
    }
}

private struct Release: Decodable {
    let tagName: String
    let assets: [Asset]

    struct Asset: Decodable {
        let name: String
        let browserDownloadUrl: URL
    }
}
