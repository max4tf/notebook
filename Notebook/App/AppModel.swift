import AppKit
import Observation
import UniformTypeIdentifiers

enum Section: Hashable {
    case books, quotes, notes, todos, assessment, settings
}

struct BookEditorTarget: Identifiable {
    let id = UUID()
    var book: Book?
}

@Observable
@MainActor
final class AppModel {
    var section: Section = .books {
        didSet { openBook = nil }
    }
    var openBook: UUID? {
        didSet { if let openBook { litBook = openBook } }
    }
    var litBook: UUID?
    var openDay: Date?
    var writeRequest = 0
    var handledRequest = 0
    var wantsWriting = false
    var wantsSearch = false
    var query = ""
    var editor: BookEditorTarget?
    static let dailyKey = UUID()
    var editing: [UUID: UUID] = [:]
    var drafts: [UUID: String] = [:]
    var draftPages: [UUID: String] = [:]
    var draftQuotes: [UUID: Bool] = [:]
    var finishing: Book?
    var openChapter: [UUID: String] = [:]
    var asksOthers = false
    var assessmentQuestion: [Bool: AssessmentQuestion] = [:]
    var assessmentPerson: String?
    let dictation = Dictation()
    enum Appearance: String, CaseIterable {
        case system, light, dark

        var title: String {
            switch self {
            case .system: "Wie der Mac"
            case .light: "Hell"
            case .dark: "Dunkel"
            }
        }

        @MainActor func apply() {
            switch self {
            case .system: NSApplication.shared.appearance = nil
            case .light: NSApplication.shared.appearance = NSAppearance(named: .aqua)
            case .dark: NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
            }
        }
    }

    var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "aussehen") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "aussehen")
            appearance.apply()
        }
    }

    var ownerName: String {
        didSet { UserDefaults.standard.set(ownerName, forKey: "name") }
    }

    init() {
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        ownerName = UserDefaults.standard.string(forKey: "name") ?? first
    }

    func search() {
        section = .books
        wantsSearch = true
    }

    func newTodo() {
        section = .todos
        writeRequest += 1
    }

    func writeToday() {
        query = ""
        openDay = nil
        section = .notes
        writeRequest += 1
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
