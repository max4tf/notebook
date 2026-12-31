import SwiftUI

struct ReaderBar: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let reader = app.reader
        if reader.isActive {
            HStack(spacing: 4) {
                if let error = reader.errorText {
                    Text(error).font(Theme.body(15, 500)).padding(.leading, 12)
                } else {
                    button("backward.fill", "Vorige Notiz", isEnabled: reader.position > 0) { reader.skip(-1) }
                    if reader.isPreparing {
                        ProgressView().controlSize(.small).environment(\.colorScheme, .dark).frame(width: 44, height: 44)
                    } else {
                        button(reader.isPaused ? "play.fill" : "pause.fill", reader.isPaused ? "Weiterlesen" : "Pause", size: 20) { reader.togglePause() }
                    }
                    button("forward.fill", "Nächste Notiz", isEnabled: reader.position < reader.items.count - 1) { reader.skip(1) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(reader.title).font(Theme.body(15, 600)).lineLimit(1)
                        Text(detail).font(Theme.body(13)).foregroundStyle(Theme.coverText).lineLimit(1)
                    }
                    .frame(width: 190, alignment: .leading)
                    .padding(.horizontal, 8)
                    Menu {
                        ForEach(Reader.speeds, id: \.self) { speed in
                            Toggle(Self.label(speed), isOn: Binding(get: { reader.speed == speed }, set: { _ in reader.speed = speed }))
                        }
                    } label: {
                        Text(Self.label(reader.speed)).font(Theme.body(15, 600)).foregroundStyle(.white).frame(width: 56, height: 40).contentShape(Rectangle())
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Tempo")
                    .accessibilityLabel("Tempo \(Self.label(reader.speed))")
                }
                button("xmark", "Vorlesen beenden", size: 14) { reader.stop() }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 58)
            .background(Theme.cover, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
            .padding(.bottom, 20)
        }
    }

    private var detail: String {
        let reader = app.reader
        if let progress = reader.model.progressText { return "Stimmen laden einmalig: \(progress)" }
        let voice = Voice.named(reader.voice).name
        return reader.items.count > 1 ? "\(voice) liest \(reader.position + 1) von \(reader.items.count)" : "\(voice) liest"
    }

    static func label(_ speed: Double) -> String {
        speed.formatted(.number.locale(Locale(identifier: "de_DE")).precision(.fractionLength(0...2))) + "×"
    }

    private func button(_ symbol: String, _ label: String, size: CGFloat = 16, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .bold))
                .opacity(isEnabled ? 1 : 0.35)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

struct VoicePicker: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let reader = app.reader
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(order) { voice in
                let isOn = reader.voice == voice.id
                Button { reader.preview(voice) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "play.circle")
                            .font(.system(size: 21, weight: .medium)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(voice.name).font(Theme.body(16, 600))
                            Text(voice.detail).font(Theme.body(14)).foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 58)
                    .background(isOn ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isOn ? Theme.accent : Theme.field, lineWidth: isOn ? 1.5 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(voice.name) auswählen und anhören")
                .accessibilityLabel("\(voice.name), \(voice.detail)")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private var order: [Voice] { (0..<5).flatMap { [Voice.all[$0], Voice.all[$0 + 5]] } }
}
