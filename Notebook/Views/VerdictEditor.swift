import SwiftUI

struct Stars: View {
    let rating: Int
    var size: CGFloat = 17

    var body: some View {
        HStack(spacing: size * 0.2) {
            ForEach(1...5, id: \.self) { value in
                Image(systemName: value <= rating ? "star.fill" : "star")
                    .font(.system(size: size, weight: .medium))
                    .foregroundStyle(value <= rating ? Theme.band : Theme.field)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rating) von 5 Sternen")
    }
}

struct VerdictEditor: View {
    let book: Book
    @Environment(NotebookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var rating = 0
    @State private var focus = 0
    @State private var key = UUID()

    var body: some View {
        HStack(alignment: .top, spacing: 36) {
            CoverView(book: book).frame(width: 190)
            VStack(alignment: .leading, spacing: 0) {
                Text("Was bleibt hängen?").font(Theme.display(30))
                Text("Drei Sätze reichen. Du findest sie später ganz oben im Buch.")
                    .font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.top, 6)
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { value in
                        Button { rating = rating == value ? 0 : value } label: {
                            Image(systemName: value <= rating ? "star.fill" : "star")
                                .font(.system(size: 24, weight: .medium))
                                .foregroundStyle(value <= rating ? Theme.band : Theme.field)
                                .frame(width: 36, height: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(value == 1 ? "1 Stern" : "\(value) Sterne")
                        .accessibilityAddTraits(value == rating ? .isSelected : [])
                    }
                }
                .padding(.leading, -5)
                .padding(.vertical, 12)
                ScrollView {
                    PageText(text: $text, isEditable: true, placeholder: "Dein Fazit", focus: focus)
                        .padding(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
                }
                .frame(height: 150)
                .contentShape(Rectangle())
                .onTapGesture { focus += 1 }
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.field))
                HStack {
                    Dictated(key: key, hint: book.hint()) { spoken in
                        text = Dictation.join(text, spoken)
                        save()
                    } content: {}
                    Spacer(minLength: 8)
                    Button("Fertig") { dismiss() }
                        .buttonStyle(FilledButton(height: 46))
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("⌘ Enter")
                }
                .padding(.top, 16)
            }
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 30, trailing: 38))
        .frame(width: 780)
        .background(Theme.card)
        .font(Theme.body())
        .foregroundStyle(Theme.ink)
        .onExitCommand { dismiss() }
        .onAppear {
            text = book.verdict
            rating = book.rating
            focus += 1
        }
        .onChange(of: text) { save() }
        .onChange(of: rating) { save() }
    }

    private func save() {
        store.editBook(book.id) {
            $0.verdict = text.trimmingCharacters(in: .whitespacesAndNewlines)
            $0.rating = rating
        }
    }
}
