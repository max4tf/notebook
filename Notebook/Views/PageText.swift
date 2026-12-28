import AppKit
import SwiftUI

final class PageTextView: NSTextView {
    var placeholder = ""

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        var attributes = PageText.attributes
        attributes[.foregroundColor] = Theme.mutedColor
        (placeholder as NSString).draw(in: bounds.insetBy(dx: 2, dy: 0), withAttributes: attributes)
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }
}

struct PageText: NSViewRepresentable {
    static let line: CGFloat = 32
    static let font = NSFont(name: "HankenGrotesk-NB400", size: 18) ?? .systemFont(ofSize: 18)

    static var attributes: [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = line
        style.maximumLineHeight = line
        return [.font: font, .foregroundColor: Theme.inkColor, .paragraphStyle: style, .baselineOffset: -2]
    }

    @Binding var text: String
    var isEditable = false
    var placeholder = ""
    var focus = 0

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PageText
        let storage = NSTextStorage()
        var focus = 0

        init(_ parent: PageText) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> PageTextView {
        let manager = NSLayoutManager()
        context.coordinator.storage.addLayoutManager(manager)
        let container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        let view = PageTextView(frame: .zero, textContainer: container)
        view.delegate = context.coordinator
        view.isRichText = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = true
        view.isContinuousSpellCheckingEnabled = false
        view.focusRingType = .none
        return view
    }

    func updateNSView(_ view: PageTextView, context: Context) {
        context.coordinator.parent = self
        view.isEditable = isEditable
        view.isSelectable = true
        view.placeholder = placeholder
        view.setAccessibilityLabel(placeholder.isEmpty ? "Notiz" : placeholder)
        view.insertionPointColor = Theme.accentColor
        if view.string != text || view.typingAttributes[.paragraphStyle] == nil {
            view.string = text
            view.textStorage?.setAttributes(Self.attributes, range: NSRange(location: 0, length: (text as NSString).length))
            view.needsDisplay = true
        }
        view.typingAttributes = Self.attributes
        if focus != context.coordinator.focus {
            context.coordinator.focus = focus
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
                view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PageTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return CGSize(width: 300, height: Self.line) }
        return CGSize(width: width, height: Self.height(text, width: width))
    }

    static func height(_ text: String, width: CGFloat) -> CGFloat {
        let storage = NSTextStorage(string: text, attributes: attributes)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        var lines = text.isEmpty || text.hasSuffix("\n") ? 1 : 0
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, _, _, _, _ in lines += 1 }
        return CGFloat(max(lines, 1)) * line
    }
}
