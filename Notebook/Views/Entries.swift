import SwiftUI

struct PanelColors: Equatable {
    var fill = Color.white
    var ink = Theme.ink
    var label = Theme.cover
    var soft = Theme.desk

    static let today = PanelColors(hex: 0xF5B82E, ink: 0x241900, soft: 0xFFD673)
    static let todos = PanelColors(hex: 0xCFDD5B, ink: 0x1F2B16, soft: 0xE2EC93)
    private static let past = [
        PanelColors(hex: 0x0E4A5A, ink: 0xFFFFFF, soft: 0x1D6072),
        PanelColors(hex: 0xF4B9C6, ink: 0x5A1230, soft: 0xFBD9E1),
        PanelColors(hex: 0xCFDD5B, ink: 0x1F2B16, soft: 0xE2EC93),
        PanelColors(hex: 0x3A2673, ink: 0xF0E6FF, soft: 0x523B94),
        PanelColors(hex: 0xEF8A3C, ink: 0x3A1604, soft: 0xF9B27A),
        PanelColors(hex: 0xB7C3D6, ink: 0x17213A, soft: 0xD5DDE9)
    ]

    init() {}

    private init(hex: UInt32, ink: UInt32, soft: UInt32) {
        fill = Color(hex: hex)
        self.ink = Color(hex: ink)
        label = Color(hex: ink)
        self.soft = Color(hex: soft)
    }

    static func day(_ day: Date) -> PanelColors {
        if Calendar.current.isDateInToday(day) { return today }
        let number = Calendar.current.dateComponents([.day], from: Date(timeIntervalSinceReferenceDate: 0), to: day).day ?? 0
        return past[((number % past.count) + past.count) % past.count]
    }
}

struct GrowingEditor: View {
    let placeholder: String
    @Binding var text: String
    let colors: PanelColors

    var body: some View {
        Text(text.isEmpty ? " " : text + " ")
            .font(Theme.body(17))
            .lineSpacing(5)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(maxHeight: 156)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(Theme.body(17))
                        .foregroundStyle(colors.ink.opacity(0.75))
                        .lineLimit(1)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                TextEditor(text: $text)
                    .font(Theme.body(17))
                    .lineSpacing(5)
                    .foregroundStyle(colors.ink)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.never)
                    .accessibilityLabel(placeholder)
            }
    }
}

struct Composer<Accessory: View>: View {
    let placeholder: String
    @Binding var text: String
    let isEditing: Bool
    var colors = PanelColors()
    var focus: FocusState<Bool>.Binding
    let onSave: () -> Void
    let onCancel: () -> Void
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            GrowingEditor(placeholder: placeholder, text: $text, colors: colors)
                .focused(focus)
                .padding(.vertical, 11)
            accessory
            if isEditing {
                Button("Abbrechen", action: onCancel).buttonStyle(TextButton(height: 46, color: colors.ink))
            }
            Button("Speichern", action: onSave)
                .buttonStyle(FilledButton(height: 46))
                .fixedSize()
                .keyboardShortcut(.return, modifiers: .command)
                .help("⌘ Enter")
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(EdgeInsets(top: 9, leading: 18, bottom: 9, trailing: 9))
        .background(colors.soft, in: RoundedRectangle(cornerRadius: 32))
        .layoutPriority(1)
    }
}

struct EntryRow: View {
    let label: String
    let text: String
    var detail: String?
    var colors = PanelColors()
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(label)
                .font(Theme.display(17))
                .foregroundStyle(colors.label)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 56, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(text)
                    .font(Theme.body(18))
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 600, alignment: .leading)
                if let detail { Text(detail).font(Theme.body(14)).foregroundStyle(Theme.muted) }
            }
            Spacer(minLength: 0)
            MoreMenu(color: colors.ink) { actions }.opacity(isHovered ? 1 : 0)
        }
        .foregroundStyle(colors.ink)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        Button("Bearbeiten", action: onEdit)
        Divider()
        Button("Löschen …", role: .destructive, action: onDelete)
    }
}
