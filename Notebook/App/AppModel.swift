import AppKit
import Observation
import UniformTypeIdentifiers

enum Section: Hashable {
    case all, reading, done, notes, storage
}

struct BookEditorTarget: Identifiable {
    let id = UUID()
    var book: Book?
}

@Observable
@MainActor
final class AppModel {
    var section: Section = .all {
        didSet { openBook = nil }
    }
    var openBook: UUID?
    var openNote: UUID?
    var query = ""
    var editor: BookEditorTarget?
    var drafts: [UUID: String] = [:]
    var draftPages: [UUID: String] = [:]
    var ownerName: String {
        didSet { UserDefaults.standard.set(ownerName, forKey: "name") }
    }

    init() {
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        ownerName = UserDefaults.standard.string(forKey: "name") ?? first
    }

    func newNote(in store: NotebookStore) {
        query = ""
        section = .notes
        if let empty = store.notes.first(where: { $0.title.isEmpty && $0.text.isEmpty }) {
            openNote = empty.id
            return
        }
        let note = Note()
        store.put(note)
        openNote = note.id
    }

    static func chooseImage() -> Data? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Cover auswählen"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return try? Data(contentsOf: url)
    }

    static func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Ordner verwenden"
        if FileManager.default.fileExists(atPath: Folder.iCloudDrive.path) { panel.directoryURL = Folder.iCloudDrive }
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}
