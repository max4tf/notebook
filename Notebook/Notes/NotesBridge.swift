import Foundation

struct NotesFolder: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var account: String
}

struct RemoteNote: Codable, Sendable {
    var id: String
    var name: String
    var modified: Double
    var locked: Bool
}

struct RemoteDetail: Codable, Sendable {
    var id: String
    var modified: Double
    var text: String
    var attachments: Int
}

protocol NotesBridge: Sendable {
    func folders() async throws -> [NotesFolder]
    func createFolder(_ name: String) async throws -> NotesFolder
    func list(folder: String) async throws -> [RemoteNote]
    func detail(_ id: String) async throws -> RemoteDetail
    func create(folder: String, html: String) async throws -> RemoteDetail
    func update(_ id: String, html: String) async throws -> RemoteDetail
    func delete(_ id: String) async throws
}

struct NotesError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

struct AppleNotesBridge: NotesBridge {
    static let script = """
    function detail(N, id) {
      const n = N.notes.byId(id);
      return { id: id, modified: n.modificationDate().getTime(), text: n.plaintext() || '', attachments: n.attachments.length };
    }
    function run(argv) {
      const N = Application('Notes');
      const command = argv[0];
      if (command === 'folders') {
        const out = [];
        N.accounts().forEach(a => a.folders().forEach(f => out.push({ id: f.id(), name: f.name(), account: a.name() })));
        return JSON.stringify(out);
      }
      if (command === 'createFolder') {
        const account = N.defaultAccount();
        const f = N.Folder({ name: argv[1] });
        account.folders.push(f);
        return JSON.stringify({ id: f.id(), name: f.name(), account: account.name() });
      }
      if (command === 'list') {
        const f = N.folders.byId(argv[1]);
        f.name();
        const ids = f.notes.id(), names = f.notes.name(), dates = f.notes.modificationDate(), locked = f.notes.passwordProtected();
        return JSON.stringify(ids.map((id, i) => ({ id: id, name: names[i] || '', modified: dates[i].getTime(), locked: !!locked[i] })));
      }
      if (command === 'detail') return JSON.stringify(detail(N, argv[1]));
      if (command === 'create') {
        const n = N.Note({ body: argv[2] });
        N.folders.byId(argv[1]).notes.push(n);
        return JSON.stringify(detail(N, n.id()));
      }
      if (command === 'update') {
        N.notes.byId(argv[1]).body = argv[2];
        return JSON.stringify(detail(N, argv[1]));
      }
      if (command === 'delete') {
        N.delete(N.notes.byId(argv[1]));
        return '{}';
      }
    }
    """

    func folders() async throws -> [NotesFolder] {
        let hidden = ["Zuletzt gelöscht", "Recently Deleted"]
        return try await call(["folders"], as: [NotesFolder].self).filter { !hidden.contains($0.name) }
    }

    func createFolder(_ name: String) async throws -> NotesFolder { try await call(["createFolder", name], as: NotesFolder.self) }
    func list(folder: String) async throws -> [RemoteNote] { try await call(["list", folder], as: [RemoteNote].self) }
    func detail(_ id: String) async throws -> RemoteDetail { try await call(["detail", id], as: RemoteDetail.self) }
    func create(folder: String, html: String) async throws -> RemoteDetail { try await call(["create", folder, html], as: RemoteDetail.self) }
    func update(_ id: String, html: String) async throws -> RemoteDetail { try await call(["update", id, html], as: RemoteDetail.self) }
    func delete(_ id: String) async throws { _ = try await run(["delete", id]) }

    private func call<T: Decodable>(_ arguments: [String], as type: T.Type) async throws -> T {
        try JSONDecoder().decode(type, from: try await run(arguments))
    }

    private func run(_ arguments: [String]) async throws -> Data {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", "-e", Self.script] + arguments
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            let watchdog = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: watchdog)
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            watchdog.cancel()
            guard process.terminationStatus == 0 else { throw NotesError(text: Self.describe(message)) }
            return data
        }.value
    }

    private static func describe(_ message: String) -> String {
        if message.contains("-1743") {
            return "Notebook darf noch nicht auf Apple Notizen zugreifen. Erlaube es in den Systemeinstellungen unter Datenschutz & Sicherheit, Automation."
        }
        if message.contains("-1712") {
            return "Apple Notizen hat nicht geantwortet. Erlaube Notebook den Zugriff, falls dein Mac danach fragt, und versuch es noch einmal."
        }
        if message.contains("-1728") || message.contains("-1719") {
            return "Der verknüpfte Ordner oder eine Notiz wurde in Apple Notizen nicht gefunden."
        }
        let short = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return short.isEmpty ? "Apple Notizen antwortet nicht." : "Apple Notizen meldet: \(short)"
    }
}
