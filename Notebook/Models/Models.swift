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

struct Note: Identifiable, Equatable, Sendable {
    var id = UUID()
    var title: String = ""
    var text: String = ""
    var modified: Date = .now
    var extra: [String] = []

    var displayTitle: String { title.isEmpty ? "Ohne Titel" : title }

    func matches(_ query: String) -> Bool {
        query.isEmpty || title.localizedStandardContains(query) || text.localizedStandardContains(query)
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
    static func time(_ date: Date) -> String { formatter("HH:mm").string(from: date) }
    static func parse(_ text: String) -> Date? { formatter("dd.MM.yyyy").date(from: text) }
}
