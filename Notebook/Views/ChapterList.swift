import SwiftUI

struct ChapterList: View {
    let book: Book
    let selected: String?
    let onPick: (String?) -> Void
    @Environment(NotebookStore.self) private var store
    @State private var isAdding = false
    @State private var renaming: String?
    @State private var name = ""
    @State private var hovered: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        let chapters = book.allChapters
        VStack(alignment: .leading, spacing: 2) {
            Text("Kapitel").font(Theme.display(18, 600)).padding(.bottom, 6).padding(.leading, 10).accessibilityAddTraits(.isHeader)
            if !chapters.isEmpty {
                row("Alle Notizen", nil, count: book.notes.count)
                ForEach(chapters, id: \.self) { chapter in
                    if renaming == chapter {
                        field("Name") { rename(chapter) } onCancel: { renaming = nil }
                    } else {
                        row(chapter, chapter, count: count(chapter))
                            .overlay(alignment: .trailing) {
                                MoreMenu { actions(chapter, in: chapters) }
                                    .background(selected == chapter ? Theme.selected : Theme.paper, in: RoundedRectangle(cornerRadius: 8))
                                    .padding(.trailing, 5)
                                    .opacity(hovered == chapter ? 1 : 0)
                            }
                            .onHover { hovered = $0 ? chapter : hovered == chapter ? nil : hovered }
                            .contextMenu { actions(chapter, in: chapters) }
                    }
                }
                if count("") > 0 { row("Ohne Kapitel", "", count: count("")) }
            }
            if isAdding {
                field(suggestion) { add() } onCancel: { isAdding = false }
            } else {
                Button {
                    renaming = nil
                    name = ""
                    isAdding = true
                    isFocused = true
                } label: {
                    Label("Kapitel hinzufügen", systemImage: "plus")
                }
                .buttonStyle(TextButton())
                .padding(.leading, 2)
            }
        }
        .padding(.horizontal, -10)
    }

    private var suggestion: String { "Kapitel \(book.allChapters.count + 1)" }

    private func count(_ chapter: String) -> Int { book.notes.filter { $0.chapter == chapter }.count }

    private func row(_ title: String, _ value: String?, count: Int) -> some View {
        Button { onPick(value) } label: {
            HStack(spacing: 10) {
                Text(title).font(Theme.body(16, selected == value ? 600 : 400)).lineLimit(1)
                Spacer(minLength: 0)
                Text("\(count)").font(Theme.body(14)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(selected == value ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel("\(title), \(count == 1 ? "1 Notiz" : "\(count) Notizen")")
        .accessibilityAddTraits(selected == value ? .isSelected : [])
    }

    private func field(_ placeholder: String, onSave: @escaping () -> Void, onCancel: @escaping () -> Void) -> some View {
        TextField("", text: $name)
            .textFieldStyle(.plain)
            .placeholder(placeholder, isShown: name.isEmpty, color: Theme.muted)
            .font(Theme.body(16))
            .focused($isFocused)
            .onSubmit(onSave)
            .onExitCommand(perform: onCancel)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.accent, lineWidth: 1.5))
            .onAppear { isFocused = true }
            .accessibilityLabel("Name des Kapitels")
    }

    @ViewBuilder private func actions(_ chapter: String, in chapters: [String]) -> some View {
        Button("Umbenennen") {
            isAdding = false
            name = chapter
            renaming = chapter
        }
        Button("Nach oben") { move(chapter, -1) }.disabled(chapters.first == chapter)
        Button("Nach unten") { move(chapter, 1) }.disabled(chapters.last == chapter)
        Divider()
        Button("Kapitel entfernen, Notizen behalten") {
            store.editBook(book.id) { $0.removeChapter(chapter) }
            if selected == chapter { onPick(nil) }
        }
    }

    private func add() {
        let title = Book.chapterName(name).isEmpty ? suggestion : Book.chapterName(name)
        store.editBook(book.id) { $0.addChapter(title) }
        isAdding = false
        onPick(title)
    }

    private func rename(_ chapter: String) {
        let title = Book.chapterName(name)
        renaming = nil
        guard !title.isEmpty, title != chapter else { return }
        store.editBook(book.id) { $0.renameChapter(chapter, to: title) }
        if selected == chapter { onPick(title) }
    }

    private func move(_ chapter: String, _ step: Int) {
        store.editBook(book.id) { $0.moveChapter(chapter, by: step) }
    }
}
