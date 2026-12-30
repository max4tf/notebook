import AppKit
import SwiftUI

struct DictationText: View {
    let key: UUID
    @Binding var text: String
    let placeholder: String
    let focus: Int
    var isQuote = false
    @Environment(AppModel.self) private var app

    var body: some View {
        let isShowing = app.dictation.isShowing(key)
        PageText(
            text: isShowing ? .constant(Dictation.join(text, app.dictation.live)) : $text,
            isEditable: !isShowing,
            placeholder: isShowing ? "Sprich einfach los …" : placeholder,
            focus: focus, isQuote: isQuote,
            liveFrom: isShowing ? (text as NSString).length : nil
        )
    }
}

struct Dictated<Content: View>: View {
    let key: UUID
    var hint = ""
    var isCompact = false
    let onText: (String) -> Void
    @ViewBuilder let content: Content
    @Environment(AppModel.self) private var app

    var body: some View {
        let dictation = app.dictation
        ZStack(alignment: .leading) {
            if dictation.target == key, dictation.phase != .idle {
                VStack(alignment: .leading, spacing: 8) {
                    if isCompact, !dictation.live.isEmpty {
                        Text(dictation.live).font(Theme.body(15)).italic().foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    DictationStatus(dictation: dictation, key: key, isCompact: isCompact)
                }
            } else {
                HStack(spacing: 6) {
                    content
                    Button { dictation.start(key, hint: hint, onText: onText) } label: {
                        if isCompact { Image(systemName: "mic.fill") } else { Label("Diktieren", systemImage: "mic.fill") }
                    }
                    .buttonStyle(SoftButton(height: isCompact ? 36 : 38))
                    .keyboardShortcut("d")
                    .disabled(dictation.isBusy)
                    .help("Diktieren (⌘ D)")
                    .accessibilityLabel("Diktieren")
                    if !isCompact, let progress = dictation.model.progressText {
                        Text("Genauere Erkennung lädt: \(progress)").font(Theme.body(14)).foregroundStyle(Theme.muted).padding(.leading, 4)
                    }
                }
                .fixedSize()
            }
        }
        .onDisappear { dictation.finish(key) }
    }
}

private struct DictationStatus: View {
    let dictation: Dictation
    let key: UUID
    let isCompact: Bool

    var body: some View {
        switch dictation.phase {
        case .recording:
            HStack(spacing: 10) {
                LevelBars(levels: isCompact ? Array(dictation.levels.suffix(12)) : dictation.levels)
                Text(String(format: "%d:%02d", dictation.seconds / 60, dictation.seconds % 60))
                    .font(Theme.body(15, 600)).monospacedDigit().foregroundStyle(Theme.ink)
                    .accessibilityLabel("Aufnahme läuft, \(dictation.seconds) Sekunden")
                Button { dictation.finish(key) } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 38, height: 36)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 11))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("d")
                .help("Diktat stoppen (⌘ D)")
                .accessibilityLabel("Diktat stoppen")
                Button("Verwerfen") { dictation.discard() }.buttonStyle(TextButton(height: 36))
            }
            .fixedSize()
        case .failed(let problem):
            VStack(alignment: .leading, spacing: 0) {
                Text(problem.text).font(Theme.body(14, 600)).foregroundStyle(Theme.ink).lineLimit(isCompact ? 4 : 1).truncationMode(.tail)
                HStack(spacing: 2) {
                    if let url = problem.settings {
                        Button("Einstellungen öffnen") { NSWorkspace.shared.open(url) }.buttonStyle(TextButton(size: 14, height: 28))
                    }
                    if dictation.canRetry { Button("Nochmal versuchen") { dictation.write() }.buttonStyle(TextButton(size: 14, height: 28)) }
                    Button(dictation.canRetry ? "Verwerfen" : "OK") { dictation.discard() }.buttonStyle(TextButton(size: 14, height: 28))
                }
                .padding(.leading, -8)
                .fixedSize()
            }
        default:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(waiting).font(Theme.body(15)).foregroundStyle(Theme.muted).lineLimit(2)
                Button("Abbrechen") { dictation.discard() }.buttonStyle(TextButton(height: 36))
            }
        }
    }

    private var waiting: String {
        switch dictation.phase {
        case .starting: "Mikrofon wird gestartet …"
        case .downloading: "Deutsch wird einmalig geladen …"
        default: "Text wird sauber geschrieben …"
        }
    }
}

private struct LevelBars: View {
    let levels: [CGFloat]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule().fill(Theme.accent).frame(width: 3, height: 3 + levels[index] * 23)
            }
        }
        .frame(height: 26)
        .animation(.linear(duration: 0.08), value: levels)
        .accessibilityHidden(true)
    }
}
