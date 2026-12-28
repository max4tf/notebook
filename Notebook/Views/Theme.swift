import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

enum Theme {
    static let cover = Color(hex: 0x1F2A5C)
    static let coverText = Color(hex: 0xC3CBEE)
    static let band = Color(hex: 0xF5B82E)
    static let rail = dynamic(0x1F2A5C, 0x0B1130)
    static let desk = dynamic(0xF3F4F7, 0x10173A)
    static let card = dynamic(0xFFFFFF, 0x1C2656)
    static let ink = dynamic(0x14172A, 0xF1F3FF)
    static let muted = dynamic(0x5A6070, 0xB4BDE6)
    static let accent = dynamic(0x1F2A5C, 0xF5B82E)
    static let onAccent = dynamic(0xFFFFFF, 0x10173A)
    static let field = dynamic(0xB4BCCD, 0x55629E)
    static let hairline = dynamic(0xE3E6ED, 0x2A3570)
    static let dash = dynamic(0x8D97AF, 0x7480BD)
    static let segment = dynamic(0xDADEEE, 0x35417F)
    static let selected = dynamic(0xE9EBF6, 0x2A3570)

    static let column = dynamic(0xE8EAF1, 0x182050)
    static let paper = dynamic(0xFEFEFC, 0x1C2656)
    static let paperEdge = dynamic(0xE3E5EA, 0x2C3872)
    static let paperEdgeDeep = dynamic(0xC9CDD6, 0x222D62)
    static let board = dynamic(0x1F2A5C, 0x0B1130)
    static let rule = dynamic(0xD8DFEC, 0x313E7C)
    static let marginRule = dynamic(0xEBB4B4, 0x8A6A3A)
    static let inkColor = nsColor(0x14172A, 0xF1F3FF)
    static let mutedColor = nsColor(0x5A6070, 0xB4BDE6)
    static let accentColor = nsColor(0x1F2A5C, 0xF5B82E)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color { Color(nsColor: nsColor(light, dark)) }

    private static func nsColor(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(Color(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light))
        }
    }

    static func display(_ size: CGFloat, _ weight: Int = 700) -> Font { .custom("BricolageGrotesque-NB\(weight)", size: size) }
    static func body(_ size: CGFloat = 15, _ weight: Int = 400) -> Font { .custom("HankenGrotesk-NB\(weight)", size: size) }

    static func registerFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }
}

extension View {
    func card(radius: CGFloat) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius - 0.5).strokeBorder(Theme.hairline))
    }

    func placeholder(_ text: String, isShown: Bool, color: Color) -> some View {
        overlay(alignment: .leading) {
            if isShown {
                Text(text).foregroundStyle(color).lineLimit(1).padding(.leading, 3).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

struct FilledButton: ButtonStyle {
    var height: CGFloat = 44
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .font(Theme.body(15, 600))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.85 : 1), in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

struct OutlineButton: ButtonStyle {
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .font(Theme.body(15, 600))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.1 : 0), in: Capsule())
            .overlay(RoundedRectangle(cornerRadius: height / 2 - 1, style: .circular).strokeBorder(Theme.accent, lineWidth: 1.5))
            .contentShape(Rectangle())
    }
}

struct SoftButton: ButtonStyle {
    var height: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .font(Theme.body(15, 600))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 16)
            .frame(minHeight: height)
            .background(configuration.isPressed ? Theme.segment : Theme.selected, in: Capsule())
            .contentShape(Capsule())
    }
}

struct TextButton: ButtonStyle {
    var size: CGFloat = 15
    var height: CGFloat = 36
    var color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .font(Theme.body(size, 600))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .frame(minHeight: height)
            .background(color.opacity(configuration.isPressed ? 0.1 : 0), in: Capsule())
            .contentShape(Rectangle())
    }
}

struct MoreMenu<Content: View>: View {
    var color = Theme.accent
    @ViewBuilder let content: Content

    var body: some View {
        Menu { content } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .focusable(false)
        .accessibilityLabel("Mehr")
    }
}

struct InputField: View {
    let placeholder: String
    @Binding var text: String
    var height: CGFloat = 44
    var radius: CGFloat = 22
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.plain)
            .placeholder(placeholder, isShown: text.isEmpty, color: Theme.muted)
            .font(Theme.body(15))
            .foregroundStyle(Theme.ink)
            .focused($focused)
            .padding(.horizontal, 16)
            .frame(height: height)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: min(radius, height / 2 - 1), style: .circular))
            .overlay(RoundedRectangle(cornerRadius: min(radius, height / 2 - 1), style: .circular).strokeBorder(focused ? Theme.accent : Theme.field, lineWidth: focused ? 1.5 : 1))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .accessibilityLabel(placeholder)
    }
}
