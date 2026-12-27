import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

enum Theme {
    static let cover = Color(hex: 0x1F2A5C)
    static let coverHigh = Color(hex: 0x3A488A)
    static let coverLine = Color(hex: 0x5463A6)
    static let coverText = Color(hex: 0xC3CBEE)
    static let band = Color(hex: 0xF5B82E)
    static let desk = Color(hex: 0xEDF0F5)
    static let ink = Color(hex: 0x1B2138)
    static let muted = Color(hex: 0x525B72)
    static let field = Color(hex: 0xB4BCCD)
    static let dash = Color(hex: 0x8D97AF)
    static let dot = Color(hex: 0xD3D9E4)
    static let segment = Color(hex: 0xE4E8F0)
    static let selected = Color(hex: 0xE4E8F4)

    static func display(_ size: CGFloat, _ weight: Int = 700) -> Font { .custom("BricolageGrotesque-NB\(weight)", size: size) }
    static func body(_ size: CGFloat = 15, _ weight: Int = 400) -> Font { .custom("HankenGrotesk-NB\(weight)", size: size) }

    static func registerFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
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
            .background(Theme.cover.opacity(configuration.isPressed ? 0.85 : 1), in: RoundedRectangle(cornerRadius: 6))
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
            .background(Theme.cover.opacity(configuration.isPressed ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.cover, lineWidth: 1.5))
            .contentShape(Rectangle())
    }
}

struct TextButton: ButtonStyle {
    var size: CGFloat = 15
    var height: CGFloat = 36

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
                        .font(Theme.body(size, 600))
            .foregroundStyle(Theme.cover)
            .padding(.horizontal, 8)
            .frame(minHeight: height)
            .background(Theme.cover.opacity(configuration.isPressed ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
    }
}

struct MoreMenu<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Menu { content } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.cover)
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
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.muted))
            .textFieldStyle(.plain)
            .font(Theme.body(15))
            .foregroundStyle(Theme.ink)
            .focused($focused)
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(.white, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Theme.cover : Theme.field, lineWidth: focused ? 1.5 : 1))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .accessibilityLabel(placeholder)
    }
}

struct DotGrid: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for x in stride(from: CGFloat(44), to: rect.width, by: 22) {
                for y in stride(from: CGFloat(12), to: rect.height, by: 22) {
                    path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                }
            }
        }
    }
}

struct DotPaper: View {
    var body: some View {
        DotGrid().fill(Theme.dot)
        .background(.white)
        .overlay(alignment: .leading) {
            LinearGradient(colors: [Color(hex: 0xDDE2EA), .white.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(width: 34)
        }
        .accessibilityHidden(true)
    }
}

struct Spread<Left: View, Right: View>: View {
    var leftWidth: CGFloat = 330
    @ViewBuilder let left: Left
    @ViewBuilder let right: Right

    var body: some View {
        GeometryReader { geometry in
            pages(width: geometry.size.width < 860 ? 288 : leftWidth)
        }
        .padding(EdgeInsets(top: 28, leading: 24, bottom: 28, trailing: 28))
    }

    private func pages(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            left
                .frame(width: width)
                .frame(maxHeight: .infinity, alignment: .top)
                .background {
                    Color.white.overlay(alignment: .trailing) {
                        LinearGradient(colors: [.white.opacity(0), Color(hex: 0xE3E7EE)], startPoint: .leading, endPoint: .trailing).frame(width: 44)
                    }
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6))
            right
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(DotPaper())
                .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 6, topTrailingRadius: 6))
        }
    }
}

struct PaperEditor: View {
    let placeholder: String
    @Binding var text: String
    var size: CGFloat = 17

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(Theme.body(size))
                    .foregroundStyle(Theme.muted)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            TextEditor(text: $text)
                .font(Theme.body(size))
                .lineSpacing(5)
                .foregroundStyle(Theme.ink)
                .scrollContentBackground(.hidden)
                .accessibilityLabel(placeholder)
        }
    }
}

struct BookSpineShape: Shape {
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: 5, topTrailingRadius: 5).path(in: rect)
    }
}

struct Ribbon: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.width / 2))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
