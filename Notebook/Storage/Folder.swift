import Foundation

struct Folder: Sendable {
    struct Entry<Item: Sendable>: Sendable {
        var item: Item
        var url: URL
        var raw: String
    }

    struct Snapshot: Sendable {
        var books: [Entry<Book>] = []
        var notes: [Entry<Note>] = []
        var unreadable: [String] = []
    }

    let root: URL

    var books: URL { root.appendingPathComponent("Bücher", isDirectory: true) }
    var notes: URL { root.appendingPathComponent("Notizen", isDirectory: true) }
    var covers: URL { root.appendingPathComponent("Cover", isDirectory: true) }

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
        for directory in [books, notes] {
            for url in markdownFiles(in: directory) {
                let values = try? FileManager.default.attributesOfItem(atPath: url.path)
                let date = (values?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                parts.append("\(url.lastPathComponent)|\(date)|\(values?[.size] as? Int ?? 0)")
            }
        }
        return parts.joined(separator: "\n")
    }

    func isUploaded() -> Bool {
        let keys: Set<URLResourceKey> = [.isUbiquitousItemKey, .ubiquitousItemIsUploadedKey]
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
        for url in markdownFiles(in: notes) {
            guard let raw = read(url) else {
                snapshot.unreadable.append(url.lastPathComponent)
                continue
            }
            let modified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .now
            var (note, hasID) = FileFormat.decodeNote(raw, fallbackTitle: url.deletingPathExtension().lastPathComponent, modified: modified)
            var stored = raw
            if !hasID || seen.contains(note.id) {
                if seen.contains(note.id) { note.id = UUID() }
                stored = FileFormat.encode(note)
                guard (try? write(stored, to: url)) != nil else {
                    snapshot.unreadable.append(url.lastPathComponent)
                    continue
                }
            }
            seen.insert(note.id)
            snapshot.notes.append(Entry(item: note, url: url, raw: stored))
        }
        return snapshot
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

    func freeURL(for title: String, in directory: URL, current: URL? = nil, suffix: String = "") -> URL {
        let base = FileFormat.fileName(title) + suffix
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
        for directory in [books, notes] {
            for url in markdownFiles(in: directory) {
                guard let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url), !versions.isEmpty else { continue }
                var allSaved = true
                for version in versions {
                    let title = url.deletingPathExtension().lastPathComponent
                    let copy = freeURL(for: title, in: directory, suffix: " (Konflikt)")
                    do {
                        _ = try version.replaceItem(at: copy, options: [])
                        if let raw = read(copy) { try write(FileFormat.conflictCopy(raw), to: copy) }
                        version.isResolved = true
                    } catch {
                        allSaved = false
                    }
                }
                if allSaved { try? NSFileVersion.removeOtherVersionsOfItem(at: url) }
            }
        }
    }
}
