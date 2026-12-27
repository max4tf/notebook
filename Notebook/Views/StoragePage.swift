import AppKit
import SwiftUI

struct StoragePage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store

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
}
