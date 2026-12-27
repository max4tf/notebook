import SwiftUI

struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        VStack(spacing: 34) {
            ClosedNotebook()
            Button { Task { await lock.unlock() } } label: {
                Label("Entsperren", systemImage: "touchid").frame(width: 200)
            }
            .buttonStyle(FilledButton(height: 52))
            .disabled(lock.isAuthenticating)
            Text(lock.errorText ?? "Mit Touch ID oder deinem Mac-Passwort").foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
