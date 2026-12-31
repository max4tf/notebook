import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var store: NotebookStore?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        Self.store?.flush()
        UpdateChecker.shared.installOnQuitIfReady()
    }
}

@main
enum Main {
    @MainActor
    static func main() {
        Theme.registerFonts()
        let arguments = CommandLine.arguments
        if arguments.contains("--selftest") { SelfTest.run() }
        if let index = arguments.firstIndex(of: "--speech"), arguments.indices.contains(index + 1) {
            SelfTest.speech(URL(fileURLWithPath: arguments[index + 1]))
        }
        if let index = arguments.firstIndex(of: "--screenshots"), arguments.indices.contains(index + 1) {
            Screenshots.run(to: URL(fileURLWithPath: arguments[index + 1], isDirectory: true))
        }
        NotebookApp.main()
    }
}

struct NotebookApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var app: AppModel
    @State private var store: NotebookStore
    @State private var lock = AppLock()
    private let updater = UpdateChecker.shared

    init() {
        let store = NotebookStore()
        AppDelegate.store = store
        _store = State(initialValue: store)
        _app = State(initialValue: AppModel())
    }

    var body: some Scene {
        Window("Notebook", id: "main") {
            RootView()
                .environment(app)
                .environment(store)
                .environment(updater)
                .environment(lock)
                .frame(minWidth: 1060, minHeight: 640)
                .task {
                    guard !store.isLoaded else { return }
                    app.appearance.apply()
                    lock.observeSystem()
                    lock.becameActive()
                    await store.openSavedFolder()
                    updater.startAutomaticChecks()
                    SpeechModel.removeOldVoices()
                    app.dictation.model.start()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await store.reload(force: false) }
                    updater.checkIfDue()
                    lock.becameActive()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                    store.flush()
                    lock.resignedActive()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 880)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Nach Updates suchen …") { Task { await updater.check(userInitiated: true) } }
            }
            CommandGroup(replacing: .textEditing) {
                Button("Suchen") { app.search() }
                    .keyboardShortcut("f")
                    .disabled(store.folder == nil || lock.isLocked)
            }
            CommandGroup(before: .appTermination) {
                Button("Notebook sperren") { lock.lock() }
                    .keyboardShortcut("l")
                    .disabled(!lock.isEnabled || lock.isLocked)
            }
            CommandGroup(replacing: .newItem) {
                Button("Buch eintragen …") { app.editor = BookEditorTarget() }
                    .keyboardShortcut("n")
                    .disabled(store.folder == nil || lock.isLocked)
                Button("Neue Notiz") { app.writeToday() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(store.folder == nil || lock.isLocked)
                Button("Neues Todo") { app.newTodo() }
                    .keyboardShortcut("t")
                    .disabled(store.folder == nil || lock.isLocked)
            }
        }
    }
}
