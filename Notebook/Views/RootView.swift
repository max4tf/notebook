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
                    Sidebar()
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
        case .storage: StoragePage()
        default:
            if let book = store.book(app.openBook) {
                BookPage(book: book).id(book.id)
            } else {
                LibraryPage()
            }
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Notebook").font(Theme.display(30))
                if !app.ownerName.isEmpty {
                    Text("von \(app.ownerName)").font(Theme.display(19, 400)).lineLimit(1)
                }
            }
            .foregroundStyle(Theme.cover)
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 18, trailing: 12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 3))
            .padding(.top, 76)
            .padding(.bottom, 32)

            row("Alle Bücher", .all, store.books.count)
            row("Lese ich gerade", .reading, store.books.filter(\.isReading).count)
            row("Gelesen", .done, store.books.filter { !$0.isReading }.count)
            row("Notizen", .notes, store.pads.reduce(0) { $0 + $1.entries.count }).padding(.top, 20)

            Spacer(minLength: 20)
            storageButton
            UpdateButton().padding(.top, 4)
        }
        .padding(EdgeInsets(top: 0, leading: 20, bottom: 24, trailing: 34))
        .frame(width: 256)
        .frame(maxHeight: .infinity)
        .background(Theme.cover)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.band).frame(width: 9).padding(.trailing, 12).accessibilityHidden(true)
        }
    }

    private func row(_ title: String, _ section: Section, _ count: Int) -> some View {
        Button {
            app.query = ""
            app.section = section
        } label: {
            HStack {
                Text(title).foregroundStyle(.white)
                Spacer()
                Text("\(count)").foregroundStyle(Theme.coverText)
            }
            .font(Theme.body(15, 500))
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(app.section == section ? Theme.coverHigh : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(app.section == section ? .isSelected : [])
    }

    private var storageButton: some View {
        Button { app.section = .storage } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.band).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.folder?.isInCloud == true ? "iCloud Drive" : "Auf diesem Mac").font(Theme.body(15, 600)).foregroundStyle(.white)
                    Text(status).font(Theme.body(13)).foregroundStyle(Theme.coverText)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(app.section == .storage ? Theme.coverHigh : .clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.coverLine))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var symbol: String {
        guard store.folder?.isInCloud == true else { return "internaldrive" }
        return store.isUploaded ? "checkmark.icloud" : "arrow.clockwise.icloud"
    }

    private var status: String {
        guard store.folder?.isInCloud == true else { return "Gesichert" }
        return store.isUploaded ? "Gesichert" : "Wird hochgeladen"
    }
}

struct UpdateButton: View {
    @Environment(UpdateChecker.self) private var updater

    var body: some View {
        Button {
            if case .ready = updater.state {
                updater.installAndRelaunch()
            } else {
                Task { await updater.check(userInitiated: true) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isReady ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.band)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Theme.body(14, 600)).foregroundStyle(.white)
                    Text(detail).font(Theme.body(13)).foregroundStyle(Theme.coverText)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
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
        case .ready: "Neu starten"
        default: "Nach Updates prüfen"
        }
    }

    private var detail: String {
        switch updater.state {
        case .downloading(let version), .ready(let version): "Version \(version)"
        default: "Version \(updater.currentVersion)"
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
            .background(Theme.cover, in: RoundedRectangle(cornerRadius: 6))
            .shadow(color: Theme.ink.opacity(0.3), radius: 12, y: 6)
            .padding(20)
        }
    }
}
