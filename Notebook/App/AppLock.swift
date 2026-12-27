import AppKit
import LocalAuthentication
import Observation

@Observable
@MainActor
final class AppLock {
    private static let key = "sperre"

    private(set) var isEnabled: Bool
    private(set) var isLocked = false
    private(set) var isAuthenticating = false
    private(set) var errorText: String?

    @ObservationIgnored private let available: () -> Bool
    @ObservationIgnored private let authenticate: (String) async throws -> Bool
    @ObservationIgnored private var needsPrompt = true
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(
        isEnabled: Bool? = nil,
        available: @escaping () -> Bool = AppLock.systemAvailable,
        authenticate: @escaping (String) async throws -> Bool = AppLock.systemAuthenticate
    ) {
        self.isEnabled = isEnabled ?? (UserDefaults.standard.object(forKey: Self.key) as? Bool) ?? true
        self.available = available
        self.authenticate = authenticate
        isLocked = self.isEnabled && available()
    }

    nonisolated static func systemAvailable() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    nonisolated static func systemAuthenticate(_ reason: String) async throws -> Bool {
        try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }

    var isAvailable: Bool { available() }

    func observeSystem() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lock() }
            })
        }
        observers.append(DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lock() }
        })
    }

    func lock() {
        guard isEnabled, !isLocked, available() else { return }
        errorText = nil
        needsPrompt = true
        isLocked = true
    }

    func resignedActive() {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            self?.lock()
        }
    }

    func becameActive() {
        timer?.cancel()
        if isLocked, needsPrompt { Task { await unlock() } }
    }

    func unlock() async {
        guard isLocked else { return }
        needsPrompt = false
        if await confirm("deine Bücher und Notizen öffnen") { isLocked = false }
    }

    func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled, await confirm(enabled ? "die Sperre einschalten" : "die Sperre ausschalten") else { return }
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.key)
    }

    private func confirm(_ reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        errorText = nil
        do {
            return try await authenticate(reason)
        } catch {
            let quiet: [LAError.Code] = [.userCancel, .systemCancel, .appCancel]
            if let code = (error as? LAError)?.code, quiet.contains(code) { return false }
            errorText = error.localizedDescription
            return false
        }
    }
}
