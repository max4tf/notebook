import SwiftUI

struct LibraryPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @FocusState private var isSearching: Bool

    private var shown: [Book] { store.books.filter { $0.matches(app.query) } }
    private var todos: [Todo] { app.query.isEmpty ? [] : store.todos.filter { $0.text.localizedStandardContains(app.query) } }
    private var days: [DayPad] { app.query.isEmpty ? [] : store.pads.filter { $0.matches(app.query) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !store.unreadable.isEmpty {
                Text("Diese Dateien konnten nicht gelesen werden: \(store.unreadable.joined(separator: ", "))").padding(.top, 14)
            }
            if app.query.isEmpty { room } else { results }
        }
        .padding(EdgeInsets(top: 30, leading: 40, bottom: 0, trailing: 40))
        .background(Theme.desk)
        .environment(\.colorScheme, .dark)
        .onAppear { if app.wantsSearch { focusSearch() } }
        .onChange(of: app.wantsSearch) { if app.wantsSearch { focusSearch() } }
    }

    private var header: some View {
        @Bindable var app = app
        return HStack(spacing: 12) {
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
    }

    private var room: some View {
        GeometryReader { geometry in
            let sorted = store.books.filter(\.isReading) + store.books.filter { !$0.isReading }
            let lit = store.book(app.litBook) ?? sorted.first
            let stageWidth = min(400, geometry.size.width * 0.36)
            HStack(alignment: .top, spacing: 40) {
                Group {
                    if let lit { Stage(book: lit, height: geometry.size.height) } else { empty(geometry.size.height) }
                }
                .frame(width: stageWidth)
                shelves(sorted, lit: lit?.id, size: CGSize(width: geometry.size.width - stageWidth - 40, height: geometry.size.height - 34))
            }
        }
        .padding(.top, 10)
    }

    private func shelves(_ books: [Book], lit: UUID?, size: CGSize) -> some View {
        let fitting = max(2, Int(size.height / 232))
        let tallest = min(200, size.height / CGFloat(fitting) - 56)
        let filled = books.count == 1 ? [] : Shelving.rows(books, width: size.width, tallest: tallest)
        let count = max(2, filled.count)
        let height = size.height / CGFloat(min(count, fitting))
        return ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { index in
                    let row = index < filled.count ? filled[index] : []
                    Shelf(
                        books: row, height: height, tallest: tallest, taken: lit,
                        ornament: index == 0 ? .globe : index == 1 ? .plant : .none,
                        hint: index == 0 && books.count == 1 ? "Hier stehen bald deine gelesenen Bücher." : ""
                    ) { book in
                        withAnimation(.easeInOut(duration: 0.25)) { app.litBook = book.id }
                    }
                }
            }
            .padding(.bottom, 34)
        }
        .scrollIndicators(count > fitting ? .automatic : .never)
        .scrollBounceBehavior(.basedOnSize)
    }

    private var results: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !shown.isEmpty {
                        ForEach(Array(Shelving.rows(shown, width: geometry.size.width, tallest: 180).enumerated()), id: \.offset) { _, row in
                            Shelf(books: row, height: 240, tallest: 180) { app.openBook = $0.id }
                        }
                        Color.clear.frame(height: 38)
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
                    if shown.isEmpty, days.isEmpty, todos.isEmpty {
                        Text("Nichts gefunden.").font(Theme.body(17))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 24)
            }
        }
        .padding(.top, 24)
    }

    private func focusSearch() {
        app.wantsSearch = false
        isSearching = true
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(Theme.display(20, 600)).padding(.bottom, 14).accessibilityAddTraits(.isHeader)
    }

    private func empty(_ height: CGFloat) -> some View {
        let cover = Stage.coverHeight(height)
        return VStack(spacing: 0) {
            Button { app.editor = BookEditorTarget() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: cover * 2 / 3, height: cover)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.dash, style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Buch eintragen")
            .padding(.top, 60)
            Board().frame(width: cover * 2 / 3 + 90)
            Text("Welches Buch liest du gerade?").font(Theme.display(25)).padding(.top, 26)
            Text("Trag es mit Cover ein und sammle hier deine Notizen dazu.")
                .font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.top, 8).padding(.bottom, 18)
            Button("Buch eintragen") { app.editor = BookEditorTarget() }.buttonStyle(FilledButton(height: 46)).fixedSize()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { Glow(strength: 0.38).frame(height: cover + 260).padding(.horizontal, -40).offset(y: -20) }
        .overlay(alignment: .top) { Lamp() }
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

private struct Stage: View {
    let book: Book
    let height: CGFloat
    @Environment(AppModel.self) private var app

    static func coverHeight(_ height: CGFloat) -> CGFloat { min(370, max(210, height - 340)) }

    var body: some View {
        let cover = Self.coverHeight(height)
        VStack(spacing: 0) {
            CoverView(book: book, titleSize: cover / 13)
                .frame(width: cover * 2 / 3, height: cover)
                .id(book.id)
                .transition(.opacity)
                .padding(.top, 60)
            Board().frame(width: cover * 2 / 3 + 90)
            Text(book.title)
                .font(Theme.display(25)).lineSpacing(-3).lineLimit(3).minimumScaleFactor(0.7)
                .padding(.top, 26)
            Text(book.author.isEmpty ? status : "\(book.author), \(status)")
                .font(Theme.body(15)).foregroundStyle(Theme.muted).lineLimit(1).padding(.top, 6)
            if book.rating > 0 { Stars(rating: book.rating, size: 15).padding(.top, 10) }
            Text(words ?? "Noch keine Notiz.")
                .font(Theme.body(16)).lineSpacing(3).lineLimit(3)
                .foregroundStyle(words == nil ? Theme.muted : Theme.ink)
                .frame(maxWidth: 340)
                .padding(.top, 12)
            HStack(spacing: 10) {
                Button("Notiz schreiben") {
                    app.wantsWriting = true
                    app.openBook = book.id
                }
                .buttonStyle(FilledButton(height: 46))
                if !book.notes.isEmpty { Button(book.countText) { app.openBook = book.id }.buttonStyle(SoftButton(height: 46)) }
            }
            .fixedSize()
            .padding(.top, 18)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { Glow(strength: 0.38).frame(height: cover + 260).padding(.horizontal, -40).offset(y: -20) }
        .overlay(alignment: .top) { Lamp() }
        .contentShape(Rectangle())
        .onTapGesture { app.openBook = book.id }
        .accessibilityAction(named: "Öffnen") { app.openBook = book.id }
        .contextMenu {
            Button("Öffnen") { app.openBook = book.id }
            Button("Buch bearbeiten …") { app.editor = BookEditorTarget(book: book) }
        }
    }

    private var words: String? { !book.isReading && !book.verdict.isEmpty ? book.verdict : book.notes.last?.text }
    private var status: String { book.isReading ? "lese ich gerade" : "gelesen" }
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
