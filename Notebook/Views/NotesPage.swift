import SwiftUI

struct NotesPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isWriting: Bool
    @State private var deleting: DayEntry?
    @State private var edge: Edge = .leading

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    private var days: [Date] {
        Set(store.pads.map(\.day) + [today]).sorted()
    }

    private var current: Date {
        let wanted = app.openDay ?? today
        return days.contains(wanted) ? wanted : today
    }

    private var editing: UUID? { app.editing[AppModel.dailyKey] }

    private var draft: Binding<String> {
        Binding(get: { app.drafts[AppModel.dailyKey] ?? "" }, set: { app.drafts[AppModel.dailyKey] = $0 })
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 0) {
                header
                ZStack(alignment: .topLeading) {
                    page(current)
                        .id(current)
                        .transition(reduceMotion ? .opacity : .push(from: edge))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
                if current == today || editing != nil {
                    composer
                } else {
                    Button("Zu heute") { open(today) }.buttonStyle(SoftButton())
                }
            }
            aside.frame(width: 288)
        }
        .padding(EdgeInsets(top: 30, leading: 40, bottom: 24, trailing: 28))
        .onAppear { if current == today { isWriting = true } }
        .onChange(of: app.writeRequest) { isWriting = true }
        .confirmationDialog("Diese Notiz löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
            Button("Löschen", role: .destructive) {
                store.deleteEntry(entry.id, on: current)
                if editing == entry.id { clear() }
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(DateText.title(current)).font(Theme.display(32)).lineLimit(1)
                Text(DateText.long(current)).font(Theme.body(16)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 12)
            turn("chevron.left", "Früherer Tag", days.last { $0 < current }, .leftArrow)
            turn("chevron.right", "Späterer Tag", days.first { $0 > current }, .rightArrow)
        }
        .padding(.bottom, 18)
    }

    private func turn(_ symbol: String, _ label: String, _ target: Date?, _ key: KeyEquivalent) -> some View {
        RoundButton(symbol: symbol, label: label, isEnabled: target != nil) { if let target { open(target) } }
            .keyboardShortcut(key, modifiers: [.command, .option])
    }

    private var aside: some View {
        VStack(alignment: .leading, spacing: 18) {
            MonthCalendar(selected: current, marked: Set(days), onPick: open)
                .padding(EdgeInsets(top: 16, leading: 12, bottom: 14, trailing: 12))
                .card(radius: 22)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(days.reversed(), id: \.self) { row($0) }
                }
            }
            .scrollIndicators(.never)
        }
    }

    private func row(_ day: Date) -> some View {
        let entries = store.pad(on: day)?.entries ?? []
        return Button { open(day) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(DateText.due(day)).font(Theme.body(15, 600))
                Text(entries.last?.text.replacingOccurrences(of: "\n", with: " ") ?? "Noch leer")
                    .font(Theme.body(14)).foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(day == current ? Theme.selected : .clear, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(day == current ? .isSelected : [])
    }

    private func page(_ day: Date) -> some View {
        let entries = store.pad(on: day)?.entries ?? []
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                if entries.isEmpty {
                    Text("Noch nichts notiert.").font(Theme.body(18)).foregroundStyle(Theme.muted).padding(.leading, 18).padding(.top, 10)
                }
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
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, -18)
    }

    private func open(_ day: Date) {
        guard day != current else { return }
        if editing != nil { clear() }
        edge = day > current ? .trailing : .leading
        withAnimation(.easeInOut(duration: 0.25)) { app.openDay = day == today ? nil : day }
        if day == today { isWriting = true }
    }

    private var composer: some View {
        Composer(placeholder: "Was willst du festhalten?", text: draft, isEditing: editing != nil, focus: $isWriting) {
            let text = draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            if let editing, store.pad(on: current)?.entries.contains(where: { $0.id == editing }) == true {
                store.editEntry(editing, on: current, text: text)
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

struct MonthCalendar: View {
    let selected: Date
    let marked: Set<Date>
    let allowsAll: Bool
    let onPick: (Date) -> Void
    @State private var month: Date

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }()

    init(selected: Date, marked: Set<Date>, allowsAll: Bool = false, onPick: @escaping (Date) -> Void) {
        self.selected = selected
        self.marked = marked
        self.allowsAll = allowsAll
        self.onPick = onPick
        _month = State(initialValue: Self.calendar.dateInterval(of: .month, for: selected)?.start ?? selected)
    }

    private var cells: [Date?] {
        let calendar = Self.calendar
        let offset = (calendar.component(.weekday, from: month) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        return Array(repeating: nil, count: offset) + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month) }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(DateText.monthYear(month)).font(Theme.body(15, 600)).padding(.leading, 8)
                Spacer()
                step("chevron.left", "Früherer Monat", -1)
                step("chevron.right", "Späterer Monat", 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 2), count: 7), spacing: 2) {
                ForEach(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"], id: \.self) {
                    Text($0).font(Theme.body(12)).foregroundStyle(Theme.muted)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { cell(day) } else { Color.clear.frame(height: 36) }
                }
            }
        }
        .frame(width: 264, height: 300, alignment: .top)
        .onChange(of: selected) { month = Self.calendar.dateInterval(of: .month, for: selected)?.start ?? selected }
        .foregroundStyle(Theme.ink)
    }

    private func step(_ symbol: String, _ label: String, _ value: Int) -> some View {
        Button { month = Self.calendar.date(byAdding: .month, value: value, to: month) ?? month } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).frame(width: 32, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func cell(_ day: Date) -> some View {
        let hasNotes = marked.contains(day)
        let isSelected = day == selected
        return Button { onPick(day) } label: {
            Text(DateText.number(day))
                .font(Theme.body(14, hasNotes ? 600 : 400))
                .foregroundStyle(isSelected ? Theme.onAccent : hasNotes || allowsAll ? Theme.ink : Theme.muted)
                .frame(width: 36, height: 36)
                .background(isSelected ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 11))
                .overlay(alignment: .bottom) {
                    if hasNotes { Circle().fill(isSelected ? Theme.onAccent : Theme.accent).frame(width: 4, height: 4).padding(.bottom, 4) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!hasNotes && !allowsAll)
        .accessibilityLabel(DateText.weekday(day))
    }
}
