import Foundation

struct BookNote: Identifiable, Equatable, Sendable {
    var id = UUID()
    var page: String = ""
    var date: Date = .now
    var text: String

    var pageLabel: String { page.isEmpty ? "" : "S. \(page)" }
    var pageNumber: Int { Int(page.prefix { $0.isNumber }) ?? Int.max }

    func sameContent(as other: BookNote) -> Bool {
        page == other.page && text == other.text && DateText.file(date) == DateText.file(other.date)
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
    var extra: [String] = []

    var countText: String { notes.count == 1 ? "1 Notiz" : "\(notes.count) Notizen" }

    var sortedNotes: [BookNote] {
        notes.enumerated().sorted {
            ($0.element.pageNumber, $0.offset) < ($1.element.pageNumber, $1.offset)
        }.map(\.element)
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || ([title, author] + notes.map(\.text)).contains { $0.localizedStandardContains(query) }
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

    static func title(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Heute" }
        if Calendar.current.isDateInYesterday(day) { return "Gestern" }
        return formatter("EEEE").string(from: day)
    }

    static func relative(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) || Calendar.current.isDateInYesterday(day) { return title(day) }
        return formatter("EE, d. MMMM yyyy").string(from: day)
    }

    static func parse(_ text: String) -> Date? { formatter("dd.MM.yyyy").date(from: text) }
}
