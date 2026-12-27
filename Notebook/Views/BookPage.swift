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
        Spread {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { app.openBook = nil } label: { Label("Zurück", systemImage: "chevron.left") }
                        .buttonStyle(TextButton())
                        .keyboardShortcut("[", modifiers: .command)
                        .padding(.leading, -8)
                        .padding(.bottom, 18)
                    CoverView(book: book, titleSize: 25)
                        .frame(width: 212)
                        .coverDrop { store.setCover($0, for: book.id) }
                    Button("Cover ändern") {
                        if let data = AppModel.chooseImage() { store.setCover(data, for: book.id) }
                    }
                    .buttonStyle(TextButton())
                    .padding(.leading, -8)
                    .padding(.vertical, 12)
                    Text(book.title).font(Theme.display(30)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    if !book.author.isEmpty {
                        Text(book.author).font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.top, 5)
                    }
                    status.padding(.top, 20)
                    Button("Buch bearbeiten") { app.editor = BookEditorTarget(book: book) }
                        .buttonStyle(TextButton())
                        .padding(.leading, -8)
                        .padding(.top, 10)
                }
                .padding(EdgeInsets(top: 20, leading: 32, bottom: 24, trailing: 36))
            }
            .scrollIndicators(.never)
        } right: {
            VStack(alignment: .leading, spacing: 0) {
                Text(book.countText).font(Theme.display(26)).padding(.bottom, 18)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        if book.notes.isEmpty {
                            Text("Schreib unten deine erste Notiz zu diesem Buch.").font(Theme.body(17))
                        }
                        ForEach(book.sortedNotes) { note in row(note) }
                    }
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                composer
            }
            .padding(EdgeInsets(top: 34, leading: 44, bottom: 24, trailing: 28))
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
        HStack(spacing: 0) {
            ForEach([true, false], id: \.self) { reading in
                Button { store.editBook(book.id) { $0.isReading = reading } } label: {
                    Text(reading ? "Lese ich gerade" : "Gelesen")
                        .font(Theme.body(14, 600))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(book.isReading == reading ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(book.isReading == reading ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.segment, in: RoundedRectangle(cornerRadius: 8))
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
            Text("Seite").font(Theme.body(15, 500))
            InputField(placeholder: "", text: draftPage).frame(width: 76).accessibilityLabel("Seite")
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
