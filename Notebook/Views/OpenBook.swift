import SwiftUI

struct OpenBook<Left: View, Right: View>: View {
    @ViewBuilder let left: Left
    @ViewBuilder let right: Right

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                left
                    .frame(width: max(300, min(400, geometry.size.width * 0.38)))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(Theme.paper)
                    .overlay(alignment: .trailing) { shade(.trailing) }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8))
                right
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(Theme.paper)
                    .overlay(alignment: .leading) { shade(.leading) }
                    .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 8, topTrailingRadius: 8))
            }
        }
        .background { RoundedRectangle(cornerRadius: 8).fill(Theme.paperEdge).padding(.horizontal, -3) }
        .background { RoundedRectangle(cornerRadius: 9).fill(Theme.paperEdgeDeep).padding(.horizontal, -6) }
        .padding(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16))
        .background(Theme.board, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.22), radius: 18, y: 12)
    }

    private func shade(_ side: UnitPoint) -> some View {
        LinearGradient(
            stops: [.init(color: .black.opacity(0.16), location: 0), .init(color: .black.opacity(0.05), location: 0.3), .init(color: .clear, location: 1)],
            startPoint: side, endPoint: side == .leading ? .trailing : .leading
        )
        .frame(width: 46)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct RuledLines: Shape {
    let start: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            for y in stride(from: start, through: rect.height, by: PageText.line) {
                path.addRect(CGRect(x: 0, y: y - 1, width: rect.width, height: 1))
            }
        }
    }
}

struct RuledPage<Content: View>: View {
    static var margin: CGFloat { 78 }
    let onTapEmpty: () -> Void
    @ViewBuilder let content: Content
    @Environment(AppModel.self) private var app

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content
                        Color.clear
                            .frame(minHeight: PageText.line * 2, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onTapEmpty)
                            .accessibilityHidden(true)
                    }
                    .padding(.top, PageText.line * 1.5)
                    .padding(.trailing, 28)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
                    .background(alignment: .topLeading) {
                        ZStack(alignment: .topLeading) {
                            RuledLines(start: PageText.line * 2.5).fill(Theme.rule)
                            Rectangle().fill(Theme.marginRule).frame(width: 1.5).padding(.leading, Self.margin - 11)
                        }
                    }
                }
                .scrollIndicators(.never)
                .onChange(of: app.reader.current) {
                    if let id = app.reader.current { withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(id, anchor: .center) } }
                }
            }
        }
    }
}

struct PageEntry: View {
    let id: UUID
    let label: String
    let text: String
    var detail: String?
    var isQuote = false
    var onQuote: (() -> Void)?
    var chapters: [String] = []
    var chapter = ""
    var onChapter: (String) -> Void = { _ in }
    var onRead: (() -> Void)?
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(AppModel.self) private var app
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            MarginLabel(text: label)
            VStack(alignment: .leading, spacing: 0) {
                PageText(text: .constant(text), isQuote: isQuote).quoteBar(isQuote)
                    .background {
                        if app.reader.current == id {
                            RoundedRectangle(cornerRadius: 8).fill(Theme.band.opacity(0.22)).padding(.horizontal, -8).padding(.vertical, -1).accessibilityHidden(true)
                        }
                    }
                HStack(spacing: 8) {
                    if let detail { Text(detail).font(Theme.body(14)).foregroundStyle(Theme.muted).frame(maxHeight: .infinity, alignment: .bottom) }
                    Spacer(minLength: 0)
                    MoreMenu { actions }.opacity(isHovered ? 1 : 0)
                }
                .frame(height: PageText.line)
            }
        }
        .id(id)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        if let onRead { Button("Ab hier vorlesen", action: onRead) }
        Button("Bearbeiten", action: onEdit)
        if let onQuote { Button(isQuote ? "Kein Zitat mehr" : "Als Zitat markieren", action: onQuote) }
        if !chapters.isEmpty {
            Menu("Kapitel") {
                ForEach(chapters, id: \.self) { name in
                    Toggle(name, isOn: Binding(get: { name == chapter }, set: { _ in onChapter(name) }))
                }
                Divider()
                Toggle("Ohne Kapitel", isOn: Binding(get: { chapter.isEmpty }, set: { _ in onChapter("") }))
            }
        }
        Button("Kopieren") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        Divider()
        Button("Löschen …", role: .destructive, action: onDelete)
    }
}

struct MarginLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.body(15, 600))
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.trailing, 20)
            .frame(width: RuledPage<EmptyView>.margin, height: PageText.line, alignment: .bottomTrailing)
            .offset(y: 1)
    }
}

struct PageWriter<Margin: View>: View {
    let key: UUID
    @Binding var text: String
    var placeholder = ""
    var saveTitle = "Speichern"
    var isQuote: Binding<Bool>?
    var hint = ""
    let focus: Int
    var onCancel: (() -> Void)?
    let onSave: () -> Void
    @ViewBuilder let margin: Margin

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            margin.frame(width: RuledPage<EmptyView>.margin, height: PageText.line, alignment: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                DictationText(key: key, text: $text, placeholder: placeholder, focus: focus, isQuote: isQuote?.wrappedValue ?? false)
                    .quoteBar(isQuote?.wrappedValue ?? false)
                Dictated(key: key, hint: hint) { text = Dictation.join(text, $0) } content: {
                    if !isEmpty || onCancel != nil {
                        Button(saveTitle, action: onSave)
                            .buttonStyle(FilledButton(height: 38))
                            .keyboardShortcut(.return, modifiers: .command)
                            .help("⌘ Enter")
                            .disabled(isEmpty)
                        if let onCancel { Button("Abbrechen", action: onCancel).buttonStyle(TextButton(height: 38)) }
                    }
                    if let isQuote {
                        Button { isQuote.wrappedValue.toggle() } label: {
                            Label("Zitat", systemImage: isQuote.wrappedValue ? "checkmark" : "quote.opening")
                        }
                        .buttonStyle(SoftButton(height: 38))
                        .accessibilityAddTraits(isQuote.wrappedValue ? .isSelected : [])
                    }
                }
                .frame(height: PageText.line * 2)
            }
        }
    }
}

extension View {
    func quoteBar(_ isShown: Bool) -> some View {
        padding(.leading, isShown ? 18 : 0)
            .overlay(alignment: .leading) {
                if isShown { Capsule().fill(Theme.band).frame(width: 4).padding(.vertical, 5).accessibilityHidden(true) }
            }
    }
}

struct ReadButton: View {
    let items: [ReadItem]
    let title: String
    @Environment(AppModel.self) private var app

    var body: some View {
        RoundButton(symbol: "speaker.wave.2.fill", label: "Vorlesen (⌘ R)", isEnabled: !items.isEmpty && !app.dictation.isBusy) {
            app.reader.play(items, title: title)
        }
        .keyboardShortcut("r")
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
                .opacity(isEnabled ? 1 : 0.3)
                .frame(width: 40, height: 40)
                .background(Theme.card, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(label)
        .accessibilityLabel(label)
    }
}
