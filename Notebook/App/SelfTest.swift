import AppKit
import SwiftUI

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
            print(failures == 0 ? "Alle Tests bestanden" : "\(failures) Tests fehlgeschlagen")
            exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
        exit(1)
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

        func shot(_ name: String, size: NSSize = NSSize(width: 1280, height: 880), view: AnyView? = nil) async {
            let content = (view ?? AnyView(RootView()))
                .environment(app).environment(store).environment(UpdateChecker.shared)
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
        await shot("9-eintragen", size: NSSize(width: 740, height: 402), view: AnyView(BookEditor(book: nil)))
        try? FileManager.default.removeItem(at: root)
    }
}
