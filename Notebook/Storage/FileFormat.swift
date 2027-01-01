import Foundation

enum FileFormat {
    static func encode(_ book: Book) -> String {
        var head = [
            "id: \(book.id.uuidString)",
            "autor: \(oneLine(book.author))",
            "status: \(book.isReading ? "lese ich gerade" : "gelesen")"
        ]
        if let cover = book.cover { head.append("cover: \(cover)") }
        head.append("erstellt: \(DateText.file(book.created))")
        if let finished = book.finished { head.append("beendet: \(DateText.file(finished))") }
        if book.rating > 0 { head.append("bewertung: \(book.rating)") }
        if !book.chapters.isEmpty { head.append("kapitel: \(book.chapters.map(oneLine).joined(separator: " | "))") }
        head += book.extra
        var text = frontmatter(head) + "# \(oneLine(book.title))\n"
        if !book.verdict.isEmpty { text += "\n## Fazit\n\(escape(book.verdict))\n" }
        for note in book.notes {
            let page = note.page.isEmpty ? "" : "Seite \(oneLine(note.page)) | "
            let chapter = note.chapter.isEmpty ? "" : "Kapitel: \(oneLine(note.chapter)) | "
            text += "\n## \(chapter)\(page)\(DateText.file(note.date))\n\(note.isQuote ? quote(note.text) : escape(note.text))\n"
        }
        return text
    }

    static func decodeBook(_ raw: String, fallbackTitle: String) -> (book: Book, hasID: Bool) {
        let (head, body) = split(raw)
        var book = Book(title: fallbackTitle)
        var hasID = false
        for (key, value, line) in head {
            switch key {
            case "id":
                if let id = UUID(uuidString: value) {
                    book.id = id
                    hasID = true
                }
            case "autor": book.author = value
            case "status": book.isReading = !value.lowercased().hasPrefix("gelesen")
            case "cover": book.cover = value.isEmpty ? nil : (value as NSString).lastPathComponent
            case "kapitel":
                for name in value.components(separatedBy: "|").map(Book.chapterName) where !name.isEmpty && !book.chapters.contains(name) { book.chapters.append(name) }
            case "beendet":
                if let date = DateText.parse(value) { book.finished = date } else { book.extra.append(line) }
            case "bewertung":
                if let rating = Int(value), (0...5).contains(rating) { book.rating = rating } else { book.extra.append(line) }
            case "erstellt": book.created = DateText.parse(value) ?? book.created
            default: book.extra.append(line)
            }
        }
        var titleFound = false
        var current: BookNote?
        var isVerdict = false
        var lines: [String] = []

        func close() {
            let quoted = unquote(lines)
            let text = quoted ?? unescape(lines)
            lines = []
            if isVerdict {
                book.verdict = text
                isVerdict = false
            } else if var note = current {
                note.isQuote = quoted != nil && note.text.isEmpty
                note.text = note.text.isEmpty ? text : (text.isEmpty ? note.text : note.text + "\n" + text)
                book.notes.append(note)
            } else if !text.isEmpty {
                book.notes.append(BookNote(date: book.created, text: text, isQuote: quoted != nil))
            }
            current = nil
        }

        for line in body {
            if !titleFound, line.hasPrefix("# ") {
                let title = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
                if !title.isEmpty { book.title = title }
                titleFound = true
            } else if line.hasPrefix("## ") {
                close()
                if line.dropFirst(3).trimmingCharacters(in: .whitespaces) == "Fazit", book.verdict.isEmpty {
                    isVerdict = true
                } else {
                    current = heading(String(line.dropFirst(3)), created: book.created)
                }
            } else {
                lines.append(line)
            }
        }
        close()
        return (book, hasID)
    }

    static func encode(_ pad: DayPad) -> String {
        var text = frontmatter(["id: \(pad.id.uuidString)", "tag: \(DateText.file(pad.day))"] + pad.extra) + "# \(DateText.weekday(pad.day))\n"
        for entry in pad.entries {
            text += "\n## \(entry.time.isEmpty ? "Notiz" : entry.time)\n\(escape(entry.text))\n"
        }
        return text
    }

