import SwiftUI

struct GrowingEditor: View {
    let placeholder: String
    @Binding var text: String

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
                        .foregroundStyle(Theme.muted)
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
                    .foregroundStyle(Theme.ink)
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
    var focus: FocusState<Bool>.Binding
    let onSave: () -> Void
    let onCancel: () -> Void
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            GrowingEditor(placeholder: placeholder, text: $text)
                .focused(focus)
                .padding(.vertical, 9)
            accessory
            if isEditing { Button("Abbrechen", action: onCancel).buttonStyle(TextButton(height: 42)) }
            Button("Speichern", action: onSave)
                .buttonStyle(FilledButton(height: 42))
                .fixedSize()
                .keyboardShortcut(.return, modifiers: .command)
                .help("⌘ Enter")
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(EdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 8))
        .card(radius: 29)
        .layoutPriority(1)
    }
}

struct EntryRow: View {
    let label: String
    let text: String
    var detail: String?
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if !label.isEmpty { Text(label).font(Theme.body(14, 600)).foregroundStyle(Theme.accent) }
                if let detail { Text(detail).font(Theme.body(14)).foregroundStyle(Theme.muted) }
                Spacer(minLength: 0)
                MoreMenu { actions }.opacity(isHovered ? 1 : 0)
            }
            .frame(height: 24)
            Text(text)
                .font(Theme.body(18))
                .lineSpacing(5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 640, alignment: .leading)
        }
        .padding(EdgeInsets(top: 10, leading: 18, bottom: 14, trailing: 10))
        .background(isHovered ? Theme.card : .clear, in: RoundedRectangle(cornerRadius: 16))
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
