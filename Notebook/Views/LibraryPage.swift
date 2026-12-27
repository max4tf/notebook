import SwiftUI

struct LibraryPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store

    private var heading: String {
        switch app.section {
        case .reading: "Lese ich gerade"
        case .done: "Gelesen"
        default: "Alle Bücher"
        }
    }

    private var shown: [Book] {
        store.books.filter {
            switch app.section {
            case .reading: $0.isReading
            case .done: !$0.isReading
            default: true
            }
        }.filter { $0.matches(app.query) }
    }

    var body: some View {
        @Bindable var app = app
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text(heading).font(Theme.display(40)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 20)
                    InputField(placeholder: "Bücher und Notizen durchsuchen", text: $app.query).frame(width: 262)
                    Button("Buch eintragen") { app.editor = BookEditorTarget() }.buttonStyle(FilledButton()).fixedSize()
                }
                .padding(.bottom, 40)

                if !store.unreadable.isEmpty {
                    Text("Diese Dateien konnten nicht gelesen werden: \(store.unreadable.joined(separator: ", "))")
                        .padding(.bottom, 24)
                }

                if shown.isEmpty, !app.query.isEmpty {
                    Text("Kein Buch passt zu deiner Suche.").font(Theme.body(17))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 30, alignment: .top)], alignment: .leading, spacing: 40) {
                        ForEach(shown) { BookTile(book: $0) }
                        if app.query.isEmpty, app.section != .done { AddTile() }
                    }
                    if shown.isEmpty, app.section == .done {
                        Text("Markiere ein Buch als gelesen, dann steht es hier.").font(Theme.body(17))
                    }
                }
            }
            .padding(EdgeInsets(top: 40, leading: 48, bottom: 40, trailing: 48))
        }
    }
}

private struct BookTile: View {
    let book: Book
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.openBook = book.id } label: {
            VStack(alignment: .leading, spacing: 14) {
                CoverView(book: book)
                    .overlay(alignment: .bottomTrailing) {
                        if book.isReading {
                            Ribbon().fill(Theme.band).frame(width: 18, height: 58).offset(x: -16, y: 20)
                        }
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(book.title).font(Theme.body(15, 600)).lineLimit(3)
                    if !book.author.isEmpty { Text(book.author).font(Theme.body(14)).foregroundStyle(Theme.muted).lineLimit(2) }
                    Text(book.countText).font(Theme.body(14)).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .padding(.trailing, book.isReading ? 34 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(book.title), \(book.author), \(book.countText)\(book.isReading ? ", lese ich gerade" : "")")
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button("Buch bearbeiten …") { app.editor = BookEditorTarget(book: book) }
        }
    }
}

private struct AddTile: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.editor = BookEditorTarget() } label: {
            Color.clear
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay {
                    VStack(spacing: 10) {
                        Image(systemName: "plus").font(.system(size: 22, weight: .medium))
                        Text("Buch eintragen").font(Theme.body(15, 600))
                    }
                    .foregroundStyle(Theme.muted)
                }
                .overlay(BookSpineShape().stroke(Theme.dash, style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                    BookSpineShape().fill(isTargeted ? Theme.selected : Theme.desk)
                    if let cover, let image = NSImage(data: cover) {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else if let book, book.cover != nil {
                        CoverView(book: book)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "photo").symbolRenderingMode(.monochrome).font(.system(size: 30)).foregroundStyle(Theme.cover)
                            Text("Cover hochladen").font(Theme.body(15, 600))
                            Text("Bild hierher ziehen oder klicken").font(Theme.body(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        }
                        .padding(20)
                    }
                }
                .frame(width: 220, height: 330)
                .clipShape(BookSpineShape())
                .overlay {
                    if cover == nil, book?.cover == nil {
                        BookSpineShape().stroke(Theme.dash, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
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
                InputField(placeholder: "Titel", text: $title, height: 46).padding(.bottom, 16)
                Text("Autor").font(Theme.body(15, 600)).padding(.bottom, 6)
                InputField(placeholder: "Autor", text: $author, height: 46)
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
        .background(.white)
        .font(Theme.body())
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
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
            app.section = .all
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
