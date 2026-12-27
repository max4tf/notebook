import SwiftUI

struct Composer<Accessory: View>: View {
    let placeholder: String
    @Binding var text: String
    let isEditing: Bool
    var focus: FocusState<Bool>.Binding
    let onSave: () -> Void
    let onCancel: () -> Void
    @ViewBuilder let accessory: Accessory

    var body: some View {
        VStack(spacing: 8) {
            PaperEditor(placeholder: placeholder, text: $text)
                .focused(focus)
                .frame(height: 78)
            HStack(spacing: 10) {
                accessory
                Spacer()
                if isEditing { Button("Abbrechen", action: onCancel).buttonStyle(TextButton(height: 44)) }
                Button(isEditing ? "Änderung speichern" : "Notiz speichern", action: onSave)
                    .buttonStyle(FilledButton())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.cover, lineWidth: 1.5))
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
        HStack(alignment: .top, spacing: 14) {
            Text(label)
                .font(Theme.display(17, 600))
                .foregroundStyle(Theme.cover)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 56, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(text)
                    .font(Theme.body(17))
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 580, alignment: .leading)
                if let detail { Text(detail).font(Theme.body(14)).foregroundStyle(Theme.muted) }
            }
            Spacer(minLength: 0)
            MoreMenu { actions }.opacity(isHovered ? 1 : 0)
        }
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
