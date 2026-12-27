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
        if arguments.contains("--notizen-skript") {
            print(AppleNotesBridge.script)
            exit(0)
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
    @State private var sync: NotesSync
    private let updater = UpdateChecker.shared

    init() {
        let store = NotebookStore()
        AppDelegate.store = store
        _store = State(initialValue: store)
        _sync = State(initialValue: NotesSync(store: store))
        _app = State(initialValue: AppModel())
    }

    var body: some Scene {
        Window("Notebook", id: "main") {
            RootView()
                .environment(app)
                .environment(store)
                .environment(sync)
                .environment(updater)
                .frame(minWidth: 1060, minHeight: 640)
                .task {
                    guard !store.isLoaded else { return }
                    await store.openSavedFolder()
                    sync.schedule(after: 1)
                    await updater.checkOnLaunch()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await store.reload(force: false) }
                    sync.schedule(after: 0.5)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                    store.flush()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 880)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Nach Updates suchen …") { Task { await updater.check(userInitiated: true) } }
            }
            CommandGroup(replacing: .newItem) {
                Button("Buch eintragen …") { app.editor = BookEditorTarget() }
                    .keyboardShortcut("n")
                    .disabled(store.folder == nil)
                Button("Neue Notiz") { app.newNote(in: store) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(store.folder == nil)
            }
        }
    }
}
