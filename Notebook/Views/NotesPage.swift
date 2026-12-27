import SwiftUI

struct NotesPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @State private var isDeleting = false

    private var shown: [Note] { store.notes.filter { $0.matches(app.query) } }
    private var current: Note? { store.note(app.openNote) ?? shown.first }

    var body: some View {
        @Bindable var app = app
        Spread {
            VStack(alignment: .leading, spacing: 14) {
                Text("Notizen").font(Theme.display(30))
                InputField(placeholder: "Notizen durchsuchen", text: $app.query)
                Button { app.newNote(in: store) } label: { Text("Neue Notiz").frame(maxWidth: .infinity) }
                    .buttonStyle(FilledButton())
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(shown) { row($0) }
                    }
                    if shown.isEmpty, !app.query.isEmpty {
                        Text("Keine Notiz passt zu deiner Suche.").frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .scrollIndicators(.never)
            }
            .padding(EdgeInsets(top: 28, leading: 24, bottom: 20, trailing: 34))
        } right: {
            if let note = current {
                editor(note).id(note.id)
            } else {
                Text("Hier ist Platz für alles, was zu keinem Buch gehört.")
                    .font(Theme.body(17))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(EdgeInsets(top: 38, leading: 48, bottom: 0, trailing: 40))
            }
        }
        .confirmationDialog("„\(current?.displayTitle ?? "")“ löschen?", isPresented: $isDeleting) {
            Button("Löschen", role: .destructive) {
                if let id = current?.id {
                    app.openNote = nil
                    store.deleteNote(id)
                }
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("Die Datei landet im Papierkorb.")
        }
    }

    private func row(_ note: Note) -> some View {
        Button { app.openNote = note.id } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(note.displayTitle).font(Theme.body(15, 600)).lineLimit(1)
                Text(note.text.isEmpty ? DateText.long(note.modified) : note.text.replacingOccurrences(of: "\n", with: " "))
                    .font(Theme.body(14)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(note.id == current?.id ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(note.id == current?.id ? .isSelected : [])
    }

    private func editor(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                TextField("", text: Binding(get: { store.note(note.id)?.title ?? "" }, set: { value in store.editNote(note.id) { $0.title = value } }),
                          prompt: Text("Titel").foregroundStyle(Theme.muted))
                    .textFieldStyle(.plain)
                    .font(Theme.display(30))
                    .accessibilityLabel("Titel")
                MoreMenu { Button("Notiz löschen …", role: .destructive) { isDeleting = true } }
            }
            Text("Geändert am \(DateText.long(note.modified))").font(Theme.body(14)).foregroundStyle(Theme.muted).padding(.bottom, 20)
            PaperEditor(placeholder: "Schreib los", text: Binding(
                get: { store.note(note.id)?.text ?? "" },
                set: { value in store.editNote(note.id) { $0.text = value } }))
                .padding(.leading, -5)
        }
        .padding(EdgeInsets(top: 34, leading: 48, bottom: 24, trailing: 36))
    }
}
