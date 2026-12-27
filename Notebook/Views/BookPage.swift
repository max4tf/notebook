import SwiftUI

struct BookPage: View {
    let book: Book
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @FocusState private var isWriting: Bool
    @State private var deleting: BookNote?

    private var editing: UUID? { app.editing[book.id] }

    private var draft: Binding<String> {
        Binding(get: { app.drafts[book.id] ?? "" }, set: { app.drafts[book.id] = $0 })
    }

    private var draftPage: Binding<String> {
        Binding(get: { app.draftPages[book.id] ?? "" }, set: { app.draftPages[book.id] = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                RoundButton(symbol: "chevron.left", label: "Zurück") { app.openBook = nil }
                    .keyboardShortcut("[", modifiers: .command)
                Spacer()
                status
                Menu {
                    Button("Titel und Autor bearbeiten …") { app.editor = BookEditorTarget(book: book) }
                    Button("Cover ändern …") {
                        if let data = AppModel.chooseImage() { store.setCover(data, for: book.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Theme.card, in: Circle())
                        .contentShape(Circle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Mehr")
                .accessibilityLabel("Mehr")
            }
            .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 32) {
                        CoverView(book: book, titleSize: 19)
                            .frame(width: 148)
                            .coverDrop { store.setCover($0, for: book.id) }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(book.title).font(Theme.display(34)).lineSpacing(-3).lineLimit(3).minimumScaleFactor(0.75).textSelection(.enabled)
                            if !book.author.isEmpty { Text(book.author).font(Theme.body(17)).foregroundStyle(Theme.muted) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(EdgeInsets(top: 16, leading: 18, bottom: 34, trailing: 18))
                    Text(book.countText).font(Theme.display(20, 600)).padding(.leading, 18).padding(.bottom, 8)
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if book.notes.isEmpty {
                            Text("Schreib unten deine erste Notiz zu diesem Buch.")
                                .font(Theme.body(18)).foregroundStyle(Theme.muted).padding(.leading, 18)
                        }
                        ForEach(book.sortedNotes) { note in row(note) }
                    }
                }
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            composer.padding(.top, 8)
        }
        .frame(maxWidth: 860)
        .padding(EdgeInsets(top: 30, leading: 40, bottom: 24, trailing: 40))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if app.wantsWriting {
                app.wantsWriting = false
                isWriting = true
            }
        }
        .confirmationDialog("Diese Notiz löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { note in
            Button("Löschen", role: .destructive) {
                store.editBook(book.id) { $0.notes.removeAll { $0.id == note.id } }
                if editing == note.id { clear() }
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private var status: some View {
        Button { store.editBook(book.id) { $0.isReading.toggle() } } label: {
            HStack(spacing: 8) {
                if !book.isReading { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                Text(book.isReading ? "Als gelesen markieren" : "Gelesen")
            }
            .font(Theme.body(15, 600))
            .padding(.horizontal, 15)
            .frame(height: 40)
            .background(Theme.card, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(book.isReading ? "" : "Wieder auf „Lese ich gerade“ setzen")
        .accessibilityAddTraits(book.isReading ? [] : .isSelected)
    }

    private func row(_ note: BookNote) -> some View {
        EntryRow(label: note.pageLabel, text: note.text, detail: DateText.long(note.date)) {
            app.editing[book.id] = note.id
            app.drafts[book.id] = note.text
            app.draftPages[book.id] = note.page
            isWriting = true
        } onDelete: {
            deleting = note
        }
    }

    private var composer: some View {
        Composer(placeholder: "Was willst du dir merken?", text: draft, isEditing: editing != nil, focus: $isWriting, onSave: save, onCancel: clear) {
            InputField(placeholder: "Seite", text: draftPage, height: 42).frame(width: 84)
        }
    }

    private func save() {
        let text = draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let page = draftPage.wrappedValue.replacingOccurrences(of: "|", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        store.editBook(book.id) { book in
            if let editing, let index = book.notes.firstIndex(where: { $0.id == editing }) {
                book.notes[index].text = text
                book.notes[index].page = page
            } else {
                book.notes.append(BookNote(page: page, text: text))
            }
        }
        clear()
    }

    private func clear() {
        app.editing[book.id] = nil
        app.drafts[book.id] = nil
        app.draftPages[book.id] = nil
    }
}
