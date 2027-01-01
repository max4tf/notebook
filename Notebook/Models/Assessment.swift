import CryptoKit
import Foundation

struct AssessmentQuestion: Hashable, Sendable {
    var text: String
    var isForOthers = false
    var topic = ""
    var asksForStory = false

    static func == (first: Self, second: Self) -> Bool { first.text == second.text && first.isForOthers == second.isForOthers }

    func hash(into hasher: inout Hasher) {
        hasher.combine(text)
        hasher.combine(isForOthers)
    }

    func draftKey(_ person: String) -> UUID {
        let bytes = Array(Insecure.MD5.hash(data: Data("\(isForOthers)|\(text)|\(person)".utf8)))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    static let ownTopic = "Eigene Fragen"

    static let forMe: [AssessmentQuestion] = [
        ("Motivation", [
            ("Warum willst du Pilot werden?", false),
            ("Warum genau dort und nicht woanders?", false),
            ("Was wird dich an dem Beruf nerven?", false),
            ("Was machst du, wenn es nicht klappt?", false)
        ]),
        ("Dein Weg", [
            ("Wie erzählst du deinen Weg in zwei Minuten?", false),
            ("Auf welche Entscheidung bist du stolz?", true),
            ("Welche Entscheidung würdest du heute anders treffen?", true)
        ]),
        ("Stärken und Schwächen", [
            ("Was kannst du wirklich gut, und woran merkt man das?", true),
            ("Welche Schwäche hat dir schon mal geschadet?", true),
            ("Was tust du gerade gegen diese Schwäche?", false)
        ]),
        ("Im Team", [
            ("Welche Rolle nimmst du in einer Gruppe meistens ein?", false),
            ("Wann hast du dich zurückgehalten, obwohl du etwas wusstest?", true),
            ("Wann hast du die Führung übernommen, obwohl es keiner verlangt hat?", true),
            ("Mit wem arbeitest du schwer zusammen, und was ist dein Anteil daran?", false)
        ]),
        ("Konflikte", [
            ("Welcher Konflikt ist dir im Kopf geblieben, und was war dein Anteil?", true),
            ("Wann hast du nach einem Gespräch deine Meinung geändert?", true),
            ("Wie sagst du jemandem, dass er falsch liegt?", false)
        ]),
        ("Druck und Fehler", [
            ("Wann warst du richtig unter Druck, und was hast du getan?", true),
            ("Was war dein größter Fehler, und was machst du seitdem anders?", true),
            ("Woran merkst du, dass dir etwas zu viel wird?", false)
        ]),
        ("Nach einer Gruppenübung", [
            ("Was hast du in den ersten Minuten gemacht?", false),
            ("Wann hast du andere einbezogen?", false),
            ("Was nimmst du dir für das nächste Mal vor?", false)
        ]),
        ("Was andere sagen", [
            ("Was hat dich an den Antworten der anderen überrascht?", false),
            ("Wo siehst du dich anders, als andere dich sehen?", false)
        ])
    ].flatMap { topic, questions in
        questions.map { AssessmentQuestion(text: $0.0, topic: topic, asksForStory: $0.1) }
    }

    static let forOthers: [AssessmentQuestion] = [
        "Was kann ich besonders gut?",
        "Wie wirke ich in einer Gruppe?",
        "Wann hätte ich mehr sagen sollen?",
        "Wie bin ich, wenn ich gestresst bin?",
        "Wie gehe ich mit Kritik um?",
        "Wann hast du dich über mich geärgert?",
        "Was sollte ich öfter tun, was seltener?",
        "Würdest du mit mir als Pilot fliegen, und warum?"
    ].map { AssessmentQuestion(text: $0, isForOthers: true) }
}

struct AssessmentAnswer: Identifiable, Equatable, Sendable {
    var id = UUID()
    var question: AssessmentQuestion
    var person = ""
    var date = Date.now
    var text: String

    func sameContent(as other: AssessmentAnswer) -> Bool {
        question == other.question && person == other.person && text == other.text && Calendar.current.isDate(date, inSameDayAs: other.date)
    }
}

struct Assessment: Equatable, Sendable {
    var people: [String] = []
    var own: [AssessmentQuestion] = []
    var answers: [AssessmentAnswer] = []

    var isEmpty: Bool { people.isEmpty && own.isEmpty && answers.isEmpty }

    var allPeople: [String] {
        answers.reduce(into: people) { list, answer in
            if answer.question.isForOthers, !answer.person.isEmpty, !list.contains(answer.person) { list.append(answer.person) }
        }
    }

    func questions(forOthers: Bool) -> [AssessmentQuestion] {
        (forOthers ? AssessmentQuestion.forOthers : AssessmentQuestion.forMe) + own.filter { $0.isForOthers == forOthers }
    }

    func answers(to question: AssessmentQuestion, from person: String? = nil) -> [AssessmentAnswer] {
        answers.filter { $0.question == question && (person == nil || $0.person == person) }
    }

    func answered(forOthers: Bool, person: String? = nil) -> Int {
        questions(forOthers: forOthers).filter { !answers(to: $0, from: person).isEmpty }.count
    }

    func complete() -> Assessment {
        var result = self
        for answer in answers { result.add(answer.question) }
        return result
    }

    static func isBuiltIn(_ question: AssessmentQuestion) -> Bool {
        (question.isForOthers ? AssessmentQuestion.forOthers : AssessmentQuestion.forMe).contains(question)
    }

    static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: " ").components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    mutating func add(_ question: AssessmentQuestion) {
        if !Self.isBuiltIn(question), !own.contains(question) { own.append(question) }
    }

    mutating func rename(_ question: AssessmentQuestion, to text: String) {
        var new = question
        new.text = text
        if Self.isBuiltIn(new) || own.contains(new) { own.removeAll { $0 == question } } else { own = own.map { $0 == question ? new : $0 } }
        for index in answers.indices where answers[index].question == question { answers[index].question = new }
    }

    mutating func remove(_ question: AssessmentQuestion) {
        own.removeAll { $0 == question }
        answers.removeAll { $0.question == question }
    }

    mutating func renamePerson(_ old: String, to new: String) {
        let list = allPeople
        people = list.contains(new) ? list.filter { $0 != old } : list.map { $0 == old ? new : $0 }
        for index in answers.indices where answers[index].question.isForOthers && answers[index].person == old { answers[index].person = new }
    }

    mutating func removePerson(_ name: String) {
        people = allPeople.filter { $0 != name }
        answers.removeAll { $0.question.isForOthers && $0.person == name }
    }
}
