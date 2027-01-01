import Foundation

struct Folder: Sendable {
    struct Entry<Item: Sendable>: Sendable {
        var item: Item
        var url: URL
        var raw: String
    }

    struct Snapshot: Sendable {
        var books: [Entry<Book>] = []
        var pads: [Entry<DayPad>] = []
        var unreadable: [String] = []
        var todos: String?
        var assessment: String?
    }

    let root: URL

    var books: URL { root.appendingPathComponent("Bücher", isDirectory: true) }
    var notes: URL { root.appendingPathComponent("Notizen", isDirectory: true) }
    var covers: URL { root.appendingPathComponent("Cover", isDirectory: true) }

    var todos: URL { root.appendingPathComponent("Todos.md") }
    var assessment: URL { root.appendingPathComponent("Assessment.md") }

    static var iCloudDrive: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    var isInCloud: Bool { root.standardizedFileURL.path.contains("/Library/Mobile Documents/") }

    func prepare() throws {
        for url in [books, notes, covers] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    func markdownFiles(in directory: URL) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return (files ?? [])
            .filter { ["md", "txt"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.deletingPathExtension().lastPathComponent.localizedStandardCompare($1.deletingPathExtension().lastPathComponent) == .orderedAscending }
    }

    func signature() -> String {
        var parts: [String] = []
        for list in [markdownFiles(in: books), markdownFiles(in: notes), [todos, assessment]] {
            for url in list {
                let values = try? FileManager.default.attributesOfItem(atPath: url.path)
                let date = (values?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                parts.append("\(url.lastPathComponent)|\(date)|\(values?[.size] as? Int ?? 0)")
            }
        }
        return parts.joined(separator: "\n")
    }

    func isUploaded() -> Bool {
        let keys: Set<URLResourceKey> = [.isUbiquitousItemKey, .ubiquitousItemIsUploadedKey]
        for url in [todos, assessment] {
            if let values = try? url.resourceValues(forKeys: keys), values.ubiquitousItemIsUploaded == false { return false }
        }
        for directory in [books, notes, covers] {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? []
            for url in files {
                guard let values = try? url.resourceValues(forKeys: keys) else { continue }
                if values.ubiquitousItemIsUploaded == false { return false }
            }
        }
        return true
    }

    func load() -> Snapshot {
        rescueConflicts()
        var snapshot = Snapshot()
        var seen: Set<UUID> = []
        for url in markdownFiles(in: books) {
            guard let raw = read(url) else {
                snapshot.unreadable.append(url.lastPathComponent)
                continue
            }
            var (book, hasID) = FileFormat.decodeBook(raw, fallbackTitle: url.deletingPathExtension().lastPathComponent)
            var stored = raw
            if !hasID || seen.contains(book.id) {
                if seen.contains(book.id) { book.id = UUID() }
                stored = FileFormat.encode(book)
                guard (try? write(stored, to: url)) != nil else {
                    snapshot.unreadable.append(url.lastPathComponent)
                    continue
                }
            }
            seen.insert(book.id)
            snapshot.books.append(Entry(item: book, url: url, raw: stored))
        }
        loadPads(into: &snapshot)
        if FileManager.default.fileExists(atPath: todos.path) {
            snapshot.todos = read(todos)
            if snapshot.todos == nil { snapshot.unreadable.append(todos.lastPathComponent) }
        }
        if FileManager.default.fileExists(atPath: assessment.path) {
            snapshot.assessment = read(assessment)
            if snapshot.assessment == nil { snapshot.unreadable.append(assessment.lastPathComponent) }
        }
        return snapshot
    }

    private func loadPads(into snapshot: inout Snapshot) {
        var pads: [Date: Entry<DayPad>] = [:]
        var additions: [Date: [(url: URL, entries: [DayEntry])]] = [:]
        var rewrite: Set<Date> = []
        for url in markdownFiles(in: notes) {
            guard let raw = read(url) else {
                snapshot.unreadable.append(url.lastPathComponent)
                continue
            }
            if let (pad, hasID) = FileFormat.decodeDay(raw) {
                if pads[pad.day] == nil {
                    pads[pad.day] = Entry(item: pad, url: url, raw: raw)
                    if !hasID { rewrite.insert(pad.day) }
                } else {
                    additions[pad.day, default: []].append((url, pad.entries))
                }
            } else {
                let modified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .now
                let text = FileFormat.decodeLooseNote(raw, fileName: url.deletingPathExtension().lastPathComponent)
                let entries = text.isEmpty ? [] : [DayEntry(time: DateText.time(modified), text: text)]
                additions[Calendar.current.startOfDay(for: modified), default: []].append((url, entries))
            }
        }
        for day in Set(additions.keys).union(rewrite) {
            let sources = additions[day] ?? []
            var pad = pads[day]?.item ?? DayPad(day: day)
            for source in sources { pad.merge(source.entries) }
            let url = pads[day]?.url ?? freeURL(for: DateText.iso(day), in: notes)
            let raw = FileFormat.encode(pad)
            do {
                if !pad.entries.isEmpty || pads[day] != nil {
                    try write(raw, to: url)
                    pads[day] = Entry(item: pad, url: url, raw: raw)
                }
                for source in sources { try? FileManager.default.trashItem(at: source.url, resultingItemURL: nil) }
            } catch {
                snapshot.unreadable += sources.map(\.url.lastPathComponent)
            }
        }
        snapshot.pads = Array(pads.values)
    }

    func read(_ url: URL) -> String? {
        var result: String?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { actual in
            result = try? String(contentsOf: actual, encoding: .utf8)
        }
        return result
    }

    func write(_ text: String, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { actual in
            do { try Data(text.utf8).write(to: actual, options: .atomic) } catch { writeError = error }
        }
        if let error = writeError ?? coordinationError { throw error }
    }

    func move(_ source: URL, to target: URL) throws {
        var coordinationError: NSError?
        var moveError: Error?
        NSFileCoordinator().coordinate(writingItemAt: source, options: .forMoving, writingItemAt: target, options: .forReplacing, error: &coordinationError) { from, to in
            do { try FileManager.default.moveItem(at: from, to: to) } catch { moveError = error }
        }
        if let error = moveError ?? coordinationError { throw error }
    }

    func freeURL(for title: String, in directory: URL, current: URL? = nil) -> URL {
        let base = FileFormat.fileName(title)
        var index = 1
        while true {
            let name = index == 1 ? base : "\(base) \(index)"
            let url = directory.appendingPathComponent(name + ".md")
            if url.path == current?.path || !FileManager.default.fileExists(atPath: url.path) { return url }
            if let current, url.path.lowercased() == current.path.lowercased() { return url }
            index += 1
        }
    }

    private func rescueConflicts() {
        for list in [markdownFiles(in: books), markdownFiles(in: notes), [todos, assessment]] {
            for url in list {
                guard let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url), !versions.isEmpty,
                      let raw = read(url), let merged = combine(raw, versions: versions, url: url)
                else { continue }
                do {
                    if merged != raw { try write(merged, to: url) }
                    versions.forEach { $0.isResolved = true }
                    try? NSFileVersion.removeOtherVersionsOfItem(at: url)
                } catch {
                    continue
                }
            }
        }
    }

    private func combine(_ raw: String, versions: [NSFileVersion], url: URL) -> String? {
        var contents: [String] = []
        for version in versions {
            guard let text = try? String(contentsOf: version.url, encoding: .utf8) else { return nil }
            contents.append(text)
        }
        if url == todos {
            let merged = contents.reduce(FileFormat.decodeTodos(raw)) { Merge.todos(mine: $0, base: [], theirs: FileFormat.decodeTodos($1)) }
            return FileFormat.encode(merged)
        }
        if url == assessment {
            let merged = contents.reduce(FileFormat.decodeAssessment(raw)) { Merge.assessment(mine: $0, base: Assessment(), theirs: FileFormat.decodeAssessment($1)) }
            return FileFormat.encode(merged)
        }
        let isBook = url.deletingLastPathComponent().lastPathComponent == books.lastPathComponent
        return Self.combine(raw, with: contents, isBook: isBook, fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }

    static func combine(_ raw: String, with others: [String], isBook: Bool, fallbackTitle: String) -> String? {
        if isBook {
            var book = FileFormat.decodeBook(raw, fallbackTitle: fallbackTitle).book
            for other in others {
                book = Merge.book(mine: book, base: nil, theirs: FileFormat.decodeBook(other, fallbackTitle: fallbackTitle).book)
            }
            return FileFormat.encode(book)
        }
        guard var pad = FileFormat.decodeDay(raw)?.pad else { return nil }
        for other in others {
            guard let theirs = FileFormat.decodeDay(other)?.pad else { return nil }
            pad = Merge.pad(mine: pad, base: nil, theirs: theirs)
        }
        return FileFormat.encode(pad)
    }
}
