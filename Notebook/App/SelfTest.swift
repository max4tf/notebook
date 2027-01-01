import AppKit
import SwiftUI

@MainActor
enum SelfTest {
    private static var failures = 0

    private static func check(_ condition: Bool, _ name: String) {
        print((condition ? "ok      " : "FEHLER  ") + name)
        if !condition { failures += 1 }
    }

    static func speech(_ file: URL) -> Never {
        Task {
            let model = SpeechModel(.dictation)
            model.start(onAnyNetwork: true)
            while model.isLoading { try? await Task.sleep(for: .milliseconds(300)) }
            print("\(model.source.name): \(model.state)")
            do {
                let samples = try Loudness.samples(from: file).map { $0 * 0.006 }
                print("LIVE: \(await Transcriber.quick(samples, model: model.installed, hint: "") ?? "nichts")")
                print("FERTIG: \(try await Transcriber.text(from: samples, model: model.installed, hint: "Notiz zum Buch „Der Schimmelreiter“ von Theodor Storm."))")
            } catch { print("Fehler: \(error)") }
            exit(0)
        }
        RunLoop.main.run()
        exit(1)
    }

    private static func reading() {
        var book = Book(title: "Momo", isReading: false)
        book.verdict = "Zeit ist Leben.\n\n## kein Abschnitt\n> kein Zitat"
        book.rating = 4
        book.chapters = ["Prolog", "Kapitel 2"]
        book.finished = Calendar.current.startOfDay(for: .now)
        book.notes = [BookNote(page: "61", text: "Erster Satz.\n\n# Zweiter > Satz.", isQuote: true, chapter: "Kapitel 2"), BookNote(text: "> sieht nur so aus"), BookNote(text: "Normal")]
        let read = FileFormat.decodeBook(FileFormat.encode(book), fallbackTitle: "").book
        check(read.verdict == book.verdict && read.rating == 4 && read.finished == book.finished, "Fazit, Bewertung und Datum bleiben gleich")
        check(read.notes.count == 3 && zip(read.notes, book.notes).allSatisfy { $0.sameContent(as: $1) }, "Zitate bleiben Zitate")
        check(FileFormat.encode(read) == FileFormat.encode(book), "Datei mit Fazit ist stabil")
        check(read.chapters == book.chapters && read.chapterPages == [nil, "Prolog", "Kapitel 2", ""], "Kapitel bleiben in ihrer Reihenfolge")
        var edited = read
        edited.renameChapter("Kapitel 2", to: "Der Deich")
        edited.moveChapter("Der Deich", by: -1)
        check(edited.chapters == ["Der Deich", "Prolog"] && edited.notes[0].chapter == "Der Deich", "Umbenanntes Kapitel behält seine Notizen")
        edited.removeChapter("Der Deich")
        check(edited.chapters == ["Prolog"] && edited.notes.count == 3 && edited.notes[0].chapter.isEmpty, "Entferntes Kapitel löscht keine Notiz")
        var mine = book, theirs = book
        mine.chapters.append("Vom Mac")
        theirs.chapters.append("Vom Handy")
        mine.verdict = "Vom Mac"
        theirs.verdict = "Vom Handy"
        theirs.rating = 5
        let merged = Merge.book(mine: mine, base: book, theirs: theirs)
        check(merged.verdict == "Vom Mac\n\nVom Handy" && merged.rating == 5, "Zwei Fazits: keins geht verloren")
        check(merged.chapters == ["Prolog", "Kapitel 2", "Vom Mac", "Vom Handy"], "Kapitel von Mac und Handy werden zusammengeführt")
    }

