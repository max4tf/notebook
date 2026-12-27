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
    static let desk = Color(hex: 0xF3F4F7)
    static let ink = Color(hex: 0x1B2138)
    static let muted = Color(hex: 0x525B72)
    static let field = Color(hex: 0xB4BCCD)
    static let dash = Color(hex: 0x8D97AF)
    static let segment = Color(hex: 0xE4E8F0)
    static let selected = Color(hex: 0xE9EBF6)

    static func display(_ size: CGFloat, _ weight: Int = 700) -> Font { .custom("BricolageGrotesque-NB\(weight)", size: size) }
    static func body(_ size: CGFloat = 15, _ weight: Int = 400) -> Font { .custom("HankenGrotesk-NB\(weight)", size: size) }

    static func registerFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }
}

extension View {
    func placeholder(_ text: String, isShown: Bool, color: Color) -> some View {
        overlay(alignment: .leading) {
            if isShown {
                Text(text).foregroundStyle(color).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true)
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
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .background(Theme.cover.opacity(configuration.isPressed ? 0.85 : 1), in: Capsule())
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
            .foregroundStyle(Theme.cover)
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .background(Theme.cover.opacity(configuration.isPressed ? 0.1 : 0), in: Capsule())
            .overlay(RoundedRectangle(cornerRadius: height / 2 - 1, style: .circular).strokeBorder(Theme.cover, lineWidth: 1.5))
            .contentShape(Rectangle())
    }
}

struct SoftButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .font(Theme.body(15, 600))
            .foregroundStyle(Theme.cover)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background(configuration.isPressed ? Theme.segment : Theme.selected, in: Capsule())
            .contentShape(Capsule())
    }
}

struct TextButton: ButtonStyle {
    var size: CGFloat = 15
    var height: CGFloat = 36
    var color = Theme.cover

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
    var color = Theme.cover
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
            .background(.white, in: RoundedRectangle(cornerRadius: min(radius, height / 2 - 1), style: .circular))
            .overlay(RoundedRectangle(cornerRadius: min(radius, height / 2 - 1), style: .circular).strokeBorder(focused ? Theme.cover : Theme.field, lineWidth: focused ? 1.5 : 1))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .accessibilityLabel(placeholder)
    }
}
