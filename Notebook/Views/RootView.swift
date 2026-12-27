import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(UpdateChecker.self) private var updater
    @Environment(AppLock.self) private var lock

    var body: some View {
        @Bindable var app = app
        @Bindable var store = store
        Group {
            if lock.isLocked {
                LockView()
            } else if !store.isLoaded {
                Theme.desk
            } else if store.folder == nil {
                StartView()
            } else {
                HStack(spacing: 0) {
                    Rail()
                    page.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.desk)
        .overlay(alignment: .bottomTrailing) { UpdateBanner() }
        .ignoresSafeArea()
        .font(Theme.body())
        .foregroundStyle(Theme.ink)
        .tint(Theme.cover)
        .preferredColorScheme(.light)
        .onChange(of: lock.isLocked) { if lock.isLocked { app.editor = nil } }
        .sheet(item: $app.editor) { BookEditor(book: $0.book) }
        .alert("Das hat nicht geklappt", isPresented: Binding(get: { store.errorText != nil }, set: { if !$0 { store.errorText = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.errorText ?? "")
        }
        .alert("Updates", isPresented: Binding(get: { updater.message != nil }, set: { if !$0 { updater.dismissMessage() } })) {
            Button("OK") {}
        } message: {
            Text(updater.message ?? "")
        }
    }

    @ViewBuilder private var page: some View {
        switch app.section {
        case .notes: NotesPage()
        case .todos: TodosPage()
        case .settings: StoragePage()
        default:
            if let book = store.book(app.openBook) {
                BookPage(book: book).id(book.id)
            } else {
                LibraryPage()
            }
        }
    }
}

struct Rail: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store

    var body: some View {
        VStack(spacing: 8) {
            item("Bücher", "books.vertical", isOn: app.section == .books) {
                app.query = ""
                app.section = .books
            }
            item("Notizen", "calendar", isOn: app.section == .notes) {
                app.openDay = nil
                app.section = .notes
            }
            item("Todos", "checklist", isOn: app.section == .todos) { app.section = .todos }
            item("Suchen", "magnifyingglass", isOn: false) { app.search() }
            Spacer(minLength: 20)
            item(status, symbol, isOn: app.section == .settings) { app.section = .settings }
            Text(status)
                .font(Theme.body(12))
                .foregroundStyle(Theme.coverText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 70)
                .padding(.top, -8)
                .accessibilityHidden(true)
            UpdateButton().padding(.top, 6)
        }
        .padding(EdgeInsets(top: 64, leading: 0, bottom: 16, trailing: 0))
        .frame(width: 88)
        .frame(maxHeight: .infinity)
        .background(Theme.cover)
    }

    private func item(_ title: String, _ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(isOn ? Theme.cover : Theme.coverText)
                .frame(width: 52, height: 52)
                .background(isOn ? Theme.band : .clear, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var isInCloud: Bool { store.folder?.isInCloud == true }

    private var symbol: String {
        guard isInCloud else { return "internaldrive" }
        return store.isUploaded ? "checkmark.icloud" : "arrow.clockwise.icloud"
    }

    private var status: String {
        guard isInCloud else { return "Auf diesem Mac" }
        return store.isUploaded ? "In iCloud gesichert" : "Wird hochgeladen"
    }
}

struct UpdateButton: View {
    @Environment(UpdateChecker.self) private var updater
    @State private var isHovered = false

    var body: some View {
        Button {
            if case .ready = updater.state {
                updater.installAndRelaunch()
            } else {
                Task { await updater.check(userInitiated: true) }
            }
        } label: {
            Text(title)
                .font(Theme.body(12, isReady ? 600 : 400))
                .multilineTextAlignment(.center)
                .foregroundStyle(isReady ? Theme.band : Theme.coverText)
                .underline(isHovered && !isBusy)
                .frame(width: 76)
                .frame(minHeight: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .onHover { isHovered = $0 }
        .help("Version \(updater.currentVersion)")
    }

    private var isReady: Bool {
        if case .ready = updater.state { return true }
        return false
    }

    private var isBusy: Bool {
        switch updater.state {
        case .checking, .downloading: true
        default: false
        }
    }

    private var title: String {
        switch updater.state {
        case .checking: "Sucht …"
        case .downloading: "Lädt Update …"
        case .ready(let version): "Neu starten für \(version)"
        default: "Nach Updates prüfen"
        }
    }
}

struct StartView: View {
    @Environment(NotebookStore.self) private var store

    private var hasCloud: Bool { FileManager.default.fileExists(atPath: Folder.iCloudDrive.path) }

    var body: some View {
        HStack(spacing: 80) {
            ClosedNotebook()

            VStack(alignment: .leading, spacing: 14) {
                Text("Wo liegt dein Notizbuch?").font(Theme.display(38)).fixedSize(horizontal: false, vertical: true)
                Text("Notebook legt in deiner iCloud Drive einen Ordner an. Gibt es ihn dort schon, wird er geöffnet.")
                    .font(Theme.body(17)).lineSpacing(4).foregroundStyle(Theme.muted)
                    .padding(.bottom, 14)
                if hasCloud {
                    Button {
                        Task { await store.open(Folder.iCloudDrive.appendingPathComponent("Notebook", isDirectory: true)) }
                    } label: { Text("In iCloud Drive speichern").frame(maxWidth: .infinity) }
                        .buttonStyle(FilledButton(height: 52))
                } else {
                    Text("iCloud Drive ist auf diesem Mac nicht eingeschaltet. Du findest den Schalter in den Systemeinstellungen unter deinem Namen, iCloud.")
                        .foregroundStyle(Theme.muted)
                }
                Button {
                    if let url = AppModel.chooseFolder() { Task { await store.open(url) } }
                } label: { Text("Anderen Ordner wählen").frame(maxWidth: .infinity) }
                    .buttonStyle(OutlineButton(height: 52))
            }
            .frame(width: 390)
        }
    }
}

struct ClosedNotebook: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 5, bottomTrailingRadius: 16, topTrailingRadius: 16).fill(Theme.cover)
            Rectangle().fill(Color(hex: 0x131B40)).frame(width: 2).padding(.leading, 20)
            Rectangle().fill(Theme.band).frame(width: 15).padding(.leading, 285)
            VStack(alignment: .leading, spacing: 0) {
                Text("Notebook").font(Theme.display(37))
                if !app.ownerName.isEmpty { Text("von \(app.ownerName)").font(Theme.display(24, 400)).lineLimit(1) }
            }
            .foregroundStyle(Theme.cover)
            .padding(EdgeInsets(top: 20, leading: 20, bottom: 24, trailing: 12))
            .frame(width: 208, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 3))
            .padding(.leading, 50)
            .padding(.top, 84)
        }
        .frame(width: 340, height: 484)
        .shadow(color: Theme.ink.opacity(0.35), radius: 26, y: 22)
        .accessibilityHidden(true)
    }
}

struct UpdateBanner: View {
    @Environment(UpdateChecker.self) private var updater

    var body: some View {
        if case .ready(let version) = updater.state {
            HStack(spacing: 14) {
                Text("Notebook \(version) ist bereit").font(Theme.body(15, 500)).foregroundStyle(.white)
                Button("Neu starten") { updater.installAndRelaunch() }
                    .buttonStyle(.plain)
                    .font(Theme.body(15, 600))
                    .foregroundStyle(Theme.band)
            }
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(Theme.cover, in: Capsule())
            .shadow(color: Theme.ink.opacity(0.3), radius: 12, y: 6)
            .padding(20)
        }
    }
}
