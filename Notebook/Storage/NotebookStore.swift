import AppKit
import Foundation
import ImageIO
import Observation

@Observable
@MainActor
final class NotebookStore {
    private struct FileState {
        var url: URL
        var raw: String
    }

    private(set) var folder: Folder?
    private(set) var books: [Book] = []
    private(set) var pads: [DayPad] = []
    private(set) var todos: [Todo] = []
    private(set) var assessment = Assessment()
    private(set) var unreadable: [String] = []
    private(set) var isUploaded = true
    private(set) var isLoaded = false
    var errorText: String?

    @ObservationIgnored private var files: [UUID: FileState] = [:]
    @ObservationIgnored private var dirty: Set<UUID> = []
    @ObservationIgnored private var todosRaw: String?
    private static let todosID = UUID()
    @ObservationIgnored private var assessmentRaw: String?
    private static let assessmentID = UUID()
    @ObservationIgnored private var signature = ""
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var isReloading = false

    static let folderKey = "ordner"

    func openSavedFolder() async {
        guard let path = UserDefaults.standard.string(forKey: Self.folderKey) else {
            isLoaded = true
            return
        }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            errorText = "Der Ordner „\(url.lastPathComponent)“ wurde nicht gefunden. Wähle ihn neu aus."
            isLoaded = true
            return
        }
        await open(url)
    }

    func open(_ root: URL, remember: Bool = true) async {
        flush()
        guard dirty.isEmpty else { return }
        let folder = Folder(root: root)
        do {
            try folder.prepare()
        } catch {
            errorText = "Der Ordner lässt sich nicht öffnen: \(error.localizedDescription)"
            isLoaded = true
            return
        }
        self.folder = folder
        files = [:]
        books = []
        pads = []
        todos = []
        todosRaw = nil
        assessment = Assessment()
        assessmentRaw = nil
        signature = ""
        if remember { UserDefaults.standard.set(root.path, forKey: Self.folderKey) }
        await reload(force: true)
        isLoaded = true
        watch()
    }

    func markLoaded() { isLoaded = true }

    private func watch() {
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                await self?.reload(force: false)
            }
        }
    }

    func reload(force: Bool) async {
        guard let folder, dirty.isEmpty, !isReloading else { return }
        isReloading = true
        defer { isReloading = false }
        let known = signature
        let started = revision
        let result = await Task.detached { () -> (Folder.Snapshot?, String, Bool) in
            let uploaded = folder.isInCloud ? folder.isUploaded() : true
            let current = folder.signature()
            guard force || current != known else { return (nil, current, uploaded) }
            let snapshot = folder.load()
            return (snapshot, folder.signature(), uploaded)
        }.value
        guard self.folder?.root == folder.root else { return }
        isUploaded = result.2
        guard let snapshot = result.0, started == revision, dirty.isEmpty else { return }
        apply(snapshot)
        signature = result.1
    }

    private func apply(_ snapshot: Folder.Snapshot) {
        let oldBooks = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
        var state: [UUID: FileState] = [:]
        books = snapshot.books.map { entry in
            var book = entry.item
            state[book.id] = FileState(url: entry.url, raw: entry.raw)
            var candidates = oldBooks[book.id]?.notes ?? []
            for index in book.notes.indices {
                if let match = candidates.firstIndex(where: { $0.sameContent(as: book.notes[index]) }) {
                    book.notes[index].id = candidates.remove(at: match).id
                }
            }
            return book
        }.sorted { ($0.created, $0.title) > ($1.created, $1.title) }
        let oldPads = Dictionary(pads.map { ($0.day, $0.entries) }, uniquingKeysWith: { first, _ in first })
        pads = snapshot.pads.map { entry in
            var pad = entry.item
            state[pad.id] = FileState(url: entry.url, raw: entry.raw)
            var candidates = oldPads[pad.day] ?? []
            for index in pad.entries.indices {
                if let match = candidates.firstIndex(where: { $0.sameContent(as: pad.entries[index]) }) {
                    pad.entries[index].id = candidates.remove(at: match).id
                }
            }
            return pad
        }.sorted { $0.day > $1.day }
        files = state
        todosRaw = snapshot.todos
        var oldTodos = todos
        todos = FileFormat.decodeTodos(snapshot.todos ?? "").map { item in
            var item = item
            if let match = oldTodos.firstIndex(where: { $0.sameContent(as: item) }) { item.id = oldTodos.remove(at: match).id }
            return item
        }
        assessmentRaw = snapshot.assessment
        var oldAnswers = assessment.answers
        assessment = FileFormat.decodeAssessment(snapshot.assessment ?? "")
        for index in assessment.answers.indices {
            if let match = oldAnswers.firstIndex(where: { $0.sameContent(as: assessment.answers[index]) }) { assessment.answers[index].id = oldAnswers.remove(at: match).id }
        }
        unreadable = snapshot.unreadable
    }

    func book(_ id: UUID?) -> Book? { books.first { $0.id == id } }
    func pad(on day: Date) -> DayPad? { pads.first { $0.day == day } }

    func put(_ book: Book) {
        if let index = books.firstIndex(where: { $0.id == book.id }) {
            guard books[index] != book else { return }
            books[index] = book
        } else {
            books.insert(book, at: 0)
        }
        touch(book.id)
    }

    private func put(_ pad: DayPad) {
        if let index = pads.firstIndex(where: { $0.id == pad.id }) {
            pads[index] = pad
        } else {
            pads.append(pad)
            pads.sort { $0.day > $1.day }
        }
        touch(pad.id)
    }

    func addEntry(_ text: String, at date: Date = .now) {
        let day = Calendar.current.startOfDay(for: date)
        var pad = pad(on: day) ?? DayPad(day: day)
        pad.entries.append(DayEntry(time: DateText.time(date), text: text))
        put(pad)
    }

    func editEntry(_ id: UUID, on day: Date, text: String) {
        guard var pad = pad(on: day), let index = pad.entries.firstIndex(where: { $0.id == id }) else { return }
        pad.entries[index].text = text
        put(pad)
    }

    func deleteEntry(_ id: UUID, on day: Date) {
        guard var pad = pad(on: day) else { return }
        pad.entries.removeAll { $0.id == id }
        if pad.entries.isEmpty {
            guard trash(pad.id) else { return }
            pads.removeAll { $0.id == pad.id }
        } else {
            put(pad)
        }
    }

    func addTodo(_ text: String, due: Date?, status: Todo.Status = .open) {
        todos.append(Todo(text: text, status: status, due: due))
        touch(Self.todosID)
    }

    func editTodo(_ id: UUID, text: String, due: Date?) {
        guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
        todos[index].text = text
        todos[index].due = due
        touch(Self.todosID)
    }

    func moveTodo(_ id: UUID, to status: Todo.Status, before target: UUID? = nil) {
        guard id != target, let index = todos.firstIndex(where: { $0.id == id }) else { return }
        var todo = todos.remove(at: index)
        if todo.status != status { todo.doneOn = status == .done ? Calendar.current.startOfDay(for: .now) : nil }
        todo.status = status
        if let position = todos.firstIndex(where: { $0.id == target }) {
            todos.insert(todo, at: position)
        } else if status == .done {
            todos.insert(todo, at: todos.firstIndex(where: \.isDone) ?? todos.count)
        } else {
            todos.append(todo)
        }
        touch(Self.todosID)
    }

    func deleteTodos(_ ids: Set<UUID>) {
        todos.removeAll { ids.contains($0.id) }
        touch(Self.todosID)
    }

    private func saveTodos(_ folder: Folder) throws {
        if FileManager.default.fileExists(atPath: folder.todos.path) {
            guard let onDisk = folder.read(folder.todos) else { throw CocoaError(.fileReadUnknown) }
            if onDisk != todosRaw {
                todos = Merge.todos(mine: todos, base: FileFormat.decodeTodos(todosRaw ?? ""), theirs: FileFormat.decodeTodos(onDisk))
            }
        }
        let raw = FileFormat.encode(todos)
        try folder.write(raw, to: folder.todos)
        todosRaw = raw
    }

    func editAssessment(_ change: (inout Assessment) -> Void) {
        var new = assessment
        change(&new)
        guard new != assessment else { return }
        assessment = new
        touch(Self.assessmentID)
    }

    private func saveAssessment(_ folder: Folder) throws {
        if FileManager.default.fileExists(atPath: folder.assessment.path) {
            guard let onDisk = folder.read(folder.assessment) else { throw CocoaError(.fileReadUnknown) }
            if onDisk != assessmentRaw {
                assessment = Merge.assessment(mine: assessment, base: FileFormat.decodeAssessment(assessmentRaw ?? ""), theirs: FileFormat.decodeAssessment(onDisk))
            }
        }
        let raw = FileFormat.encode(assessment)
        try folder.write(raw, to: folder.assessment)
        assessmentRaw = raw
    }

    func editBook(_ id: UUID, _ change: (inout Book) -> Void) {
        guard var book = book(id) else { return }
        change(&book)
        put(book)
    }

    func deleteBook(_ id: UUID) {
        guard let book = book(id), trash(id) else { return }
        if let cover = book.cover { trashCover(cover) }
        books.removeAll { $0.id == id }
    }

    private func trash(_ id: UUID) -> Bool {
        revision += 1
        dirty.remove(id)
        guard let state = files[id] else { return true }
        do {
            if FileManager.default.fileExists(atPath: state.url.path) {
                try FileManager.default.trashItem(at: state.url, resultingItemURL: nil)
            }
            files[id] = nil
            return true
        } catch {
            errorText = "Löschen hat nicht geklappt: \(error.localizedDescription)"
            return false
        }
    }

    private func trashCover(_ name: String) {
        guard let folder else { return }
        try? FileManager.default.trashItem(at: folder.covers.appendingPathComponent(name), resultingItemURL: nil)
    }

    func coverURL(_ book: Book) -> URL? {
        guard let folder, let cover = book.cover else { return nil }
        return folder.covers.appendingPathComponent(cover)
    }

    func setCover(_ data: Data, for id: UUID) {
        guard let folder, let book = book(id) else { return }
        guard let jpeg = Self.jpeg(from: data) else {
            errorText = "Dieses Bild lässt sich nicht lesen. Nimm ein JPG, PNG oder HEIC."
            return
        }
        let name = "\(FileFormat.fileName(book.title)) \(UUID().uuidString.prefix(6)).jpg"
        do {
            try jpeg.write(to: folder.covers.appendingPathComponent(name), options: .atomic)
        } catch {
            errorText = "Das Cover konnte nicht gespeichert werden: \(error.localizedDescription)"
            return
        }
        if let old = book.cover { trashCover(old) }
        editBook(id) { $0.cover = name }
    }

    static func jpeg(from data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1200
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }

    private func touch(_ id: UUID) {
        revision += 1
        dirty.insert(id)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    func flush() {
        saveTask?.cancel()
        guard let folder, !dirty.isEmpty else { return }
        for id in dirty {
            do {
                try mergeFromDisk(id, folder: folder)
                if id == Self.todosID {
                    try saveTodos(folder)
                } else if id == Self.assessmentID {
                    try saveAssessment(folder)
                } else if let book = book(id) {
                    try save(id, text: FileFormat.encode(book), title: book.title, directory: folder.books, folder: folder)
                } else if let pad = pads.first(where: { $0.id == id }) {
                    try save(id, text: FileFormat.encode(pad), title: DateText.iso(pad.day), directory: folder.notes, folder: folder)
                }
                dirty.remove(id)
            } catch {
                errorText = "Speichern hat nicht geklappt: \(error.localizedDescription)"
            }
        }
        revision += 1
        if dirty.isEmpty {
            signature = signatureAfterSave(folder)
            if folder.isInCloud { isUploaded = false }
        }
    }

    private func signatureAfterSave(_ folder: Folder) -> String {
        let current = folder.signature()
        let expected = Set(files.values.map(\.url.lastPathComponent))
        let present = Set((folder.markdownFiles(in: folder.books) + folder.markdownFiles(in: folder.notes)).map(\.lastPathComponent))
        return present.subtracting(expected).isEmpty ? current : ""
    }

    private func mergeFromDisk(_ id: UUID, folder: Folder) throws {
        guard let state = files[id], FileManager.default.fileExists(atPath: state.url.path) else { return }
        guard let onDisk = folder.read(state.url) else { throw CocoaError(.fileReadUnknown) }
        guard onDisk != state.raw else { return }
        if let index = books.firstIndex(where: { $0.id == id }) {
            let base = FileFormat.decodeBook(state.raw, fallbackTitle: books[index].title).book
            let theirs = FileFormat.decodeBook(onDisk, fallbackTitle: books[index].title).book
            books[index] = Merge.book(mine: books[index], base: base, theirs: theirs)
        } else if let index = pads.firstIndex(where: { $0.id == id }), let theirs = FileFormat.decodeDay(onDisk)?.pad {
            pads[index] = Merge.pad(mine: pads[index], base: FileFormat.decodeDay(state.raw)?.pad, theirs: theirs)
        }
        files[id]?.raw = onDisk
    }

    private func save(_ id: UUID, text: String, title: String, directory: URL, folder: Folder) throws {
        guard let state = files[id] else {
            let url = folder.freeURL(for: title, in: directory)
            try folder.write(text, to: url)
            files[id] = FileState(url: url, raw: text)
            return
        }
        try folder.write(text, to: state.url)
        files[id] = FileState(url: state.url, raw: text)
        let target = folder.freeURL(for: title, in: directory, current: state.url)
        let base = FileFormat.fileName(title)
        let currentName = state.url.deletingPathExtension().lastPathComponent
        let suffix = currentName.hasPrefix(base) ? currentName.dropFirst(base.count) : "x"
        let alreadyFits = suffix.isEmpty || (suffix.first == " " && Int(suffix.dropFirst()) != nil)
        if !alreadyFits, target != state.url, (try? folder.move(state.url, to: target)) != nil {
            files[id] = FileState(url: target, raw: text)
        }
    }
}
