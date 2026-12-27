import CryptoKit
import Foundation
import Observation

enum NotesHTML {
    static func render(_ note: Note) -> String {
        "<h1>\(escape(note.displayTitle))</h1>" + lines(note.text)
    }

    static func render(_ book: Book) -> String {
        var html = "<h1>\(escape(book.title))</h1>"
        if !book.author.isEmpty { html += "<div>\(escape(book.author))</div>" }
        for note in book.sortedNotes {
            html += "<div><br></div><div><b>\(escape(heading(note)))</b></div>" + lines(note.text)
        }
        return html
    }

    static func heading(_ note: BookNote) -> String {
        (note.page.isEmpty ? "" : "Seite \(note.page), ") + DateText.long(note.date)
    }

    private static func lines(_ text: String) -> String {
        text.components(separatedBy: "\n").map { "<div>\($0.isEmpty ? "<br>" : escape($0))</div>" }.joined()
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func contentLines(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\u{FFFC}", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func parse(_ text: String) -> (title: String, text: String) {
        var lines = text.replacingOccurrences(of: "\u{FFFC}", with: "").components(separatedBy: .newlines)
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        let title = lines.isEmpty ? "" : lines.removeFirst().trimmingCharacters(in: .whitespaces)
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        return (title, lines.joined(separator: "\n"))
    }
}

@Observable
@MainActor
final class NotesSync {
    struct Link: Codable {
        var remoteID: String
        var modified: Double
        var hash: String
        var text: String
        var isDetached = false
    }

    private struct Saved: Codable {
        var folder: NotesFolder
        var root: String
        var links: [String: Link] = [:]
        var deletions: [String] = []
    }

    private(set) var folder: NotesFolder?
    private(set) var isSyncing = false
    private(set) var lastSync: Date?
    private(set) var errorText: String?

    @ObservationIgnored private let store: NotebookStore
    @ObservationIgnored private let bridge: NotesBridge
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private var saved: Saved?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var again = false

    nonisolated static var defaultStateURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("de.elou.notebook/apple-notizen.json")
    }

