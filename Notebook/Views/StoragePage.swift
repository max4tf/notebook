import AppKit
import SwiftUI

struct StoragePage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(NotesSync.self) private var sync
    @State private var folders: [NotesFolder]?
    @State private var selection: NotesFolder?
    @State private var isLoading = false
    @State private var problem: String?

    var body: some View {
        @Bindable var app = app
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Speicherort").font(Theme.display(40)).padding(.bottom, 28)
                section {
                    Text(store.folder?.isInCloud == true ? "Dein Ordner in iCloud Drive" : "Dein Ordner auf diesem Mac").font(Theme.display(22))
                    Text("Jedes Buch und jede Notiz ist eine eigene Textdatei. \(store.folder?.isInCloud == true ? "Du kannst sie auch auf dem iPhone in der App „Dateien“ öffnen. " : "")Änderungen erscheinen hier von selbst.")
                        .lineSpacing(3).foregroundStyle(Theme.muted)
                    Text(path).font(Theme.body(15, 600)).textSelection(.enabled)
                    HStack(spacing: 12) {
                        Button("Im Finder zeigen") {
                            if let url = store.folder?.root { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        }
                        .buttonStyle(OutlineButton())
                        Button("Anderen Ordner wählen") {
                            if let url = AppModel.chooseFolder() {
                                app.openNote = nil
                                Task { await store.open(url) }
                            }
                        }
                        .buttonStyle(TextButton(height: 44))
                    }
                }
                section { notesSection }
                section {
                    Text("Name auf dem Einband").font(Theme.display(22))
                    InputField(placeholder: "Dein Name", text: $app.ownerName).frame(width: 262)
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(EdgeInsets(top: 40, leading: 48, bottom: 40, trailing: 48))
            .frame(maxWidth: .infinity, alignment: .leading)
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
            .background(.white, in: RoundedRectangle(cornerRadius: 6))
            .padding(.bottom, 20)
    }

    @ViewBuilder private var notesSection: some View {
        Text("Apple Notizen").font(Theme.display(22))
        if let folder = sync.folder {
            Text("Verknüpft mit „\(folder.name)“ (\(folder.account)). Jedes Buch wird dort eine Notiz. Was du in diesem Ordner schreibst, kommt hierher zurück.")
                .lineSpacing(3).foregroundStyle(Theme.muted)
            if let error = sync.errorText {
                Text(error).font(Theme.body(15, 600)).textSelection(.enabled)
            } else if let date = sync.lastSync {
                Text("Zuletzt abgeglichen um \(DateText.time(date)) Uhr").foregroundStyle(Theme.muted)
            }
            HStack(spacing: 12) {
                Button(sync.isSyncing ? "Gleicht ab …" : "Jetzt abgleichen") { Task { await sync.sync() } }
                    .buttonStyle(OutlineButton())
                    .disabled(sync.isSyncing)
                Button("Verknüpfung trennen") { sync.disconnect() }.buttonStyle(TextButton(height: 44))
            }
        } else {
            Text("Leg in Apple Notizen einen Ordner an und wähle ihn hier aus. Notebook speichert deine Bücher und Notizen dann auch dort und übernimmt neue Notizen aus diesem Ordner.")
                .lineSpacing(3).foregroundStyle(Theme.muted)
            Text("Nimm am besten einen leeren Ordner: Bearbeitest du eine Notiz hier, geht ihre Formatierung in Apple Notizen verloren.")
                .lineSpacing(3).foregroundStyle(Theme.muted)
            if let problem { Text(problem).font(Theme.body(15, 600)).textSelection(.enabled) }
            if let folders {
                Picker("Ordner", selection: $selection) {
                    Text("Ordner wählen").tag(NotesFolder?.none)
                    ForEach(folders) { Text("\($0.name) (\($0.account))").tag(NotesFolder?.some($0)) }
                }
                .labelsHidden()
                .frame(width: 320)
                HStack(spacing: 12) {
                    Button("Ordner verknüpfen") {
                        if let selection { Task { await sync.connect(selection) } }
                    }
                    .buttonStyle(FilledButton())
                    .disabled(selection == nil)
                    Button("Ordner „Notebook“ neu anlegen") { create() }.buttonStyle(TextButton(height: 44))
                }
            } else {
                Button(isLoading ? "Ordner werden geladen …" : "Mit Apple Notizen verknüpfen") { load() }
                    .buttonStyle(FilledButton())
                    .disabled(isLoading)
            }
        }
    }

    private func load() {
        isLoading = true
        problem = nil
        Task {
            do { folders = try await sync.availableFolders() } catch { problem = error.localizedDescription }
            isLoading = false
        }
    }

    private func create() {
        problem = nil
        Task {
            do { await sync.connect(try await sync.createFolder("Notebook")) } catch { problem = error.localizedDescription }
        }
    }
}
