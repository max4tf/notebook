import AppKit
import SwiftUI

struct SettingsPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(AppLock.self) private var lock
    @Environment(UpdateChecker.self) private var updater

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Einstellungen").font(Theme.display(32)).padding(EdgeInsets(top: 30, leading: 40, bottom: 14, trailing: 40))
            sections
        }
    }

    private var sections: some View {
        @Bindable var app = app
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                section {
                    status(cloudTitle, cloudDetail, cloudSymbol)
                    Text("Jedes Buch und jeder Tag ist eine eigene Textdatei, dazu kommt eine für deine Todos. \(store.folder?.isInCloud == true ? "Du kannst sie auch auf dem iPhone in der App „Dateien“ öffnen. " : "")Änderungen erscheinen hier von selbst.")
                        .lineSpacing(3).foregroundStyle(Theme.muted)
                    Text(path).font(Theme.body(15, 600)).textSelection(.enabled)
                    HStack(spacing: 12) {
                        Button("Im Finder zeigen") {
                            if let url = store.folder?.root { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        }
                        .buttonStyle(OutlineButton())
                        Button("Anderen Ordner wählen") {
                            if let url = AppModel.chooseFolder() {
                                app.openDay = nil
                                Task { await store.open(url) }
                            }
                        }
                        .buttonStyle(TextButton(height: 44))
                    }
                }
                section {
                    HStack(spacing: 16) {
                        status(updateTitle, "Version \(updater.currentVersion)", "arrow.triangle.2.circlepath")
                        Spacer()
                        if updater.isReady {
                            Button("Neu starten") { updater.installAndRelaunch() }.buttonStyle(FilledButton()).fixedSize()
                        } else {
                            Button("Nach Updates prüfen") { Task { await updater.check(userInitiated: true) } }
                                .buttonStyle(OutlineButton()).fixedSize().disabled(isUpdating)
                        }
                    }
                }
                section {
                    HStack(spacing: 16) {
                        status("Diktat", speechDetail, "mic")
                        Spacer()
                        switch app.dictation.model.state {
                        case .missing, .failed:
                            Button("Laden") { app.dictation.model.start(onAnyNetwork: true) }.buttonStyle(OutlineButton()).fixedSize()
                        case .loading(let part):
                            ProgressView(value: part).frame(width: 120).accessibilityLabel("Fortschritt")
                        default: EmptyView()
                        }
                    }
                    Text("Versteht auch leises und undeutliches Sprechen. Alles bleibt auf deinem Mac, die Aufnahme wird danach gelöscht.")
                        .lineSpacing(3).foregroundStyle(Theme.muted)
                }
                section {
                    HStack(spacing: 16) {
                        status("Vorlesen", voiceDetail, "speaker.wave.2")
                        Spacer()
                        switch app.reader.model.state {
                        case .missing, .failed:
                            Button("Laden") { app.reader.model.start(onAnyNetwork: true) }.buttonStyle(OutlineButton()).fixedSize()
                        case .loading(let part):
                            ProgressView(value: part).frame(width: 120).accessibilityLabel("Fortschritt")
                        default: EmptyView()
                        }
                    }
                    VoicePicker()
                    HStack(spacing: 14) {
                        Text("Tempo").font(Theme.body(16, 600))
                        Picker("Tempo", selection: Binding(get: { app.reader.speed }, set: { app.reader.speed = $0 })) {
                            ForEach(Reader.speeds, id: \.self) { Text(ReaderBar.label($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 380)
                    }
                    Text("Klick auf eine Stimme, um sie zu hören und auszuwählen. Vorgelesen wird direkt auf deinem Mac, kostenlos und ohne Konto.")
                        .lineSpacing(3).foregroundStyle(Theme.muted)
                }
                section {
                    Text("Aussehen").font(Theme.display(22))
                    Picker("Aussehen", selection: $app.appearance) {
                        ForEach(AppModel.Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 300)
                }
                section {
                    Text("Sperre").font(Theme.display(22))
                    if lock.isAvailable {
                        Toggle("Notebook mit Touch ID oder Mac-Passwort sperren", isOn: Binding(get: { lock.isEnabled }, set: { value in Task { await lock.setEnabled(value) } }))
                            .toggleStyle(.switch)
                        Text("Gesperrt wird beim Start, nach 5 Minuten im Hintergrund und wenn der Mac schläft. Die Textdateien selbst bleiben im Finder lesbar.")
                            .lineSpacing(3).foregroundStyle(Theme.muted)
                        if let error = lock.errorText { Text(error).font(Theme.body(15, 600)) }
                    } else {
                        Text("Dafür braucht dein Mac ein Anmeldepasswort. Du legst es in den Systemeinstellungen fest.").foregroundStyle(Theme.muted)
                    }
                }
                section {
                    Text("Name auf dem Einband").font(Theme.display(22))
                    InputField(placeholder: "Dein Name", text: $app.ownerName).frame(width: 262)
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(EdgeInsets(top: 14, leading: 40, bottom: 40, trailing: 48))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func status(_ title: String, _ detail: String, _ symbol: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Theme.selected, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.display(20))
                Text(detail).foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var speechDetail: String {
        switch app.dictation.model.state {
        case .missing: "Genauere Erkennung noch nicht geladen, \(ModelSource.dictation.sizeText)"
        case .loading(let part): "Lädt \(ModelSource.dictation.sizeText), \(Int(part * 100)) %"
        case .checking: "Wird geprüft"
        case .ready: "Genaue Erkennung ist bereit"
        case .failed(let reason): "Nicht geladen: \(reason)"
        }
    }

    private var voiceDetail: String {
        switch app.reader.model.state {
        case .missing: "Stimmen noch nicht geladen, \(ModelSource.voices.sizeText)"
        case .loading(let part): "Lädt \(ModelSource.voices.sizeText), \(Int(part * 100)) %"
        case .checking: "Wird geprüft"
        case .ready: "\(Voice.named(app.reader.voice).name) liest dir vor"
        case .failed(let reason): "Nicht geladen: \(reason)"
        }
    }

    private var isInCloud: Bool { store.folder?.isInCloud == true }
    private var cloudTitle: String { isInCloud ? "Mit iCloud verbunden" : "Auf diesem Mac gespeichert" }

    private var cloudDetail: String {
        guard isInCloud else { return "Nicht mit iCloud verbunden" }
        return store.isUploaded ? "Alles gesichert" : "Wird hochgeladen"
    }

    private var cloudSymbol: String {
        guard isInCloud else { return "internaldrive" }
        return store.isUploaded ? "checkmark.icloud" : "arrow.clockwise.icloud"
    }

    private var isUpdating: Bool {
        switch updater.state {
        case .checking, .downloading: true
        default: false
        }
    }

    private var updateTitle: String {
        switch updater.state {
        case .checking: "Sucht nach Updates …"
        case .downloading(let version): "Lädt Version \(version) …"
        case .ready(let version): "Version \(version) ist bereit"
        default: updater.isUpToDate ? "Notebook ist aktuell" : "Updates"
        }
    }

    private var path: String {
        guard let root = store.folder?.root.path else { return "" }
        let cloud = Folder.iCloudDrive.path
        if root.hasPrefix(cloud) { return "iCloud Drive" + root.dropFirst(cloud.count).replacingOccurrences(of: "/", with: " / ") }
        return (root as NSString).abbreviatingWithTildeInPath
    }

    private func section<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) { content() }
            .padding(EdgeInsets(top: 24, leading: 28, bottom: 26, trailing: 28))
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 24)
            .padding(.bottom, 20)
    }
}
