import Foundation

struct BookNote: Identifiable, Equatable, Sendable {
    var id = UUID()
    var page: String = ""
    var date: Date = .now
    var text: String
    var isQuote = false
    var chapter = ""

    var pageLabel: String { page.isEmpty ? "" : "S. \(page)" }
    var placeLabel: String { [chapter, pageLabel].filter { !$0.isEmpty }.joined(separator: ", ") }
    var pageNumber: Int { Int(page.prefix { $0.isNumber }) ?? Int.max }

    func sameContent(as other: BookNote) -> Bool {
        page == other.page && text == other.text && isQuote == other.isQuote && chapter == other.chapter && DateText.file(date) == DateText.file(other.date)
    }
}

struct Book: Identifiable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var author: String = ""
    var isReading = true
    var cover: String?
    var created: Date = .now
    var notes: [BookNote] = []
    var verdict = ""
    var rating = 0
    var finished: Date?
    var chapters: [String] = []
    var extra: [String] = []

    var countText: String { notes.count == 1 ? "1 Notiz" : "\(notes.count) Notizen" }

    var sortedNotes: [BookNote] {
        notes.enumerated().sorted {
            ($0.element.pageNumber, $0.offset) < ($1.element.pageNumber, $1.offset)
        }.map(\.element)
    }

    var allChapters: [String] {
        notes.reduce(into: chapters) { list, note in
            if !note.chapter.isEmpty, !list.contains(note.chapter) { list.append(note.chapter) }
        }
    }

    var chapterPages: [String?] {
        let all = allChapters
        guard !all.isEmpty else { return [nil] }
        return [nil] + all + (notes.contains { $0.chapter.isEmpty } ? [""] : [])
    }

    func reading(_ chapter: String? = nil) -> [ReadItem] {
        let pages = allChapters.isEmpty ? [""] : chapter.map { [$0] } ?? chapterPages.compactMap { $0 }
        let start = chapter == nil && !verdict.isEmpty ? [ReadItem(id: id, text: "Fazit.\n\(verdict)")] : []
        return start + pages.flatMap { page in
            sortedNotes.filter { $0.chapter == page }.enumerated().map { index, note in
                ReadItem(id: note.id, text: index == 0 && !page.isEmpty ? "\(page).\n\(note.text)" : note.text)
            }
        }
    }

    func hint(_ chapter: String = "") -> String {
        let place = [author.isEmpty ? "Notiz zum Buch „\(title)“." : "Notiz zum Buch „\(title)“ von \(author).", chapter.isEmpty ? "" : "Kapitel: \(chapter)."]
        return (place + notes.suffix(2).map { String($0.text.prefix(160)) }).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func chapterName(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: " ").components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    mutating func addChapter(_ name: String) {
        chapters = allChapters
        if !chapters.contains(name) { chapters.append(name) }
    }

    mutating func renameChapter(_ old: String, to new: String) {
        let list = allChapters
        chapters = list.contains(new) ? list.filter { $0 != old } : list.map { $0 == old ? new : $0 }
        for index in notes.indices where notes[index].chapter == old { notes[index].chapter = new }
    }

    mutating func removeChapter(_ name: String) {
        chapters = allChapters.filter { $0 != name }
        for index in notes.indices where notes[index].chapter == name { notes[index].chapter = "" }
    }

    mutating func moveChapter(_ name: String, by step: Int) {
        var list = allChapters
        guard let index = list.firstIndex(of: name), list.indices.contains(index + step) else { return }
        list.swapAt(index, index + step)
        chapters = list
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || ([title, author, verdict] + allChapters + notes.map(\.text)).contains { $0.localizedStandardContains(query) }
    }
}

struct DayEntry: Identifiable, Equatable, Sendable {
    var id = UUID()
    var time: String = ""
    var text: String

    func sameContent(as other: DayEntry) -> Bool { time == other.time && text == other.text }
}

struct DayPad: Identifiable, Equatable, Sendable {
    var id = UUID()
    var day: Date
    var entries: [DayEntry] = []
    var extra: [String] = []

    func matches(_ query: String) -> Bool {
        query.isEmpty || DateText.weekday(day).localizedStandardContains(query) || entries.contains { $0.text.localizedStandardContains(query) }
    }

    mutating func merge(_ other: [DayEntry]) {
        for entry in other where !entries.contains(where: { $0.sameContent(as: entry) }) { entries.append(entry) }
        entries = entries.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
    }
}

struct Todo: Identifiable, Equatable, Sendable {
    enum Status: CaseIterable, Sendable {
        case open, doing, done

        var title: String {
            switch self {
            case .open: "Zu tun"
            case .doing: "In Arbeit"
            case .done: "Erledigt"
            }
        }
    }

    var id = UUID()
    var text: String
    var status = Status.open
    var due: Date?
    var doneOn: Date?

    var isDone: Bool { status == .done }

    func sameContent(as other: Todo) -> Bool {
        text == other.text && status == other.status && due == other.due
    }
}

enum DateText {
    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = format
        return formatter
    }

    static func file(_ date: Date) -> String { formatter("dd.MM.yyyy").string(from: date) }
    static func long(_ date: Date) -> String { formatter("d. MMMM yyyy").string(from: date) }
    static func weekday(_ date: Date) -> String { formatter("EEEE, d. MMMM yyyy").string(from: date) }
    static func iso(_ date: Date) -> String { formatter("yyyy-MM-dd").string(from: date) }
    static func time(_ date: Date) -> String { formatter("HH:mm").string(from: date) }

    static func number(_ date: Date) -> String { formatter("d").string(from: date) }
    static func short(_ date: Date) -> String { formatter("EEEEEE").string(from: date) }
    static func month(_ date: Date) -> String { formatter("MMMM").string(from: date) }
    static func monthYear(_ date: Date) -> String { formatter("MMMM yyyy").string(from: date) }

    static func heading(_ day: Date) -> String {
        let weekday = formatter("EEEE").string(from: day)
        let title = title(day)
        return title == weekday ? weekday : "\(title), \(weekday)"
    }

    static func due(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Heute" }
        if Calendar.current.isDateInTomorrow(day) { return "Morgen" }
        if Calendar.current.isDateInYesterday(day) { return "Gestern" }
        return formatter("EE, d. MMMM").string(from: day)
    }

    static func title(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Heute" }
        if Calendar.current.isDateInYesterday(day) { return "Gestern" }
        return formatter("EEEE").string(from: day)
    }

    static func parse(_ text: String) -> Date? { formatter("dd.MM.yyyy").date(from: text) }
}
