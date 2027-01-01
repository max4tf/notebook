import AppKit
import SwiftUI

struct AssessmentPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @State private var focus = 0
    @State private var editFocus = 0
    @State private var editing: UUID?
    @State private var deleting: AssessmentAnswer?
    @State private var edge: Edge = .trailing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isForOthers: Bool { app.asksOthers }
    private var questions: [AssessmentQuestion] { store.assessment.questions(forOthers: isForOthers) }
    private var question: AssessmentQuestion { questions.first { $0 == app.assessmentQuestion[isForOthers] } ?? questions[0] }

    private var person: String? {
        guard isForOthers else { return "" }
        let people = store.assessment.allPeople
        guard let wanted = app.assessmentPerson else { return people.count == 1 ? people[0] : nil }
        return people.contains(wanted) ? wanted : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Assessment").font(Theme.display(32))
                Spacer()
                pager
                Spacer()
                mode("Für mich", false)
                mode("Andere fragen", true)
            }
            .padding(.bottom, 16)
            OpenBook {
                AssessmentList(question: question, person: person, isForOthers: isForOthers, onPick: open)
                    .id(isForOthers)
            } right: {
                ZStack {
                    page(question)
                        .id(question)
                        .transition(reduceMotion ? .opacity : .push(from: edge))
                }
                .clipped()
            }
        }
        .padding(EdgeInsets(top: 24, leading: 32, bottom: 32, trailing: 32))
        .confirmationDialog("Diese Antwort löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { answer in
            Button("Löschen", role: .destructive) { store.editAssessment { $0.answers.removeAll { $0.id == answer.id } } }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private func mode(_ title: String, _ value: Bool) -> some View {
        let isOn = isForOthers == value
        return Button {
            editing = nil
            app.asksOthers = value
        } label: {
            Text(title)
                .font(Theme.body(15, 600))
                .foregroundStyle(isOn ? Theme.onAccent : Theme.ink)
                .padding(.horizontal, 17)
                .frame(height: 40)
                .background(isOn ? Theme.accent : Theme.card, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var pager: some View {
        let index = questions.firstIndex(of: question) ?? 0
        return HStack(spacing: 6) {
            RoundButton(symbol: "arrow.left", label: "Vorige Frage", isEnabled: index > 0) { open(questions[index - 1]) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Text("Frage \(index + 1) von \(questions.count)").font(Theme.body(15, 600)).lineLimit(1).frame(width: 130)
            RoundButton(symbol: "arrow.right", label: "Nächste Frage", isEnabled: index < questions.count - 1) { open(questions[index + 1]) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        }
    }

    private func open(_ target: AssessmentQuestion) {
        guard target != question else { return }
        edge = (questions.firstIndex(of: target) ?? questions.count) > (questions.firstIndex(of: question) ?? 0) ? .trailing : .leading
        editing = nil
        withAnimation(.easeInOut(duration: 0.25)) { app.assessmentQuestion[isForOthers] = target }
    }

    private func page(_ question: AssessmentQuestion) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(question.text)
                .font(Theme.display(28)).lineSpacing(-1)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
                .padding(EdgeInsets(top: 38, leading: RuledPage<EmptyView>.margin, bottom: 4, trailing: 32))
            if let person {
                RuledPage { focus += 1 } content: {
                    ForEach(store.assessment.answers(to: question, from: person)) { row($0, detail: DateText.long($0.date)) }
                    writer(question, person)
                }
            } else if store.assessment.allPeople.isEmpty {
                note("Trag links ein, wen du fragen willst. Dann notierst du hier, was die Person sagt.")
            } else {
                let answers = store.assessment.answers(to: question)
                if answers.isEmpty {
                    note("Noch keine Antwort. Wähl links eine Person aus, um ihre Antwort aufzuschreiben.")
                } else {
                    RuledPage {} content: {
                        ForEach(answers) { row($0, detail: "\($0.person.isEmpty ? "Ohne Namen" : $0.person), \(DateText.long($0.date))") }
                    }
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.body(17)).lineSpacing(5).foregroundStyle(Theme.muted)
            .frame(maxWidth: 420, maxHeight: .infinity, alignment: .topLeading)
            .padding(EdgeInsets(top: 18, leading: RuledPage<EmptyView>.margin, bottom: 0, trailing: 32))
    }

    private func draft(_ key: UUID, _ original: String = "") -> Binding<String> {
        Binding(get: { app.drafts[key] ?? original }, set: { app.drafts[key] = $0 })
    }

    private func writer(_ question: AssessmentQuestion, _ person: String) -> some View {
        let key = question.draftKey(person)
        let placeholder = isForOthers ? "Was sagt \(person)?" : question.asksForStory ? "Was war los, was hast du getan, wie ging es aus?" : "Schreib oder diktier einfach los …"
        return PageWriter(key: key, text: draft(key), placeholder: placeholder, hint: "Assessment. \(question.text)", focus: focus) {
            let text = (app.drafts[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            store.editAssessment { $0.answers.append(AssessmentAnswer(question: question, person: person, text: text)) }
            app.drafts[key] = nil
        } margin: {
            MarginLabel(text: "")
        }
        .id(key)
    }

    @ViewBuilder private func row(_ answer: AssessmentAnswer, detail: String) -> some View {
        if editing == answer.id {
            PageWriter(key: answer.id, text: draft(answer.id, answer.text), hint: "Assessment. \(answer.question.text)", focus: editFocus, onCancel: { stopEditing(answer.id) }) {
                let text = (app.drafts[answer.id] ?? answer.text).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                store.editAssessment { all in
                    if let index = all.answers.firstIndex(where: { $0.id == answer.id }) { all.answers[index].text = text }
                }
                stopEditing(answer.id)
            } margin: {
                MarginLabel(text: "")
            }
        } else {
            PageEntry(label: "", text: answer.text, detail: detail) {
                app.drafts[answer.id] = answer.text
                editing = answer.id
                editFocus += 1
            } onDelete: {
                deleting = answer
            }
        }
    }

    private func stopEditing(_ id: UUID) {
        editing = nil
        app.drafts[id] = nil
    }
}

private struct AssessmentList: View {
    private enum Field: Hashable { case person(String?), question(AssessmentQuestion?) }

    let question: AssessmentQuestion
    let person: String?
    let isForOthers: Bool
    let onPick: (AssessmentQuestion) -> Void
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @State private var field: Field?
    @State private var name = ""
    @State private var removingPerson: String?
    @State private var removingQuestion: AssessmentQuestion?
    @State private var hasCopied = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let assessment = store.assessment
        let questions = assessment.questions(forOthers: isForOthers)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if isForOthers { people(assessment, total: questions.count) }
                    ForEach(topics(questions), id: \.self) { topic in
                        heading(topic.isEmpty ? "Fragen" : topic)
                        ForEach(questions.filter { name(of: $0) == topic }, id: \.self) { item in
                            if field == .question(item) {
                                input("Frage") { renameQuestion(item) }
                            } else {
                                row(item, isAnswered: !assessment.answers(to: item, from: person).isEmpty)
                            }
                        }
                    }
                    if field == .question(nil) {
                        input(isForOthers ? "Was willst du wissen?" : "Was willst du dich fragen?") { addQuestion() }.padding(.top, 6)
                    } else {
                        Button { begin(.question(nil)) } label: { Label("Eigene Frage", systemImage: "plus") }
                            .buttonStyle(TextButton()).padding(.leading, 2).padding(.top, 6)
                    }
                    if isForOthers {
                        Button { copy(questions) } label: {
                            Label(hasCopied ? "Kopiert" : "Alle Fragen kopieren", systemImage: hasCopied ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(TextButton()).padding(.leading, 2)
                        .help("Zum Verschicken, zum Beispiel per WhatsApp")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 32, leading: 28, bottom: 30, trailing: 36))
            }
            .scrollIndicators(.never)
            .onAppear { proxy.scrollTo(question) }
            .onChange(of: question) { withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(question) } }
        }
        .confirmationDialog("\(removingPerson ?? "") und alle Antworten löschen?", isPresented: Binding(get: { removingPerson != nil }, set: { if !$0 { removingPerson = nil } }), presenting: removingPerson) { person in
            Button("Löschen", role: .destructive) { removePerson(person) }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
        .confirmationDialog("Frage und Antworten löschen?", isPresented: Binding(get: { removingQuestion != nil }, set: { if !$0 { removingQuestion = nil } }), presenting: removingQuestion) { question in
            Button("Löschen", role: .destructive) { store.editAssessment { $0.remove(question) } }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private func name(of question: AssessmentQuestion) -> String {
        Assessment.isBuiltIn(question) ? question.topic : AssessmentQuestion.ownTopic
    }

    private func topics(_ questions: [AssessmentQuestion]) -> [String] {
        questions.reduce(into: []) { list, question in
            if !list.contains(name(of: question)) { list.append(name(of: question)) }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(Theme.display(18, 600)).padding(EdgeInsets(top: 16, leading: 10, bottom: 5, trailing: 10)).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func people(_ assessment: Assessment, total: Int) -> some View {
        Text("Wen fragst du?").font(Theme.display(18, 600)).padding(EdgeInsets(top: 0, leading: 10, bottom: 5, trailing: 10)).accessibilityAddTraits(.isHeader)
        let people = assessment.allPeople
        if people.count > 1 { personRow("Alle Antworten", nil, count: "") }
        ForEach(people, id: \.self) { item in
            if field == .person(item) {
                input("Name") { renamePerson(item) }
            } else {
                personRow(item, item, count: "\(assessment.answered(forOthers: true, person: item)) von \(total)")
                    .contextMenu {
                        Button("Umbenennen") { begin(.person(item), item) }
                        Button("Löschen …", role: .destructive) {
                            if assessment.answers.contains(where: { $0.question.isForOthers && $0.person == item }) { removingPerson = item } else { removePerson(item) }
                        }
                    }
            }
        }
        if field == .person(nil) {
            input("Name") { addPerson() }
        } else {
            Button { begin(.person(nil)) } label: { Label("Person hinzufügen", systemImage: "plus") }
                .buttonStyle(TextButton()).padding(.leading, 2)
        }
    }

    private func personRow(_ title: String, _ value: String?, count: String) -> some View {
        let isOn = person == value
        return Button { app.assessmentPerson = value } label: {
            HStack(spacing: 10) {
                Text(title).font(Theme.body(16, isOn ? 600 : 400)).lineLimit(1)
                Spacer(minLength: 0)
                Text(count).font(Theme.body(14)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(isOn ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func row(_ item: AssessmentQuestion, isAnswered: Bool) -> some View {
        let isOn = item == question
        return Button { onPick(item) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: isAnswered ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isAnswered ? Theme.accent : Theme.field)
                Text(item.text).font(Theme.body(15, isOn ? 600 : 400)).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isOn ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(item)
        .accessibilityLabel("\(item.text), \(isAnswered ? "beantwortet" : "offen")")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .contextMenu {
            if !Assessment.isBuiltIn(item) {
                Button("Bearbeiten") { begin(.question(item), item.text) }
                Button("Löschen …", role: .destructive) { removingQuestion = item }
            }
        }
    }

    private func input(_ placeholder: String, onSave: @escaping () -> Void) -> some View {
        TextField("", text: $name)
            .textFieldStyle(.plain)
            .placeholder(placeholder, isShown: name.isEmpty, color: Theme.muted)
            .font(Theme.body(16))
            .focused($isFocused)
            .onSubmit(onSave)
            .onExitCommand { field = nil }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.accent, lineWidth: 1.5))
            .onAppear { isFocused = true }
            .accessibilityLabel(placeholder)
    }

    private func begin(_ target: Field, _ text: String = "") {
        name = text
        field = target
        isFocused = true
    }

    private func finish() -> String? {
        let text = Assessment.clean(name)
        field = nil
        return text.isEmpty ? nil : text
    }

    private func addPerson() {
        guard let text = finish() else { return }
        store.editAssessment { if !$0.allPeople.contains(text) { $0.people = $0.allPeople + [text] } }
        app.assessmentPerson = text
    }

    private func renamePerson(_ old: String) {
        guard let text = finish(), text != old else { return }
        store.editAssessment { $0.renamePerson(old, to: text) }
        if app.assessmentPerson == old { app.assessmentPerson = text }
    }

    private func removePerson(_ person: String) {
        store.editAssessment { $0.removePerson(person) }
        if app.assessmentPerson == person { app.assessmentPerson = nil }
    }

    private func addQuestion() {
        guard let text = finish() else { return }
        let new = AssessmentQuestion(text: text, isForOthers: isForOthers)
        store.editAssessment { $0.add(new) }
        onPick(new)
    }

    private func renameQuestion(_ old: AssessmentQuestion) {
        guard let text = finish(), text != old.text else { return }
        store.editAssessment { $0.rename(old, to: text) }
        if question == old || app.assessmentQuestion[isForOthers] == old { app.assessmentQuestion[isForOthers] = AssessmentQuestion(text: text, isForOthers: isForOthers) }
    }

    private func copy(_ questions: [AssessmentQuestion]) {
        let list = questions.enumerated().map { "\($0.offset + 1). \($0.element.text)" }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("Ich bereite mich auf ein Assessment vor und will wissen, wie ich auf andere wirke. Magst du mir ein paar Fragen ehrlich beantworten?\n\n\(list)", forType: .string)
        hasCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            hasCopied = false
        }
    }
}
