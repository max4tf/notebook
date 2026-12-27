import SwiftUI

struct NotesPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isWriting: Bool
    @State private var deleting: DayEntry?
    @State private var edge: Edge = .trailing

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    private var days: [Date] {
        let query = app.query
        var days = store.pads.filter { $0.matches(query) }.map(\.day)
        if query.isEmpty, !days.contains(today) { days.append(today) }
        return days.sorted(by: >)
    }

    private var current: Date? {
        let wanted = app.openDay ?? today
        return days.contains(wanted) ? wanted : days.first
    }

    private var editing: UUID? { app.editing[AppModel.dailyKey] }

    private var draft: Binding<String> {
        Binding(get: { app.drafts[AppModel.dailyKey] ?? "" }, set: { app.drafts[AppModel.dailyKey] = $0 })
    }

    var body: some View {
        @Bindable var app = app
        Spread {
            VStack(alignment: .leading, spacing: 14) {
                Text("Notizen").font(Theme.display(30))
                InputField(placeholder: "Notizen durchsuchen", text: $app.query)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(days, id: \.self) { row($0) }
                    }
                    if days.isEmpty {
                        Text("Keine Notiz passt zu deiner Suche.").frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .scrollIndicators(.never)
            }
            .padding(EdgeInsets(top: 28, leading: 24, bottom: 20, trailing: 34))
        } right: {
            if let day = current {
                VStack(alignment: .leading, spacing: 0) {
                    header(day)
                    ZStack(alignment: .topLeading) {
                        page(day)
                            .id(day)
                            .transition(reduceMotion ? .opacity : .push(from: edge))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                    if day == today || editing != nil {
                        composer(day)
                    } else {
                        Button("Zu heute") { open(today) }.buttonStyle(OutlineButton())
                    }
                }
                .padding(EdgeInsets(top: 30, leading: 44, bottom: 24, trailing: 28))
            }
        }
        .onAppear { if current == today { isWriting = true } }
        .onChange(of: app.writeRequest) { isWriting = true }
        .confirmationDialog("Diese Notiz löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
            Button("Löschen", role: .destructive) {
                if let day = current { store.deleteEntry(entry.id, on: day) }
                if editing == entry.id { clear() }
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private func open(_ day: Date) {
        guard day != current else { return }
        if editing != nil { clear() }
        edge = day > (current ?? day) ? .trailing : .leading
        withAnimation(.easeInOut(duration: 0.28)) { app.openDay = day == today ? nil : day }
    }

    private func row(_ day: Date) -> some View {
        let entries = store.pad(on: day)?.entries ?? []
        return Button { open(day) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(DateText.relative(day)).font(Theme.body(15, 600)).lineLimit(1)
                    Spacer()
                    if !entries.isEmpty { Text("\(entries.count)").font(Theme.body(14)).foregroundStyle(Theme.muted) }
                }
                Text(entries.first?.text.replacingOccurrences(of: "\n", with: " ") ?? "Noch leer")
                    .font(Theme.body(14)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(day == current ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(day == current ? .isSelected : [])
    }

    private func header(_ day: Date) -> some View {
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DateText.title(day)).font(Theme.display(30)).lineLimit(1)
                Text(DateText.long(day)).font(Theme.body(15)).foregroundStyle(Theme.muted)
            }
            Spacer()
            turn("chevron.left", "Früherer Tag", days.first { $0 < day }, .leftArrow)
            turn("chevron.right", "Späterer Tag", days.last { $0 > day }, .rightArrow)
        }
        .padding(.bottom, 22)
    }

    private func turn(_ symbol: String, _ label: String, _ target: Date?, _ key: KeyEquivalent) -> some View {
        Button { if let target { open(target) } } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.cover)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(target == nil ? 0.3 : 1)
        .disabled(target == nil)
        .keyboardShortcut(key, modifiers: [.command, .option])
        .help(label)
        .accessibilityLabel(label)
    }

    private func page(_ day: Date) -> some View {
        let entries = store.pad(on: day)?.entries ?? []
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if entries.isEmpty { Text("Schreib unten deine erste Notiz für heute.").font(Theme.body(17)) }
                ForEach(entries) { entry in
                    EntryRow(label: entry.time, text: entry.text) {
                        app.editing[AppModel.dailyKey] = entry.id
                        app.drafts[AppModel.dailyKey] = entry.text
                        isWriting = true
                    } onDelete: {
                        deleting = entry
                    }
                }
            }
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func composer(_ day: Date) -> some View {
        Composer(placeholder: "Was willst du festhalten?", text: draft, isEditing: editing != nil, focus: $isWriting) {
            let text = draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            if let editing, store.pad(on: day)?.entries.contains(where: { $0.id == editing }) == true {
                store.editEntry(editing, on: day, text: text)
            } else {
                store.addEntry(text)
                app.openDay = nil
            }
            clear()
        } onCancel: {
            clear()
        } accessory: {
            EmptyView()
        }
    }

    private func clear() {
        app.editing[AppModel.dailyKey] = nil
        app.drafts[AppModel.dailyKey] = nil
    }
}
