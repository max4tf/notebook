import SwiftUI

struct LibraryPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @FocusState private var isSearching: Bool

    private var shown: [Book] { store.books.filter { $0.matches(app.query) } }
    private var todos: [Todo] { app.query.isEmpty ? [] : store.todos.filter { $0.text.localizedStandardContains(app.query) } }
    private var days: [DayPad] { app.query.isEmpty ? [] : store.pads.filter { $0.matches(app.query) } }

    var body: some View {
        @Bindable var app = app
        let reading = shown.filter(\.isReading)
        let done = shown.filter { !$0.isReading }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text(app.ownerName.isEmpty ? "Notebook" : "Notebook von \(app.ownerName)")
                        .font(Theme.display(32)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 20)
                    InputField(placeholder: "Suchen", text: $app.query).focused($isSearching).frame(width: 250)
                    Button { app.editor = BookEditorTarget() } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 44, height: 44)
                            .background(Theme.accent, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Buch eintragen")
                    .accessibilityLabel("Buch eintragen")
                }
                .padding(.bottom, 32)

                if !store.unreadable.isEmpty {
                    Text("Diese Dateien konnten nicht gelesen werden: \(store.unreadable.joined(separator: ", "))")
                        .padding(.bottom, 24)
                }
                if store.books.isEmpty, app.query.isEmpty { empty }
                if !reading.isEmpty {
                    heading("Lese ich gerade")
                    Group {
                        if reading.count == 1, let book = reading.first {
                            ReadingCard(book: book, isLarge: true)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 400), spacing: 20, alignment: .top)], spacing: 20) {
                                ForEach(reading) { ReadingCard(book: $0) }
                            }
                        }
                    }
                    .padding(.bottom, 38)
                }
                if !done.isEmpty {
                    heading("Gelesen")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 26, alignment: .top)], alignment: .leading, spacing: 32) {
                        ForEach(done) { BookTile(book: $0) }
                    }
                    .padding(.bottom, 38)
                }
                if !days.isEmpty {
                    heading("Notizen")
                    VStack(spacing: 8) { ForEach(days) { dayRow($0) } }
                        .padding(.bottom, 38)
                }
                if !todos.isEmpty {
                    heading("Todos")
                    VStack(spacing: 8) { ForEach(todos) { todoRow($0) } }
                }
                if !app.query.isEmpty, shown.isEmpty, days.isEmpty, todos.isEmpty {
                    Text("Nichts gefunden.").font(Theme.body(17))
                }
            }
            .padding(EdgeInsets(top: 30, leading: 40, bottom: 20, trailing: 40))
        }
        .onAppear { if app.wantsSearch { focusSearch() } }
        .onChange(of: app.wantsSearch) { if app.wantsSearch { focusSearch() } }
    }

    private func focusSearch() {
        app.wantsSearch = false
        isSearching = true
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(Theme.display(20, 600)).padding(.bottom, 14).accessibilityAddTraits(.isHeader)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Welches Buch liest du gerade?").font(Theme.display(30))
            Text("Trag es mit Cover ein und sammle hier deine Notizen dazu.").font(Theme.body(17)).foregroundStyle(Theme.muted)
            Button("Buch eintragen") { app.editor = BookEditorTarget() }.buttonStyle(FilledButton(height: 48)).fixedSize()
        }
        .padding(36)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func todoRow(_ todo: Todo) -> some View {
        Button {
            app.query = ""
            app.section = .todos
        } label: {
            HStack(spacing: 14) {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent)
                Text(todo.text).strikethrough(todo.isDone).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let due = todo.due, !todo.isDone { Text(DateText.due(due)).foregroundStyle(Theme.muted) }
            }
            .padding(16)
            .card(radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func dayRow(_ pad: DayPad) -> some View {
        let hit = pad.entries.first { $0.text.localizedStandardContains(app.query) } ?? pad.entries.first
        return Button {
            app.query = ""
            app.openDay = Calendar.current.isDateInToday(pad.day) ? nil : pad.day
            app.section = .notes
        } label: {
            HStack(spacing: 16) {
                Image(systemName: "calendar").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(DateText.weekday(pad.day)).font(Theme.body(15, 600))
                    Text(hit?.text.replacingOccurrences(of: "\n", with: " ") ?? "").foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .card(radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct ReadingCard: View {
    let book: Book
    var isLarge = false
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(alignment: isLarge ? .center : .top, spacing: isLarge ? 44 : 22) {
            CoverView(book: book, titleSize: isLarge ? 26 : 17).frame(width: isLarge ? 212 : 138)
            VStack(alignment: .leading, spacing: 0) {
                Text(book.title)
                    .font(Theme.display(isLarge ? 38 : 21))
                    .lineSpacing(-3)
                    .lineLimit(isLarge ? 3 : 2)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 2)
                if !book.author.isEmpty {
                    Text(book.author).font(Theme.body(isLarge ? 17 : 15)).foregroundStyle(Theme.muted).lineLimit(1).padding(.top, isLarge ? 8 : 3)
                }
                Text(book.notes.last?.text ?? "Noch keine Notiz.")
                    .font(Theme.body(isLarge ? 18 : 16)).lineSpacing(4).lineLimit(isLarge ? 3 : 4)
                    .foregroundStyle(book.notes.isEmpty ? Theme.muted : Theme.ink)
                    .padding(.top, isLarge ? 20 : 12)
                if isLarge { Color.clear.frame(height: 26) } else { Spacer(minLength: 12) }
                HStack(spacing: 10) {
                    if isLarge {
                        write.buttonStyle(FilledButton())
                        if !book.notes.isEmpty { Button(book.countText) { app.openBook = book.id }.buttonStyle(SoftButton(height: 44)) }
                    } else {
                        write.buttonStyle(SoftButton())
                    }
                }
            }
            .frame(maxWidth: 620, alignment: .leading)
            Spacer(minLength: 0)
        }
        .frame(height: isLarge ? 318 : 207)
        .padding(isLarge ? 32 : 20)
        .card(radius: isLarge ? 28 : 24)
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .onTapGesture { app.openBook = book.id }
        .accessibilityAction(named: "Öffnen") { app.openBook = book.id }
        .contextMenu {
            Button("Öffnen") { app.openBook = book.id }
            Button("Buch bearbeiten …") { app.editor = BookEditorTarget(book: book) }
        }
    }

    private var write: some View {
        Button("Notiz schreiben") {
            app.wantsWriting = true
            app.openBook = book.id
        }
    }
}

private struct BookTile: View {
    let book: Book
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.openBook = book.id } label: {
            VStack(alignment: .leading, spacing: 12) {
                CoverView(book: book, titleSize: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(book.title).font(Theme.body(15, 600)).lineLimit(2)
                    if !book.author.isEmpty { Text(book.author).font(Theme.body(14)).foregroundStyle(Theme.muted).lineLimit(1) }
                }
                .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(book.title), \(book.author), \(book.countText)")
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button("Buch bearbeiten …") { app.editor = BookEditorTarget(book: book) }
        }
    }
}

struct BookEditor: View {
    let book: Book?
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var author = ""
    @State private var cover: Data?
    @State private var isTargeted = false
    @State private var isDeleting = false

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            Button { if let data = AppModel.chooseImage() { cover = data } } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(isTargeted ? Theme.selected : Theme.desk)
                    if let cover, let image = NSImage(data: cover) {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else if let book, book.cover != nil {
                        CoverView(book: book)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "photo").symbolRenderingMode(.monochrome).font(.system(size: 30)).foregroundStyle(Theme.accent)
                            Text("Cover hochladen").font(Theme.body(15, 600))
                            Text("Bild hierher ziehen oder klicken").font(Theme.body(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        }
                        .padding(20)
                    }
                }
                .frame(width: 220, height: 330)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    if cover == nil, book?.cover == nil {
                        RoundedRectangle(cornerRadius: 8).stroke(Theme.dash, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cover hochladen")
            .coverDrop(isTargeted: $isTargeted) { cover = $0 }

            VStack(alignment: .leading, spacing: 0) {
                Text(book == nil ? "Buch eintragen" : "Buch bearbeiten").font(Theme.display(30)).padding(.bottom, 20)
                Text("Titel").font(Theme.body(15, 600)).padding(.bottom, 6)
                InputField(placeholder: "Titel", text: $title, height: 46, radius: 12).padding(.bottom, 16)
                Text("Autor").font(Theme.body(15, 600)).padding(.bottom, 6)
                InputField(placeholder: "Autor", text: $author, height: 46, radius: 12)
                Spacer()
                HStack(spacing: 10) {
                    if book != nil { Button("Löschen") { isDeleting = true }.buttonStyle(TextButton(height: 46)) }
                    Spacer()
                    Button("Abbrechen") { dismiss() }.buttonStyle(TextButton(height: 46)).keyboardShortcut(.cancelAction)
                    Button(book == nil ? "Buch eintragen" : "Speichern") { save() }
                        .buttonStyle(FilledButton(height: 46))
                        .keyboardShortcut(.defaultAction)
                        .disabled(trimmedTitle.isEmpty)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(height: 330)
        .padding(EdgeInsets(top: 36, leading: 40, bottom: 36, trailing: 40))
        .frame(width: 740)
        .background(Theme.card)
        .font(Theme.body())
        .foregroundStyle(Theme.ink)
        .onAppear {
            title = book?.title ?? ""
            author = book?.author ?? ""
        }
        .confirmationDialog("„\(book?.title ?? "")“ mit allen Notizen löschen?", isPresented: $isDeleting) {
            Button("Löschen", role: .destructive) {
                if let book {
                    app.openBook = nil
                    store.deleteBook(book.id)
                }
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("Die Datei landet im Papierkorb.")
        }
    }

    private func save() {
        guard !trimmedTitle.isEmpty else { return }
        let name = author.trimmingCharacters(in: .whitespacesAndNewlines)
        let id: UUID
        if let book {
            id = book.id
            store.editBook(id) {
                $0.title = trimmedTitle
                $0.author = name
            }
        } else {
            let new = Book(title: trimmedTitle, author: name)
            id = new.id
            store.put(new)
            app.query = ""
            app.section = .books
            app.openBook = id
        }
        if let cover { store.setCover(cover, for: id) }
        dismiss()
    }
}

extension View {
    func coverDrop(isTargeted: Binding<Bool> = .constant(false), action: @escaping @MainActor (Data) -> Void) -> some View {
        onDrop(of: [.fileURL, .image], isTargeted: isTargeted) { providers in
            guard let provider = providers.first else { return false }
            if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.isFileURL, let data = try? Data(contentsOf: url) else { return }
                    Task { @MainActor in action(data) }
                }
            } else {
                provider.loadDataRepresentation(forTypeIdentifier: "public.image") { data, _ in
                    guard let data else { return }
                    Task { @MainActor in action(data) }
                }
            }
            return true
        }
    }
}