    init(store: NotebookStore, bridge: NotesBridge = AppleNotesBridge(), stateURL: URL = NotesSync.defaultStateURL) {
        self.store = store
        self.bridge = bridge
        self.stateURL = stateURL
        if let data = try? Data(contentsOf: stateURL), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            self.saved = saved
            folder = saved.folder
        }
        store.onChange = { [weak self] in self?.schedule() }
        store.onDelete = { [weak self] id in self?.deleted(id) }
    }

    func availableFolders() async throws -> [NotesFolder] { try await bridge.folders() }
    func createFolder(_ name: String) async throws -> NotesFolder { try await bridge.createFolder(name) }

    func connect(_ folder: NotesFolder) async {
        guard let root = store.folder?.root.path else { return }
        if saved?.folder.id != folder.id || saved?.root != root {
            saved = Saved(folder: folder, root: root)
        }
        self.folder = folder
        persist()
        await sync()
    }

    func disconnect() {
        pending?.cancel()
        saved = nil
        folder = nil
        lastSync = nil
        errorText = nil
        try? FileManager.default.removeItem(at: stateURL)
    }

    func schedule(after seconds: Double = 2) {
        guard saved != nil else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            Task { await self?.sync() }
        }
    }

    private func deleted(_ id: UUID) {
        guard let link = saved?.links.removeValue(forKey: id.uuidString) else { return }
        if !link.isDetached { saved?.deletions.append(link.remoteID) }
        persist()
    }

    private func persist() {
        guard let saved, let data = try? JSONEncoder().encode(saved) else { return }
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: stateURL, options: .atomic)
    }

    func sync() async {
        guard let saved, saved.root == store.folder?.root.path, store.isLoaded else { return }
        guard !isSyncing else {
            again = true
            return
        }
        isSyncing = true
        do {
            try await run(saved.folder.id)
            errorText = nil
            lastSync = .now
        } catch {
            errorText = error.localizedDescription
        }
        persist()
        store.flush()
        isSyncing = false
        if again {
            again = false
            schedule()
        }
    }

    private func isCurrent(_ folderID: String) -> Bool { saved?.folder.id == folderID }

    private func run(_ folderID: String) async throws {
        var remote = Dictionary(try await bridge.list(folder: folderID).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        guard isCurrent(folderID) else { return }

        for id in saved?.deletions ?? [] {
            if remote[id] != nil {
                try await bridge.delete(id)
                remote[id] = nil
            }
            guard isCurrent(folderID) else { return }
            saved?.deletions.removeAll { $0 == id }
        }

        for id in store.books.map(\.id) + store.notes.map(\.id) {
            try await syncItem(id, folderID: folderID, remote: remote)
            guard isCurrent(folderID) else { return }
        }

        let linked = Set((saved?.links.values.map(\.remoteID) ?? []) + (saved?.deletions ?? []))
        for item in remote.values.sorted(by: { $0.modified < $1.modified }) where !linked.contains(item.id) && !item.locked {
            let detail = try await bridge.detail(item.id)
            guard isCurrent(folderID) else { return }
            let parsed = NotesHTML.parse(detail.text)
            guard !parsed.title.isEmpty || !parsed.text.isEmpty else { continue }
            let note = Note(title: parsed.title, text: parsed.text, modified: Date(timeIntervalSince1970: detail.modified / 1000))
            store.put(note)
            link(note.id, detail, html: NotesHTML.render(note))
        }
    }

    private func html(_ id: UUID) -> String? {
        if let book = store.book(id) { return NotesHTML.render(book) }
        if let note = store.note(id) { return NotesHTML.render(note) }
        return nil
    }

    private func hash(_ html: String) -> String {
        SHA256.hash(data: Data(html.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func link(_ id: UUID, _ detail: RemoteDetail, html: String) {
        guard store.book(id) != nil || store.note(id) != nil else {
            saved?.deletions.append(detail.id)
            return
        }
        saved?.links[id.uuidString] = Link(remoteID: detail.id, modified: detail.modified, hash: hash(html), text: detail.text)
        persist()
    }

    private func syncItem(_ id: UUID, folderID: String, remote: [String: RemoteNote]) async throws {
        guard var html = self.html(id) else { return }
        if let note = store.note(id), note.title.isEmpty, note.text.isEmpty { return }

        guard let link = saved?.links[id.uuidString] else {
            let title = store.book(id)?.title ?? store.note(id)?.displayTitle ?? ""
            let taken = Set(saved?.links.values.map(\.remoteID) ?? [])
            for candidate in remote.values where candidate.name == title && !candidate.locked && !taken.contains(candidate.id) {
                let detail = try await bridge.detail(candidate.id)
                if NotesHTML.contentLines(detail.text) == expectedLines(id) {
                    self.link(id, detail, html: html)
                    return
                }
            }
            let created = try await bridge.create(folder: folderID, html: html)
            guard isCurrent(folderID) else { return }
            self.link(id, created, html: html)
            return
        }

        let localChanged = link.hash != hash(html)
        guard let current = remote[link.remoteID] else {
            if localChanged {
                let created = try await bridge.create(folder: folderID, html: html)
                guard isCurrent(folderID) else { return }
                self.link(id, created, html: html)
            } else {
                saved?.links[id.uuidString]?.isDetached = true
            }
            return
        }
        guard !current.locked, localChanged || current.modified != link.modified else { return }

        let detail = try await bridge.detail(link.remoteID)
        guard isCurrent(folderID), self.html(id) == html else {
            again = true
            return
        }
        let remoteChanged = NotesHTML.contentLines(detail.text) != NotesHTML.contentLines(link.text)
        var push = localChanged

        if remoteChanged {
            if store.book(id) != nil {
                let known = Set(NotesHTML.contentLines(link.text) + expectedLines(id))
                let added = NotesHTML.contentLines(detail.text).filter { !known.contains($0) }
                if !added.isEmpty {
                    store.editBook(id) { $0.notes.append(BookNote(text: added.joined(separator: "\n"))) }
                }
                push = true
            } else if localChanged {
                let parsed = NotesHTML.parse(detail.text)
                store.put(Note(title: parsed.title + " (aus Apple Notizen)", text: parsed.text))
            } else {
                let parsed = NotesHTML.parse(detail.text)
                store.editNote(id) {
                    $0.title = parsed.title
                    $0.text = parsed.text
                }
            }
            html = self.html(id) ?? html
        }

        if push, detail.attachments == 0 {
            let updated = try await bridge.update(link.remoteID, html: html)
            guard isCurrent(folderID) else { return }
            self.link(id, updated, html: html)
        } else {
            self.link(id, detail, html: html)
        }
    }

    private func expectedLines(_ id: UUID) -> [String] {
        if let book = store.book(id) {
            return NotesHTML.contentLines(([book.title, book.author] + book.sortedNotes.flatMap { [NotesHTML.heading($0), $0.text] }).joined(separator: "\n"))
        }
        if let note = store.note(id) {
            return NotesHTML.contentLines(note.displayTitle + "\n" + note.text)
        }
        return []
    }
}
