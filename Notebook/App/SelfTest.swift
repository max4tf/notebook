import AppKit
import SwiftUI

actor FakeNotes: NotesBridge {
    struct Item { var html: String; var text: String; var modified: Double; var attachments = 0 }
    var items: [String: Item] = [:]
    var clock = 1000.0
    var counter = 0
    var writes = 0

    private func plain(_ html: String) -> String {
        html.replacingOccurrences(of: "<div><br></div>", with: "\n")
            .replacingOccurrences(of: "</(div|h1)>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
    }

    private func tick() -> Double { clock += 1; return clock }

    func folders() -> [NotesFolder] { [NotesFolder(id: "f", name: "Test", account: "iCloud")] }
    func createFolder(_ name: String) -> NotesFolder { NotesFolder(id: "f", name: name, account: "iCloud") }
    func list(folder: String) -> [RemoteNote] {
        items.map { RemoteNote(id: $0.key, name: NotesHTML.parse($0.value.text).title, modified: $0.value.modified, locked: false) }
    }
    func detail(_ id: String) throws -> RemoteDetail {
        guard let item = items[id] else { throw NotesError(text: "fehlt") }
        return RemoteDetail(id: id, modified: item.modified, text: item.text, attachments: item.attachments)
    }
    func create(folder: String, html: String) throws -> RemoteDetail {
        counter += 1
        writes += 1
        items["n\(counter)"] = Item(html: html, text: plain(html), modified: tick())
        return try detail("n\(counter)")
    }
    func update(_ id: String, html: String) throws -> RemoteDetail {
        writes += 1
        items[id] = Item(html: html, text: plain(html), modified: tick())
        return try detail(id)
    }
    func delete(_ id: String) { items[id] = nil }

    func add(_ text: String) { counter += 1; items["n\(counter)"] = Item(html: "", text: text, modified: tick()) }
    func edit(_ title: String, _ change: (String) -> String) {
        for (id, item) in items where NotesHTML.parse(item.text).title == title {
            items[id]?.text = change(item.text)
            items[id]?.modified = tick()
        }
    }
    func attach(_ title: String) {
        for (id, item) in items where NotesHTML.parse(item.text).title == title { items[id]?.attachments = 1 }
    }
    func text(_ title: String) -> String? { items.values.first { NotesHTML.parse($0.text).title == title }?.text }
    func remove(_ title: String) { items = items.filter { NotesHTML.parse($0.value.text).title != title } }
    var count: Int { items.count }
}

@MainActor
enum SelfTest {
    private static var failures = 0

    private static func check(_ condition: Bool, _ name: String) {
        print((condition ? "ok      " : "FEHLER  ") + name)
        if !condition { failures += 1 }
    }

    static func run() -> Never {
        Task {
            format()
            await storage()
            await notes()
            print(failures == 0 ? "Alle Tests bestanden" : "\(failures) Tests fehlgeschlagen")
            exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
        exit(1)
    }

    static func runAppleNotes() -> Never {
        Task {
            do {
                try await appleNotes()
            } catch {
                check(false, "Apple Notizen: \(error.localizedDescription)")
            }
            exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
        exit(1)
    }

    private static func appleNotes() async throws {
        let bridge = AppleNotesBridge()
        let folder = try await bridge.createFolder("Notebook-Test")
        check(try await bridge.folders().contains { $0.id == folder.id }, "Echt: Ordner angelegt")
        let root = temporary()
        let store = NotebookStore()
        await store.open(root, remember: false)
        let book = Book(title: "Momo", author: "Ende", notes: [BookNote(page: "4", text: "Zeit & <Blumen>\n\nzweiter Absatz")])
        let note = Note(title: "Idee", text: "eins\n\nzwei")
        store.put(book)
        store.put(note)
        let sync = NotesSync(store: store, bridge: bridge, stateURL: root.appendingPathComponent("s.json"))
        await sync.connect(folder)
        check(sync.errorText == nil, "Echt: Abgleich \(sync.errorText ?? "")")
        var list = try await bridge.list(folder: folder.id)
        check(Set(list.map(\.name)) == ["Momo", "Idee"], "Echt: Titel \(list.map(\.name))")
        for item in list { print("TEXT " + (try await bridge.detail(item.id).text.debugDescription)) }
        await sync.sync()
        let after = try await bridge.list(folder: folder.id)
        check(after.map(\.modified).sorted() == list.map(\.modified).sorted(), "Echt: zweiter Abgleich ändert nichts")
        if let idea = list.first(where: { $0.name == "Idee" }) {
            _ = try await bridge.update(idea.id, html: "<h1>Idee</h1><div>eins</div><div><br></div><div>drei</div>")
            await sync.sync()
            check(store.note(note.id)?.text == "eins\n\ndrei", "Echt: Änderung kommt zurück \(store.note(note.id)?.text.debugDescription ?? "")")
        }
        store.editBook(book.id) { $0.notes.append(BookNote(page: "9", text: "neu")) }
        await sync.sync()
        list = try await bridge.list(folder: folder.id)
        if let momo = list.first(where: { $0.name == "Momo" }) {
            check(try await bridge.detail(momo.id).text.contains("neu"), "Echt: Buch aktualisiert")
        }
        check(store.book(book.id)?.notes.count == 2 && store.notes.count == 1, "Echt: keine Doppelten")
        store.deleteBook(book.id)
        await sync.sync()
        check(try await bridge.list(folder: folder.id).count == 1, "Echt: Löschen")
        try? FileManager.default.removeItem(at: root)
    }

    private static func temporary() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("notebook-\(UUID().uuidString)", isDirectory: true)
    }

    private static func format() {
        var book = Book(title: "Faust: Teil 1/2", author: "Goethe", isReading: false, cover: "faust.jpg")
        book.notes = [
            BookNote(page: "12", text: "Erste Zeile\n\n## Keine Überschrift\n# auch nicht\n\\# schon geschützt\n---"),
            BookNote(text: "Ohne Seite"),
            BookNote(page: "14-16", text: "Bereich")
        ]
        let (read, hasID) = FileFormat.decodeBook(FileFormat.encode(book), fallbackTitle: "x")
        check(hasID && read.id == book.id && read.title == book.title && read.author == book.author && read.cover == book.cover && !read.isReading, "Buchdaten bleiben gleich")
        check(read.notes.count == 3 && zip(read.notes, book.notes).allSatisfy { $0.sameContent(as: $1) }, "Buchnotizen bleiben gleich")
        check(FileFormat.encode(read) == FileFormat.encode(book), "Datei ist stabil")
        let hand = FileFormat.decodeBook("Vorwort\n## Seite 7\nA\n## Kapitel 3\nB", fallbackTitle: "Von Hand").book
        check(hand.title == "Von Hand" && hand.notes.map(\.text) == ["Vorwort", "A", "Kapitel 3\nB"] && hand.notes[1].page == "7", "Von Hand geschriebene Datei")
        let extra = FileFormat.decodeBook("---\nid: \(UUID())\nverlag: Reclam\n---\n# T\n", fallbackTitle: "").book
        check(FileFormat.encode(extra).contains("verlag: Reclam"), "Eigene Felder bleiben erhalten")
        let note = Note(title: "Einkauf", text: "\nMilch\n# Brot\n\n")
        let back = FileFormat.decodeNote(FileFormat.encode(note), fallbackTitle: "", modified: .now).note
        check(back.id == note.id && back.title == note.title && back.text == note.text, "Notiz bleibt gleich")
        check(FileFormat.fileName("../a:b/c") == "a b c" && FileFormat.fileName("  ") == "Ohne Titel", "Dateinamen")
        check(UpdateChecker.isNewer("1.0.12", than: "1.0.9") && !UpdateChecker.isNewer("1.0.9", than: "1.0.9"), "Versionsvergleich")
    }

    private static func storage() async {
        let root = temporary()
        let store = NotebookStore()
        await store.open(root, remember: false)
        let folder = Folder(root: root)
        var book = Book(title: "Alt")
        store.put(book)
        store.flush()
        check(folder.markdownFiles(in: folder.books).map(\.lastPathComponent) == ["Alt.md"], "Buch wird gespeichert")
        store.editBook(book.id) { $0.title = "Neu"; $0.notes.append(BookNote(page: "3", text: "Hallo")) }
        store.flush()
        check(folder.markdownFiles(in: folder.books).map(\.lastPathComponent) == ["Neu.md"], "Datei folgt dem Titel")
        store.put(Book(title: "Neu"))
        store.flush()
        check(folder.markdownFiles(in: folder.books).count == 2, "Gleicher Titel überschreibt nichts")

        let url = folder.books.appendingPathComponent("Neu.md")
        let raw = folder.read(url) ?? ""
        try? folder.write(raw + "\n## Seite 9\nVon außen\n", to: url)
        await store.reload(force: false)
        book = store.book(book.id) ?? book
        check(book.notes.map(\.text) == ["Hallo", "Von außen"], "Änderung von außen wird geladen")

        try? folder.write(raw + "\n## Seite 10\nAndere Änderung\n", to: url)
        store.editBook(book.id) { $0.author = "Ich" }
        store.flush()
        await store.reload(force: false)
        let all = store.books.flatMap(\.notes).map(\.text)
        check(store.book(book.id)?.author == "Ich" && all.contains("Andere Änderung") && store.books.contains { $0.title == "Neu (Konflikt)" }, "Gleichzeitige Änderung geht nicht verloren")

        let image = NSImage(size: NSSize(width: 40, height: 60), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        store.setCover(image.tiffRepresentation ?? Data(), for: book.id)
        store.flush()
        let cover = store.book(book.id).flatMap { store.coverURL($0) }
        check(cover.map { FileManager.default.fileExists(atPath: $0.path) } == true, "Cover wird gespeichert")

        let second = NotebookStore()
        await second.open(root, remember: false)
        check(second.books.count == store.books.count && second.book(book.id)?.cover == store.book(book.id)?.cover, "Neustart liest alles wieder")
        try? FileManager.default.removeItem(at: root)
    }

    private static func notes() async {
        let root = temporary()
        let store = NotebookStore()
        await store.open(root, remember: false)
        let bridge = FakeNotes()
        let state = root.appendingPathComponent("sync.json")
        let sync = NotesSync(store: store, bridge: bridge, stateURL: state)
        let book = Book(title: "Momo", author: "Ende", notes: [BookNote(page: "4", text: "Zeit & <Blumen>")])
        let note = Note(title: "Idee", text: "eins\nzwei")
        store.put(book)
        store.put(note)
        await bridge.add("Vom iPhone\nHallo Mac")
        await sync.connect(NotesFolder(id: "f", name: "Test", account: "iCloud"))
        check(sync.errorText == nil, "Abgleich ohne Fehler \(sync.errorText ?? "")")
        check(await bridge.text("Momo")?.contains("Zeit & <Blumen>") == true, "Buch landet in Apple Notizen")
        check(store.notes.contains { $0.title == "Vom iPhone" && $0.text == "Hallo Mac" }, "Neue Notiz kommt zurück")

        let writes = await bridge.writes
        await sync.sync()
        check(await bridge.writes == writes, "Ohne Änderung wird nichts geschrieben")

        await bridge.edit("Idee") { $0 + "drei\n" }
        await sync.sync()
        check(store.note(note.id)?.text == "eins\nzwei\ndrei", "Änderung in Apple Notizen kommt an")

        store.editNote(note.id) { $0.text = "lokal" }
        await sync.sync()
        check(await bridge.text("Idee")?.contains("lokal") == true, "Änderung in Notebook kommt an")

        store.editNote(note.id) { $0.text = "links" }
        await bridge.edit("Idee") { _ in "Idee\nrechts" }
        await sync.sync()
        let texts = store.notes.map(\.text)
        check(texts.contains("links") && texts.contains("rechts"), "Beide Seiten geändert: beides bleibt")

        await bridge.edit("Momo") { $0 + "Neu vom iPhone\n" }
        await sync.sync()
        check(store.book(book.id)?.notes.map(\.text) == ["Zeit & <Blumen>", "Neu vom iPhone"], "Ergänzung am Buch wird übernommen")

        await bridge.attach("Vom iPhone")
        if let id = store.notes.first(where: { $0.title == "Vom iPhone" })?.id {
            store.editNote(id) { $0.text = "überschrieben" }
            await sync.sync()
            check(await bridge.text("Vom iPhone")?.contains("Hallo Mac") == true, "Notiz mit Anhang wird nicht überschrieben")
        }

        await bridge.remove("Idee")
        await sync.sync()
        check(store.note(note.id) != nil, "In Apple Notizen gelöscht: Notebook behält die Notiz")

        store.deleteBook(book.id)
        await sync.sync()
        check(await bridge.text("Momo") == nil, "In Notebook gelöscht: auch in Apple Notizen weg")

        let count = store.notes.count
        let again = NotesSync(store: store, bridge: bridge, stateURL: state)
        await again.sync()
        check(store.notes.count == count, "Neustart erzeugt keine Doppelten")
        try? FileManager.default.removeItem(at: root)
    }
}

@MainActor
enum Screenshots {
    static func run(to target: URL) -> Never {
        let application = NSApplication.shared
        application.setActivationPolicy(.regular)
        Task {
            await render(target)
            exit(0)
        }
        application.run()
        exit(1)
    }

    private static func render(_ target: URL) async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("notebook-demo-\(UUID().uuidString)", isDirectory: true)
        let store = NotebookStore()
        let app = AppModel()
        app.ownerName = "Max"
        let sync = NotesSync(store: store, bridge: FakeNotes(), stateURL: root.appendingPathComponent("s.json"))

        func shot(_ name: String, size: NSSize = NSSize(width: 1280, height: 880), view: AnyView? = nil) async {
            let content = (view ?? AnyView(RootView()))
                .environment(app).environment(store).environment(sync).environment(UpdateChecker.shared)
            let host = NSHostingView(rootView: content)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.contentView = host
            window.setContentSize(size)
            window.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(1200))
            host.layoutSubtreeIfNeeded()
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: target.appendingPathComponent(name + ".png"))
            }
            window.orderOut(nil)
        }

        store.markLoaded()
        await shot("1-start")
        await store.open(root, remember: false)
        await shot("2-leer")
        let titles = [("Die Verwandlung", "Franz Kafka", true), ("Der Schimmelreiter", "Theodor Storm", true), ("Siddhartha", "Hermann Hesse", false), ("Buddenbrooks", "Thomas Mann", false), ("Effi Briest", "Theodor Fontane", false), ("Faust", "Johann Wolfgang von Goethe", false)]
        for (title, author, reading) in titles.reversed() {
            store.put(Book(title: title, author: author, isReading: reading, notes: [
                BookNote(page: "5", text: "Gregor wacht als Ungeziefer auf und denkt zuerst an den verpassten Zug. Die Arbeit ist ihm wichtiger als sein eigener Körper."),
                BookNote(page: "23", text: "Grete kümmert sich am Anfang als Einzige um ihn.")
            ]))
        }
        store.put(Note(title: "Buchideen", text: "Für den Sommer\nReclam-Regal durchsehen"))
        store.put(Note(title: "Zitate sammeln", text: "Schöne Sätze sofort aufschreiben, mit Seitenzahl.\n\nBeim zweiten Lesen vergleichen, was mir jetzt auffällt."))
        await shot("3-buecher")
        await shot("4-buecher-klein", size: NSSize(width: 1060, height: 640))
        app.openBook = store.books.first?.id
        await shot("5-buch")
        await shot("6-buch-klein", size: NSSize(width: 1060, height: 640))
        app.section = .notes
        await shot("7-notizen")
        app.section = .storage
        await shot("8-speicherort")
        await sync.connect(NotesFolder(id: "f", name: "Notebook", account: "iCloud"))
        await shot("9-verknuepft")
        await shot("10-eintragen", size: NSSize(width: 740, height: 402), view: AnyView(BookEditor(book: nil)))
        try? FileManager.default.removeItem(at: root)
    }
}
