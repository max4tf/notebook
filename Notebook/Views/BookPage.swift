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
        HStack(alignment: .top, spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { app.openBook = nil } label: { Label("Zurück", systemImage: "chevron.left") }
                        .buttonStyle(TextButton(height: 44))
                        .keyboardShortcut("[", modifiers: .command)
                        .padding(.leading, -8)
                        .padding(.bottom, 12)
                    CoverView(book: book, titleSize: 27)
                        .frame(width: 232)
                        .coverDrop { store.setCover($0, for: book.id) }
                    Text(book.title).font(Theme.display(28)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.top, 24)
                    if !book.author.isEmpty {
                        Text(book.author).font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.top, 4)
                    }
                    status.padding(.top, 18)
                    HStack(spacing: 4) {
                        Button("Bearbeiten") { app.editor = BookEditorTarget(book: book) }
                        Button("Cover ändern") {
                            if let data = AppModel.chooseImage() { store.setCover(data, for: book.id) }
                        }
                    }
                    .buttonStyle(TextButton(size: 14))
                    .padding(.leading, -8)
                    .padding(.top, 10)
                }
                .padding(EdgeInsets(top: 22, leading: 12, bottom: 28, trailing: 12))
            }
            .scrollIndicators(.never)
            .frame(width: 256)

            VStack(alignment: .leading, spacing: 0) {
                Text(book.countText).font(Theme.display(28))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        if book.notes.isEmpty {
                            Text("Schreib unten deine erste Notiz zu diesem Buch.").font(Theme.body(18))
                        }
                        ForEach(book.sortedNotes) { note in row(note) }
                    }
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                composer.padding(.horizontal, -14)
            }
            .padding(EdgeInsets(top: 30, leading: 38, bottom: 24, trailing: 38))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.white, in: RoundedRectangle(cornerRadius: 30))
            .padding(.vertical, 20)
        }
        .padding(.leading, 28)
        .padding(.trailing, 20)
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
        HStack(spacing: 0) {
            ForEach([true, false], id: \.self) { reading in
                Button { store.editBook(book.id) { $0.isReading = reading } } label: {
                    Text(reading ? "Lese ich gerade" : "Gelesen")
                        .font(Theme.body(14, 600))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(book.isReading == reading ? Color.white : .clear, in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(book.isReading == reading ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.segment, in: Capsule())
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
            InputField(placeholder: "Seite", text: draftPage, height: 46, radius: 23).frame(width: 88)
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