    private static func dictation() {
        check(Transcriber.tidy("  das ist   ein Test , oder ") == "Das ist ein Test, oder.", "Diktat wird aufgeräumt")
        check(Transcriber.isFaithful("Ich habe heute das Buch gelesen, und es war sehr gut.", to: "ich habe heute äh das das buch gelessen und es war sehr gut"), "Korrektur wird übernommen")
        check(!Transcriber.isFaithful("Die Hauptstadt von Frankreich ist Paris.", to: "Was ist die Hauptstadt von Frankreich und warum mag ich sie so gern"), "Antwort statt Korrektur wird verworfen")
        let tone = (0..<32000).map { $0 % 16000 < 9000 ? Float(sin(Double($0) * 0.12)) : 0 }
        let quiet = Loudness.raised(tone.map { $0 * 0.002 }) ?? []
        let loud = Loudness.raised(tone.map { $0 * 0.5 }) ?? []
        check((quiet.max() ?? 0) > 0.1 && abs((quiet.max() ?? 0) - (loud.max() ?? 0)) < 0.02 && (loud.max() ?? 0) <= 1, "Leises Sprechen wird angehoben")
        check(Loudness.raised([Float](repeating: 0, count: 16000)) == nil, "Stille bleibt Stille")
        var spokenLong = (0..<320000).map { Float(sin(Double($0) * 0.12)) }
        for index in 200000..<206000 { spokenLong[index] = 0 }
        let cut = Loudness.pause(in: spokenLong) ?? 0
        check((200000...206000).contains(cut) && Loudness.pause(in: Array(spokenLong.prefix(100000))) == nil, "Langes Sprechen wird in einer Pause geteilt")
        let sound = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).wav")
        try? Loudness.write(loud, to: sound)
        check(abs(((try? Loudness.samples(from: sound))?.count ?? 0) - loud.count) < 200, "Aufnahme wird vollständig gelesen")
        try? FileManager.default.removeItem(at: sound)
        check(Whisper.withoutInventions([" Guter Satz.", " Untertitel der Amara.org-Community"]) == [" Guter Satz."], "Erfundene Untertitel fallen weg")
        check(Book(title: "Momo", author: "Ende").hint("Kapitel 2") == "Notiz zum Buch „Momo“ von Ende. Kapitel: Kapitel 2.", "Diktat kennt Buch und Kapitel")
        let long = String(repeating: "Das ist ein ganz normaler Satz. ", count: 200)
        check(Transcriber.pieces(long).allSatisfy { $0.count <= 1300 } && Transcriber.pieces(long).joined(separator: " ") == long.trimmingCharacters(in: .whitespaces), "Langes Diktat bleibt vollständig")
        var spoken = Utterances()
        for (text, start) in [("Heute", 0.1), ("Heute war ich", 0.1), ("Heute war ich lesen.", 0.1), ("Danach", 6.0), ("Danach war ich müde.", 6.0)] { spoken.add(text, start: start) }
        check(spoken.text == "Heute war ich lesen. Danach war ich müde.", "Sprechpausen löschen nichts")
        check(Dictation.join("Schon da.", "Neu.") == "Schon da. Neu." && Dictation.join("", "Neu.") == "Neu.", "Diktat wird angehängt")
    }

    static func run() -> Never {
        Task {
            format()
            reading()
            dictation()
            await storage()
            await daily()
            await todos()
            await assessment()
            await locking()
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
        let pad = DayPad(day: Calendar.current.startOfDay(for: .now), entries: [DayEntry(time: "08:15", text: "Milch\n\n## Brot"), DayEntry(text: "ohne Zeit")])
        let back = FileFormat.decodeDay(FileFormat.encode(pad))
        check(back?.hasID == true && back?.pad.id == pad.id && back?.pad.day == pad.day && back.map { zip($0.pad.entries, pad.entries).allSatisfy { $0.sameContent(as: $1) } && $0.pad.entries.count == 2 } == true, "Tagesblock bleibt gleich")
        check(FileFormat.fileName("../a:b/c") == "a b c" && FileFormat.fileName("  ") == "Ohne Titel", "Dateinamen")
        let colors = SpineColors.from(sampleCover(0xD3BCB2, 0x5A1650))
        check(colors.map { SpineColors.contrast($0.base, 0xD3BCB2) < 1.1 && SpineColors.contrast($0.band, 0x5A1650) < 1.2 && $0.ink == $0.band } == true, "Buchrücken nimmt die Farben vom Cover")
        let many = (0..<60).map { Book(title: "Ein Buch mit Nummer \($0)") }
        let rows = Shelving.rows(many, width: 560, tallest: 190)
        check(rows.flatMap { $0 }.map(\.id) == many.map(\.id) && rows.enumerated().allSatisfy { index, row in row.reduce(0) { $0 + Shelving.size($1, tallest: 190).width + Shelving.gap } <= (index < 2 ? 390 : 520) }, "Bücher passen auf die Bretter")
        check(UpdateChecker.isNewer("1.0.12", than: "1.0.9") && !UpdateChecker.isNewer("1.0.9", than: "1.0.9"), "Versionsvergleich")
    }

    static func sampleCover(_ base: UInt32, _ accent: UInt32) -> Data {
        let image = NSImage(size: NSSize(width: 200, height: 300), flipped: false) { rect in
            NSColor(Color(hex: base)).setFill()
            rect.fill()
            NSColor.black.setFill()
            NSRect(x: 0, y: 0, width: 200, height: 60).fill()
            NSColor(Color(hex: accent)).setFill()
            NSRect(x: 30, y: 180, width: 140, height: 50).fill()
            return true
        }
        return image.tiffRepresentation ?? Data()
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
        let merged = store.book(book.id)
        check(merged?.author == "Ich" && merged?.notes.map(\.text) == ["Hallo", "Andere Änderung"] && store.books.count == 2, "Gleichzeitige Änderung wird zusammengeführt")

        var mac = Book(title: "Momo", author: "Ende", notes: [BookNote(page: "1", text: "a"), BookNote(page: "2", text: "b")])
        let base = mac
        var phone = mac
        mac.notes[0].text = "a Mac"
        phone.notes.append(BookNote(page: "3", text: "c"))
        phone.notes.remove(at: 1)
        phone.isReading = false
        let both = Merge.book(mine: mac, base: base, theirs: phone)
        check(both.notes.map(\.text) == ["a Mac", "c"] && !both.isReading, "Mac und Handy: ändern, ergänzen, löschen")
        let united = Folder.combine(FileFormat.encode(mac), with: [FileFormat.encode(phone)], isBook: true, fallbackTitle: "")
        check(united.map { Set(FileFormat.decodeBook($0, fallbackTitle: "").book.notes.map(\.text)) } == ["a Mac", "b", "a", "c"], "iCloud-Konflikt verliert keine Notiz")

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

    private static func daily() async {
        let root = temporary()
        let folder = Folder(root: root)
        try? folder.prepare()
        let old = folder.notes.appendingPathComponent("Einkauf.md")
        try? folder.write("---\nid: \(UUID())\n---\n# Einkauf\n\nMilch\nBrot\n", to: old)
        let past = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9, minute: 5)) ?? .now
        try? FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: old.path)
        let store = NotebookStore()
        await store.open(root, remember: false)
        check(store.pads.count == 1 && store.pads.first?.entries.first?.text == "Einkauf\nMilch\nBrot" && store.pads.first?.entries.first?.time == "09:05", "Alte Notiz wird in den Tag übernommen")
        check(folder.markdownFiles(in: folder.notes).map(\.lastPathComponent) == ["2026-12-20.md"], "Eine Datei pro Tag")

        store.addEntry("Erste")
        store.addEntry("Zweite")
        store.flush()
        let today = Calendar.current.startOfDay(for: .now)
        check(store.pad(on: today)?.entries.map(\.text) == ["Erste", "Zweite"] && folder.markdownFiles(in: folder.notes).count == 2, "Notizen von heute landen in einem Block")

        let url = folder.notes.appendingPathComponent(DateText.iso(today) + ".md")
        let raw = folder.read(url) ?? ""
        try? folder.write(raw + "\n## 23:59\nVom Handy\n", to: url)
        store.addEntry("Dritte")
        store.flush()
        await store.reload(force: false)
        check(Set(store.pad(on: today)?.entries.map(\.text) ?? []) == ["Erste", "Zweite", "Dritte", "Vom Handy"], "Gleichzeitig geschrieben: alles bleibt im Tag")
        check(folder.markdownFiles(in: folder.notes).count == 2, "Kein doppelter Tag")

        for entry in store.pad(on: today)?.entries ?? [] { store.deleteEntry(entry.id, on: today) }
        store.flush()
        let again = NotebookStore()
        await again.open(root, remember: false)
        check(again.pads.count == 1 && again.pads.first?.entries.count == 1, "Leerer Tag verschwindet, andere bleiben")
        try? FileManager.default.removeItem(at: root)
    }

    private static func assessment() async {
        check(Set(AssessmentQuestion.forMe).count == AssessmentQuestion.forMe.count && Set(AssessmentQuestion.forOthers).count == AssessmentQuestion.forOthers.count, "Keine Frage doppelt")
        let mine = AssessmentQuestion.forMe[0], other = AssessmentQuestion.forOthers[1]
        let own = AssessmentQuestion(text: "Was würde mein 15-jähriges Ich sagen?")
        let day = Calendar.current.startOfDay(for: .now)
        var start = Assessment(people: ["Lena", "Tom"], own: [own])
        start.answers = [
            AssessmentAnswer(question: mine, date: day, text: "Erster Absatz.\n\n## keine Frage\n### kein Name\n> Ende"),
            AssessmentAnswer(question: other, person: "Lena", date: day, text: "Ruhig, aber aufmerksam."),
            AssessmentAnswer(question: other, person: "Tom", date: day, text: "Zu leise.")
        ]
        let back = FileFormat.decodeAssessment(FileFormat.encode(start))
        check(back.people == start.people && back.own == [own] && back.answers.count == 3 && zip(back.answers, start.answers).allSatisfy { $0.sameContent(as: $1) }, "Assessment bleibt gleich")
        check(FileFormat.encode(back) == FileFormat.encode(start), "Assessment-Datei ist stabil")
        check(start.answered(forOthers: true, person: "Tom") == 1 && start.answered(forOthers: false) == 1, "Beantwortete Fragen werden gezählt")
        var mac = start, phone = start
        mac.answers[0].text = "Vom Mac"
        phone.people.append("Papa")
        phone.answers.append(AssessmentAnswer(question: own, date: day, text: "Vom Handy"))
        let merged = Merge.assessment(mine: mac, base: start, theirs: phone)
        check(merged.people == ["Lena", "Tom", "Papa"] && Set(merged.answers.map(\.text)) == ["Vom Mac", "Ruhig, aber aufmerksam.", "Zu leise.", "Vom Handy"], "Assessment von Mac und Handy wird zusammengeführt")
        var changed = start
        changed.renamePerson("Tom", to: "Thomas")
        changed.removePerson("Lena")
        check(changed.allPeople == ["Thomas"] && changed.answers.count == 2, "Person umbenennen und löschen")
        changed.rename(own, to: "Neu?")
        changed.remove(AssessmentQuestion(text: "Neu?"))
        check(changed.own.isEmpty && changed.answers.count == 2, "Eigene Frage ändern und löschen")

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("notebook-test-\(UUID().uuidString)")
        let store = NotebookStore()
        await store.open(root, remember: false)
        store.editAssessment { $0 = start }
        store.flush()
        let folder = Folder(root: root)
        let raw = folder.read(folder.assessment) ?? ""
        try? folder.write(raw.replacingOccurrences(of: "Zu leise.", with: "Viel zu leise."), to: folder.assessment)
        store.editAssessment { $0.answers.append(AssessmentAnswer(question: mine, text: "Noch eine")) }
        store.flush()
        let again = NotebookStore()
        await again.open(root, remember: false)
        check(again.assessment.answers.count == 4 && again.assessment.answers.contains { $0.text == "Viel zu leise." } && again.assessment.answers.contains { $0.text == "Noch eine" }, "Assessment nach Neustart")
        try? FileManager.default.removeItem(at: root)
    }

    private static func todos() async {
        let day = DateText.parse("30.12.2026")
        let list = [Todo(text: "Buch zurückgeben (Bücherei)", due: day), Todo(text: "Regal", status: .done, due: day, doneOn: day), Todo(text: "Faust", status: .doing)]
        let back = FileFormat.decodeTodos(FileFormat.encode(list))
        check(back.count == 3 && zip(back, list).allSatisfy { $0.sameContent(as: $1) } && back[1].doneOn == day, "Todos bleiben gleich")
        check(FileFormat.decodeTodos("# Todos\n- Milch\n* [x] Brot\nEinfach so\n").map(\.text) == ["Milch", "Brot", "Einfach so"], "Von Hand geschriebene Todos")

        let base = [Todo(text: "A"), Todo(text: "B")]
        var mac = base
        mac[0].status = .doing
        let phone = [Todo(text: "A", status: .done), Todo(text: "B")]
        check(Merge.todos(mine: mac, base: base, theirs: phone).map(\.text) == ["A", "B"], "Karte auf zwei Geräten verschoben: kein Doppel")

        let root = temporary()
        let folder = Folder(root: root)
        let store = NotebookStore()
        await store.open(root, remember: false)
        store.addTodo("Eins", due: nil)
        store.addTodo("Zwei", due: day)
        store.flush()
        let raw = folder.read(folder.todos) ?? ""
        try? folder.write(raw.replacingOccurrences(of: "- [ ] Eins", with: "- [x] Eins") + "- [ ] Vom Handy\n", to: folder.todos)
        store.addTodo("Vom Mac", due: nil)
        store.flush()
        check(Set(store.todos.map(\.text)) == ["Eins", "Zwei", "Vom Mac", "Vom Handy"] && store.todos.count == 4 && store.todos.first { $0.text == "Eins" }?.isDone == true, "Todos von Mac und Handy werden zusammengeführt")
        if let id = store.todos.first(where: { $0.text == "Zwei" })?.id { store.moveTodo(id, to: .done) }
        store.deleteTodos(Set(store.todos.filter { $0.text == "Vom Mac" }.map(\.id)))
        store.flush()
        let again = NotebookStore()
        await again.open(root, remember: false)
        check(again.todos.count == 3 && again.todos.filter(\.isDone).count == 2 && again.pads.isEmpty && again.books.isEmpty, "Todos nach Neustart")
        try? FileManager.default.removeItem(at: root)
    }

    private static func locking() async {
        var allow = false
        let lock = AppLock(isEnabled: true, available: { true }, authenticate: { _ in allow })
        check(lock.isLocked, "Startet gesperrt")
        await lock.unlock()
        check(lock.isLocked, "Abgelehnt: bleibt gesperrt")
        allow = true
        await lock.unlock()
        check(!lock.isLocked, "Bestätigt: offen")
        lock.lock()
        check(lock.isLocked, "Lässt sich wieder sperren")
        check(!AppLock(isEnabled: true, available: { false }, authenticate: { _ in false }).isLocked, "Ohne Mac-Passwort niemand ausgesperrt")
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
        let lock = AppLock(isEnabled: true, available: { true }, authenticate: { _ in true })

        func application(_ name: NSAppearance.Name) { NSApplication.shared.appearance = NSAppearance(named: name) }

        func shot(_ name: String, size: NSSize = NSSize(width: 1280, height: 880), view: AnyView? = nil) async {
            let content = (view ?? AnyView(RootView()))
                .environment(app).environment(store).environment(UpdateChecker.shared).environment(lock)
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

        application(.aqua)
        await shot("0-gesperrt")
        await lock.unlock()
        store.markLoaded()
        await shot("1-start")
        await store.open(root, remember: false)
        await shot("2-leer")
        let titles = [("Konflikte lösen durch Gewaltfreie Kommunikation", "Marshall B. Rosenberg", true), ("Der Schimmelreiter", "Theodor Storm", true), ("Siddhartha", "Hermann Hesse", false), ("Buddenbrooks", "Thomas Mann", false), ("Effi Briest", "Theodor Fontane", false), ("Faust", "Johann Wolfgang von Goethe", false)]
        for (title, author, reading) in titles.reversed() {
            store.put(Book(title: title, author: author, isReading: reading, notes: [
                BookNote(page: "5", text: "Gregor wacht als Ungeziefer auf und denkt zuerst an den verpassten Zug. Die Arbeit ist ihm wichtiger als sein eigener Körper."),
                BookNote(page: "23", text: "Grete kümmert sich am Anfang als Einzige um ihn."),
                BookNote(page: "31", text: "Ein Satz, den man sich merken will, weil er so schön schlicht ist und trotzdem alles sagt.", isQuote: true)
            ]))
        }
        if let id = store.books.first?.id { store.setCover(SelfTest.sampleCover(0xD3BCB2, 0x5A1650), for: id) }
        let now = Date.now
        for (days, text) in [(5, "Reclam-Regal durchsehen."), (2, "Für den Sommer: zwei kurze Romane mitnehmen."), (1, "Schöne Sätze sofort aufschreiben, mit Seitenzahl.\n\nBeim zweiten Lesen vergleichen, was mir jetzt auffällt."), (1, "Buch zurückgeben."), (0, "Heute 40 Seiten geschafft."), (0, "Idee: am Ende jedes Buchs drei Sätze Fazit schreiben.")] {
            store.addEntry(text, at: now.addingTimeInterval(Double(-days) * 86400))
        }
        await shot("3-buecher")
        let midnight = Calendar.current.startOfDay(for: now)
        for (text, offset) in [("Faust in der Bücherei verlängern", -1), ("Fazit zu Siddhartha schreiben", 0), ("Neue Romane für den Sommer aussuchen", 3)] {
            store.addTodo(text, due: Calendar.current.date(byAdding: .day, value: offset, to: midnight))
        }
        store.addTodo("Lesezeichen kaufen", due: nil)
        store.addTodo("Regal ausmisten", due: nil)
        if let id = store.todos.last?.id { store.moveTodo(id, to: .done) }
        if let id = store.todos.dropFirst().first?.id { store.moveTodo(id, to: .doing) }
        app.query = "der"
        await shot("3b-suche")
        app.query = ""
        app.litBook = store.books[3].id
        await shot("4b-herausgenommen")
        app.litBook = nil
        await shot("4-buecher-klein", size: NSSize(width: 1060, height: 640))
        app.openBook = store.books.first?.id
        await shot("5-buch")
        let dictation = app.dictation
        dictation.target = store.books[0].id
        dictation.phase = .recording
        dictation.seconds = 14
        dictation.live = "Heute habe ich vierzig Seiten gelesen, und das Kapitel über den Deich war richtig spannend. Mir gefällt, wie ruhig er"
        dictation.levels = (0..<Dictation.bars).map { abs(sin(CGFloat($0) * 0.9)) * 0.8 }
        await shot("a1-diktat")
        dictation.phase = .writing
        await shot("a2-diktat-schreibt")
        dictation.phase = .failed(.microphoneDenied)
        await shot("a3-diktat-verboten")
        dictation.discard()
        app.draftQuotes[store.books[0].id] = true
        app.drafts[store.books[0].id] = "Dieser Satz wird gerade als Zitat abgeschrieben."
        await shot("a4-zitat-schreiben")
        app.draftQuotes = [:]
        app.section = .quotes
        await shot("a5-zitate")
        app.section = .books
        if let id = store.books.dropFirst(2).first?.id {
            await shot("a6-fazit", size: NSSize(width: 780, height: 440), view: AnyView(VerdictEditor(book: store.book(id)!)))
            store.editBook(id) {
                $0.verdict = "Wissen kann man weitergeben, Weisheit nicht. Der Fluss am Ende ist das stärkste Bild. Würde ich in ein paar Jahren nochmal lesen."
                $0.rating = 4
                $0.finished = .now
            }
            app.openBook = id
            await shot("a7-gelesen")
            app.openBook = nil
            await shot("a8-start-gelesen")
            app.litBook = nil
        }
        app.openBook = store.books.first?.id
        store.editBook(store.books[0].id) {
            $0.chapters = ["Kapitel 1", "Kapitel 2", "Die vier Schritte"]
            $0.notes[0].chapter = "Kapitel 1"
            $0.notes[2].chapter = "Kapitel 2"
        }
        await shot("k1-kapitel-alle")
        app.openChapter[store.books[0].id] = "Kapitel 2"
        await shot("k2-kapitel")
        await shot("k3-kapitel-klein", size: NSSize(width: 1060, height: 640))
        app.drafts[store.books[0].id] = "Neue Notiz, die gerade entsteht.\nZweite Zeile."
        await shot("5b-schreiben")
        app.drafts = [:]
        await shot("6-buch-klein", size: NSSize(width: 1060, height: 640))
        app.section = .notes
        await shot("7-notizen")
        await shot("7c-notizen-klein", size: NSSize(width: 1060, height: 640))
        app.openDay = store.pads[2].day
        await shot("7b-frueher")
        app.section = .assessment
        await shot("s1-assessment")
        store.editAssessment {
            $0.answers = [
                AssessmentAnswer(question: AssessmentQuestion.forMe[0], text: "Beispielantwort: Ich mag es, wenn viele Dinge gleichzeitig zusammenpassen müssen und am Ende alle sicher ankommen."),
                AssessmentAnswer(question: AssessmentQuestion.forMe[11], text: "Beispielantwort: In der letzten Runde wusste ich die Lösung und habe gewartet, bis ein anderer sie sagt.")
            ]
        }
        app.assessmentQuestion[false] = AssessmentQuestion.forMe[11]
        await shot("s2-assessment-antwort")
        await shot("s3-assessment-klein", size: NSSize(width: 1060, height: 640))
        app.asksOthers = true
        await shot("s4-andere-leer")
        store.editAssessment {
            $0.people = ["Lena", "Tom"]
            $0.answers += [
                AssessmentAnswer(question: AssessmentQuestion.forOthers[1], person: "Lena", text: "Beispielantwort: Erst ruhig. Wenn du etwas sagst, hören aber alle zu."),
                AssessmentAnswer(question: AssessmentQuestion.forOthers[1], person: "Tom", text: "Beispielantwort: Du wartest zu lange mit deiner Meinung.")
            ]
        }
        app.assessmentQuestion[true] = AssessmentQuestion.forOthers[1]
        app.assessmentPerson = "Lena"
        await shot("s5-andere-lena")
        app.assessmentPerson = nil
        await shot("s6-andere-alle")
        app.asksOthers = false
        app.section = .todos
        await shot("7d-todos")
        app.writeRequest += 1
        await shot("7f-neu")
        await shot("7e-todos-klein", size: NSSize(width: 1060, height: 640))
        app.section = .settings
        await shot("8-speicherort")
        application(.darkAqua)
        app.section = .books
        await shot("d1-buecher")
        app.openBook = store.books.first?.id
        await shot("d2-buch")
        app.openDay = nil
        app.section = .notes
        await shot("d3-notizen")
        app.section = .assessment
        await shot("d7-assessment")
        app.section = .todos
        await shot("d4-todos")
        let names = ["Die Verwandlung", "Der Prozess", "Woyzeck", "Immensee", "Demian", "Der Sandmann", "Nathan der Weise", "Der Untertan", "Die Leiden des jungen Werthers", "Michael Kohlhaas", "Professor Unrat", "Emilia Galotti", "Das Schloss", "Die Räuber", "Fabian: Die Geschichte eines Moralisten", "Homo faber", "Der Vorleser", "Tonio Kröger", "Das Parfum", "Berlin Alexanderplatz", "Die Physiker", "Der Steppenwolf", "Draußen vor der Tür", "Tschick", "Momo", "Irrungen, Wirrungen"]
        for name in names { store.put(Book(title: name, author: "Test", isReading: false)) }
        app.litBook = nil
        app.section = .books
        await shot("d6-viele")
        while store.books.count > 1 { if let id = store.books.first(where: { !$0.title.hasPrefix("Konflikte") })?.id { store.deleteBook(id) } else { break } }
        if let id = store.books.first?.id { store.editBook(id) { $0.notes = [] } }
        app.litBook = nil
        app.section = .books
        await shot("d5-ein-buch")
        application(.aqua)
        await shot("3c-ein-buch")
        await shot("9-eintragen", size: NSSize(width: 740, height: 402), view: AnyView(BookEditor(book: nil)))
        try? FileManager.default.removeItem(at: root)
    }
}