    static func decodeDay(_ raw: String) -> (pad: DayPad, hasID: Bool)? {
        let (head, body) = split(raw)
        guard let day = head.first(where: { $0.0 == "tag" }).flatMap({ DateText.parse($0.1) }) else { return nil }
        var pad = DayPad(day: Calendar.current.startOfDay(for: day))
        var hasID = false
        for (key, value, line) in head where key != "tag" {
            if key == "id", let id = UUID(uuidString: value) {
                pad.id = id
                hasID = true
            } else {
                pad.extra.append(line)
            }
        }
        var titleFound = false
        var time = ""
        var lines: [String] = []

        func close() {
            let text = unescape(lines)
            if !text.isEmpty { pad.entries.append(DayEntry(time: time, text: text)) }
            lines = []
            time = ""
        }

        for line in body {
            if !titleFound, line.hasPrefix("# ") {
                titleFound = true
            } else if line.hasPrefix("## ") {
                close()
                let heading = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                if heading.wholeMatch(of: #/\d{2}:\d{2}/#) != nil {
                    time = heading
                } else if heading != "Notiz" {
                    lines.append(heading)
                }
            } else {
                lines.append(line)
            }
        }
        close()
        return (pad, hasID)
    }

    static func decodeLooseNote(_ raw: String, fileName: String) -> String {
        var lines = split(raw).body
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        var title = fileName
        if let first = lines.first, first == "#" || first.hasPrefix("# ") {
            title = first.dropFirst().trimmingCharacters(in: .whitespaces)
            lines.removeFirst()
        }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return [title, text].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func encode(_ todos: [Todo]) -> String {
        "# Todos\n\n" + todos.map { todo in
            var line = "- [\(mark(todo.status))] \(oneLine(todo.text))"
            if let due = todo.due { line += " (bis \(DateText.file(due)))" }
            if todo.isDone, let doneOn = todo.doneOn { line += " (erledigt \(DateText.file(doneOn)))" }
            return line + "\n"
        }.joined()
    }

    private static func mark(_ status: Todo.Status) -> String {
        switch status {
        case .open: " "
        case .doing: "/"
        case .done: "x"
        }
    }

    static func decodeTodos(_ raw: String) -> [Todo] {
        split(raw).body.compactMap { line in
            var text = line.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, !text.hasPrefix("#") else { return nil }
            var todo = Todo(text: "")
            if let match = text.firstMatch(of: #/^[-*+]\s+(?:\[([ xX\/]?)\]\s*)?/#) {
                switch match.output.1?.lowercased() {
                case "x": todo.status = .done
                case "/": todo.status = .doing
                default: todo.status = .open
                }
                text = String(text[match.range.upperBound...])
            }
            if todo.isDone, let match = text.firstMatch(of: #/\s*\(erledigt (\d{1,2}\.\d{1,2}\.\d{4})\)$/#) {
                todo.doneOn = DateText.parse(String(match.output.1))
                text = String(text[..<match.range.lowerBound])
            }
            if let match = text.firstMatch(of: #/\s*\(bis (\d{1,2}\.\d{1,2}\.\d{4})\)$/#), let due = DateText.parse(String(match.output.1)) {
                todo.due = due
                text = String(text[..<match.range.lowerBound])
            }
            todo.text = text.trimmingCharacters(in: .whitespaces)
            return todo.text.isEmpty ? nil : todo
        }
    }

    static func encode(_ assessment: Assessment) -> String {
        let people = assessment.allPeople.map(Assessment.clean)
        var text = (people.isEmpty ? "" : frontmatter(["personen: \(people.joined(separator: " | "))"])) + "# Assessment\n"
        for forOthers in [false, true] {
            for question in assessment.questions(forOthers: forOthers) {
                let answers = assessment.answers(to: question)
                guard !answers.isEmpty || !Assessment.isBuiltIn(question) else { continue }
                text += "\n## \(forOthers ? "Frage an andere" : "Frage"): \(oneLine(question.text))\n"
                for answer in answers {
                    let person = forOthers && !answer.person.isEmpty ? "\(Assessment.clean(answer.person)) | " : ""
                    text += "\n### \(person)\(DateText.file(answer.date))\n\(escape(answer.text))\n"
                }
            }
        }
        return text
    }

    static func decodeAssessment(_ raw: String) -> Assessment {
        let (head, body) = split(raw)
        var result = Assessment()
        for (key, value, _) in head where key == "personen" {
            for name in value.components(separatedBy: "|").map(Assessment.clean) where !name.isEmpty && !result.people.contains(name) { result.people.append(name) }
        }
        let today = Calendar.current.startOfDay(for: .now)
        var question: AssessmentQuestion?
        var person = ""
        var date = today
        var lines: [String] = []

        func close() {
            let text = unescape(lines)
            if let question, !text.isEmpty { result.answers.append(AssessmentAnswer(question: question, person: person, date: date, text: text)) }
            lines = []
            person = ""
            date = today
        }

        for line in body {
            if line.hasPrefix("### "), question != nil {
                close()
                var parts = line.dropFirst(4).components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if let last = parts.last, let day = DateText.parse(last) {
                    date = day
                    parts.removeLast()
                }
                person = question?.isForOthers == true ? Assessment.clean(parts.joined(separator: " ")) : ""
            } else if line.hasPrefix("## ") {
                close()
                var title = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                let forOthers = title.hasPrefix("Frage an andere: ")
                if forOthers { title.removeFirst(17) } else if title.hasPrefix("Frage: ") { title.removeFirst(7) }
                let new = AssessmentQuestion(text: title, isForOthers: forOthers)
                question = result.questions(forOthers: forOthers).first { $0 == new } ?? new
                result.add(new)
            } else if !line.hasPrefix("# ") || question != nil {
                lines.append(line)
            }
        }
        close()
        return result
    }

    static func fileName(_ title: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        var name = title.components(separatedBy: forbidden).joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
        while name.hasPrefix(".") { name.removeFirst() }
        name = String(name.prefix(80)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Ohne Titel" : name
    }

    private static func heading(_ text: String, created: Date) -> BookNote {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("Kapitel: ") {
            let parts = trimmed.dropFirst(9).split(separator: "|", maxSplits: 1)
            var note = parts.count > 1 ? heading(String(parts[1]), created: created) : BookNote(date: created, text: "")
            note.chapter = Book.chapterName(parts.first.map(String.init) ?? "")
            return note
        }
        let pattern = #/^(?:(?:Seite|S\.)\s*(.+?)\s*(?:\||$)\s*)?(\d{1,2}\.\d{1,2}\.\d{4})?$/#
        if !trimmed.isEmpty, let match = trimmed.wholeMatch(of: pattern) {
            let date = match.output.2.flatMap { DateText.parse(String($0)) }
            return BookNote(page: match.output.1.map(String.init) ?? "", date: date ?? created, text: "")
        }
        return BookNote(date: created, text: trimmed)
    }

    private static func frontmatter(_ lines: [String]) -> String {
        "---\n" + lines.joined(separator: "\n") + "\n---\n"
    }

    private static func split(_ raw: String) -> (head: [(String, String, String)], body: [String]) {
        var lines = raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { return ([], lines) }
        let head = lines[1..<end].map { line -> (String, String, String) in
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
            return (key, value, line)
        }
        lines.removeSubrange(0...end)
        return (head, lines)
    }

    private static func oneLine(_ text: String) -> String {
        text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    private static func quote(_ text: String) -> String {
        text.components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")
    }

    private static func unquote(_ lines: [String]) -> String? {
        let blank: (String) -> Bool = { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        let content = lines.drop(while: blank).reversed().drop(while: blank).reversed()
        guard !content.isEmpty, content.allSatisfy({ $0.hasPrefix(">") }) else { return nil }
        let text = content.map { String($0.dropFirst($0.hasPrefix("> ") ? 2 : 1)) }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func isMarked(_ line: Substring) -> Bool { line.hasPrefix("#") || line.hasPrefix(">") }

    private static func escape(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            isMarked(line.drop { $0 == "\\" }) ? "\\" + line : line
        }.joined(separator: "\n")
    }

    private static func unescape(_ lines: [String]) -> String {
        lines.map { line in
            line.hasPrefix("\\") && isMarked(line.drop { $0 == "\\" }) ? String(line.dropFirst()) : line
        }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
