import SwiftUI

struct BookPage: View {
    let book: Book
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @State private var focus = 0
    @State private var editFocus = 0
    @State private var deleting: BookNote?
    @State private var edge: Edge = .trailing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var editing: UUID? { app.editing[book.id] }

    private var draft: Binding<String> {
        Binding(get: { app.drafts[book.id] ?? "" }, set: { app.drafts[book.id] = $0 })
    }

    private func draftPage(_ id: UUID) -> Binding<String> {
        Binding(get: { app.draftPages[id] ?? "" }, set: { app.draftPages[id] = $0 })
    }

    private var chapter: String? {
        guard let wanted = app.openChapter[book.id], book.chapterPages.contains(wanted) else { return nil }
        return wanted
    }

    private func open(_ target: String?) {
        guard target != chapter else { return }
        let pages = book.chapterPages
        edge = (pages.firstIndex(of: target) ?? pages.count) > (pages.firstIndex(of: chapter) ?? 0) ? .trailing : .leading
        if let editing { clear(editing) }
        withAnimation(.easeInOut(duration: 0.25)) { app.openChapter[book.id] = target }
    }

    private func draftQuote(_ id: UUID) -> Binding<Bool> {
        Binding(get: { app.draftQuotes[id] ?? false }, set: { app.draftQuotes[id] = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                RoundButton(symbol: "chevron.left", label: "Zurück") { app.openBook = nil }
                    .keyboardShortcut("[", modifiers: .command)
                Spacer()
                if !book.allChapters.isEmpty { pager }
                Spacer()
                ReadButton(items: book.reading(chapter), title: chapter == nil ? book.title : title(chapter))
                status
                Menu {
                    if !book.isReading { Button("Fazit bearbeiten …") { app.finishing = book } }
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
            .padding(.bottom, 16)
            OpenBook {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        CoverView(book: book, titleSize: 16)
                            .frame(width: 124)
                            .coverDrop { store.setCover($0, for: book.id) }
                            .padding(.bottom, 22)
                        Text(book.title).font(Theme.display(27)).lineSpacing(-2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        if !book.author.isEmpty { Text(book.author).font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.top, 8) }
                        if book.rating > 0 { Stars(rating: book.rating, size: 17).padding(.top, 16) }
                        if !book.verdict.isEmpty {
                            Text(book.verdict).font(Theme.body(17)).lineSpacing(5).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                        }
                        Text(book.finished.map { "\(book.countText), beendet am \(DateText.long($0))" } ?? book.countText)
                            .font(Theme.body(15)).foregroundStyle(Theme.muted).padding(.top, 14)
                        ChapterList(book: book, selected: chapter, onPick: open).padding(.top, 26)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(EdgeInsets(top: 40, leading: 38, bottom: 30, trailing: 44))
                }
                .scrollIndicators(.never)
            } right: {
                ZStack {
                    page(chapter)
                        .id(chapter)
                        .transition(reduceMotion ? .opacity : .push(from: edge))
                }
                .clipped()
            }
        }
        .padding(EdgeInsets(top: 24, leading: 32, bottom: 32, trailing: 32))
        .onAppear {
            if app.wantsWriting {
                app.wantsWriting = false
                if let last = book.notes.last?.chapter, !last.isEmpty { app.openChapter[book.id] = last }
                focus += 1
            }
        }
        .confirmationDialog("Diese Notiz löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { note in
            Button("Löschen", role: .destructive) {
                store.editBook(book.id) { $0.notes.removeAll { $0.id == note.id } }
                clear(note.id)
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private var pager: some View {
        let pages = book.chapterPages
        let index = pages.firstIndex(of: chapter) ?? 0
        return HStack(spacing: 6) {
            RoundButton(symbol: "arrow.left", label: "Voriges Kapitel", isEnabled: index > 0) { open(pages[index - 1]) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Text(title(chapter)).font(Theme.body(15, 600)).lineLimit(1).frame(width: 190)
            RoundButton(symbol: "arrow.right", label: "Nächstes Kapitel", isEnabled: index < pages.count - 1) { open(pages[index + 1]) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        }
    }

    private func title(_ chapter: String?) -> String {
        guard let chapter else { return "Alle Notizen" }
        return chapter.isEmpty ? "Ohne Kapitel" : chapter
    }

    private func page(_ chapter: String?) -> some View {
        RuledPage { focus += 1 } content: {
            if book.allChapters.isEmpty {
                ForEach(book.sortedNotes) { row($0) }
            } else if let chapter {
                heading(chapter)
                ForEach(book.sortedNotes.filter { $0.chapter == chapter }) { row($0) }
            } else {
                let used = book.chapterPages.compactMap { $0 }.filter { name in book.notes.contains { $0.chapter == name } }
                ForEach(used, id: \.self) { name in
                    heading(name, isFirst: name == used.first)
                    ForEach(book.sortedNotes.filter { $0.chapter == name }) { row($0) }
                }
            }
            PageWriter(key: book.id, text: draft, placeholder: placeholder(chapter), isQuote: draftQuote(book.id), hint: book.hint(chapter ?? ""), focus: focus) { save() } margin: {
                PageNumberField(page: draftPage(book.id))
            }
        }
    }

    private func placeholder(_ chapter: String?) -> String {
        guard let chapter, !chapter.isEmpty else { return "Hier weiterschreiben …" }
        return "Notiz zu „\(chapter)“ …"
    }

    private func heading(_ chapter: String, isFirst: Bool = true) -> some View {
        Text(title(chapter))
            .font(Theme.display(22)).lineLimit(1)
            .frame(height: PageText.line * (isFirst ? 1 : 2), alignment: .bottomLeading)
            .padding(.leading, RuledPage<EmptyView>.margin)
            .accessibilityAddTraits(.isHeader)
    }

    private var status: some View {
        Button {
            let isDone = book.isReading
            store.editBook(book.id) {
                $0.isReading = !isDone
                $0.finished = isDone ? .now : nil
            }
            if isDone { app.finishing = store.book(book.id) }
        } label: {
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

    @ViewBuilder private func row(_ note: BookNote) -> some View {
        if editing == note.id {
            PageWriter(
                key: note.id, text: Binding(get: { app.drafts[note.id] ?? note.text }, set: { app.drafts[note.id] = $0 }),
                isQuote: draftQuote(note.id), hint: book.hint(note.chapter), focus: editFocus, onCancel: { clear(note.id) }, onSave: { save(note.id) }
            ) {
                PageNumberField(page: draftPage(note.id))
            }
        } else {
            PageEntry(id: note.id, label: note.pageLabel, text: note.text, detail: DateText.long(note.date), isQuote: note.isQuote, onQuote: {
                store.editBook(book.id) { book in
                    if let index = book.notes.firstIndex(where: { $0.id == note.id }) { book.notes[index].isQuote.toggle() }
                }
            }, chapters: book.allChapters, chapter: note.chapter, onChapter: { name in
                store.editBook(book.id) { book in
                    if let index = book.notes.firstIndex(where: { $0.id == note.id }) { book.notes[index].chapter = name }
                }
            }, onRead: { app.reader.play(book.reading(chapter), title: chapter == nil ? book.title : title(chapter), from: note.id) }) {
                app.editing[book.id] = note.id
                app.drafts[note.id] = note.text
                app.draftPages[note.id] = note.page
                app.draftQuotes[note.id] = note.isQuote
                editFocus += 1
            } onDelete: {
                deleting = note
            }
        }
    }

    private func save(_ id: UUID? = nil) {
        let key = id ?? book.id
        let text = (app.drafts[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let page = (app.draftPages[key] ?? "").replacingOccurrences(of: "|", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let isQuote = app.draftQuotes[key] ?? false
        store.editBook(book.id) { book in
            if let id, let index = book.notes.firstIndex(where: { $0.id == id }) {
                book.notes[index].text = text
                book.notes[index].page = page
                book.notes[index].isQuote = isQuote
            } else {
                book.notes.append(BookNote(page: page, text: text, isQuote: isQuote, chapter: chapter ?? ""))
            }
        }
        clear(key)
        focus += 1
    }

    private func clear(_ key: UUID) {
        if editing == key { app.editing[book.id] = nil }
        app.drafts[key] = nil
        app.draftPages[key] = nil
        app.draftQuotes[key] = nil
    }
}

private struct PageNumberField: View {
    @Binding var page: String

    var body: some View {
        TextField("", text: $page)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .overlay(alignment: .trailing) {
                if page.isEmpty { Text("Seite").foregroundStyle(Theme.muted).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .font(Theme.body(15, 600))
            .foregroundStyle(Theme.accent)
            .frame(width: 50)
            .padding(.trailing, 20)
            .offset(y: 1)
            .help("Seitenzahl im Buch")
            .accessibilityLabel("Seite")
    }
}
