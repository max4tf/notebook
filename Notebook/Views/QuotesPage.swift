import AppKit
import SwiftUI

struct QuotesPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store

    var body: some View {
        let books = store.books.filter { $0.notes.contains(where: \.isQuote) }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Zitate").font(Theme.display(32))
                Spacer()
                if !books.isEmpty { ReadButton(items: reading(books), title: "Zitate") }
            }
            .padding(EdgeInsets(top: 0, leading: 40, bottom: 14, trailing: 40))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if books.isEmpty { empty.padding(.top, 16) }
                    ForEach(books) { book in
                        HStack(alignment: .top, spacing: 36) {
                            source(book)
                            VStack(alignment: .leading, spacing: 26) {
                                ForEach(book.sortedNotes.filter(\.isQuote)) { quote($0, in: book) }
                            }
                            .frame(maxWidth: 680, alignment: .leading)
                        }
                        .padding(.vertical, 30)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { if book.id != books.first?.id { Theme.hairline.frame(height: 1) } }
                    }
                }
                .padding(EdgeInsets(top: 0, leading: 40, bottom: 30, trailing: 40))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, 30)
    }

    private func reading(_ books: [Book]) -> [ReadItem] {
        books.flatMap { book in book.sortedNotes.filter(\.isQuote).map { ReadItem(id: $0.id, text: $0.text) } }
    }

    private func source(_ book: Book) -> some View {
        Button { open(book) } label: {
            VStack(alignment: .leading, spacing: 0) {
                CoverView(book: book, titleSize: 13).frame(width: 96)
                Text(book.title).font(Theme.body(15, 600)).lineLimit(3).padding(.top, 14)
                if !book.author.isEmpty { Text(book.author).font(Theme.body(14)).foregroundStyle(Theme.muted).lineLimit(2).padding(.top, 2) }
            }
            .multilineTextAlignment(.leading)
            .frame(width: 180, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Buch öffnen")
    }

    private func quote(_ note: BookNote, in book: Book) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(note.text).font(Theme.display(22, 400)).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if !note.placeLabel.isEmpty { Text(note.placeLabel).font(Theme.body(14, 600)).foregroundStyle(Theme.muted) }
        }
        .padding(.leading, 20)
        .overlay(alignment: .leading) { Capsule().fill(Theme.band).frame(width: 4).accessibilityHidden(true) }
        .contentShape(Rectangle())
        .contextMenu {
            Button("Vorlesen") { app.reader.play([ReadItem(id: note.id, text: note.text)], title: book.title) }
            Button("Mit Quelle kopieren") {
                let source = [book.author, book.title, note.placeLabel].filter { !$0.isEmpty }.joined(separator: ", ")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("„\(note.text)“ (\(source))", forType: .string)
            }
            Button("Buch öffnen") { open(book) }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hier sammeln sich deine Lieblingssätze.").font(Theme.display(24))
            Text("Öffne ein Buch, schreib einen Satz ab und klick auf „Zitat“.").font(Theme.body(17)).foregroundStyle(Theme.muted)
        }
    }

    private func open(_ book: Book) {
        app.section = .books
        app.openBook = book.id
    }
}
