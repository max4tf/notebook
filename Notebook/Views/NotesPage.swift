import SwiftUI

struct NotesPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focus = 0
    @State private var editFocus = 0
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
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Notizen").font(Theme.display(32))
                Spacer()
                if current != today { Button("Zu heute") { open(today) }.buttonStyle(SoftButton()) }
                ReadButton(items: reading, title: DateText.title(current))
                turn("chevron.left", "Früherer Tag", days.last { $0 < current }, .leftArrow)
                turn("chevron.right", "Späterer Tag", days.first { $0 > current }, .rightArrow)
            }
            .frame(height: 40)
            .padding(.bottom, 16)
            OpenBook {
                leftPage
            } right: {
                ZStack {
                    page(current)
                        .id(current)
                        .transition(reduceMotion ? .opacity : .push(from: edge))
                }
                .clipped()
            }
        }
        .padding(EdgeInsets(top: 24, leading: 32, bottom: 32, trailing: 32))
        .onAppear { if current == today { focus += 1 } }
        .onChange(of: app.writeRequest) { focus += 1 }
        .confirmationDialog("Diese Notiz löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
            Button("Löschen", role: .destructive) {
                store.deleteEntry(entry.id, on: current)
                clear(entry.id)
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private func turn(_ symbol: String, _ label: String, _ target: Date?, _ key: KeyEquivalent) -> some View {
        RoundButton(symbol: symbol, label: label, isEnabled: target != nil) { if let target { open(target) } }
            .keyboardShortcut(key, modifiers: [.command, .option])
    }

    private var reading: [ReadItem] { (store.pad(on: current)?.entries ?? []).map { ReadItem(id: $0.id, text: $0.text) } }

    private var leftPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: -10) {
                    Text(DateText.heading(current)).font(Theme.display(18, 600))
                    Text(DateText.number(current)).font(Theme.display(92)).tracking(-4)
                    Text(DateText.monthYear(current)).font(Theme.body(17)).foregroundStyle(Theme.muted)
                }
                .lineLimit(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DateText.weekday(current))
                MonthCalendar(selected: current, marked: Set(days), onPick: open)
                    .padding(.leading, -8)
                    .padding(.top, 26)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 30, leading: 34, bottom: 24, trailing: 0))
        }
        .scrollIndicators(.never)
    }

    private func page(_ day: Date) -> some View {
        RuledPage {
            if day == today { focus += 1 }
        } content: {
            ForEach(store.pad(on: day)?.entries ?? []) { entry($0, on: day) }
            if day == today {
                PageWriter(key: AppModel.dailyKey, text: draft, placeholder: "Hier weiterschreiben …", focus: focus) {
                    let text = draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    store.addEntry(text)
                    clear(AppModel.dailyKey)
                    focus += 1
                } margin: {
                    Color.clear
                }
            }
        }
    }

    @ViewBuilder private func entry(_ entry: DayEntry, on day: Date) -> some View {
        if editing == entry.id {
            PageWriter(
                key: entry.id, text: Binding(get: { app.drafts[entry.id] ?? entry.text }, set: { app.drafts[entry.id] = $0 }),
                focus: editFocus, onCancel: { clear(entry.id) }, onSave: {
                    let text = (app.drafts[entry.id] ?? entry.text).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    store.editEntry(entry.id, on: day, text: text)
                    clear(entry.id)
                }
            ) {
                MarginLabel(text: entry.time)
            }
        } else {
            PageEntry(id: entry.id, label: entry.time, text: entry.text, onRead: { app.reader.play(reading, title: DateText.title(current), from: entry.id) }) {
                app.editing[AppModel.dailyKey] = entry.id
                app.drafts[entry.id] = entry.text
                editFocus += 1
            } onDelete: {
                deleting = entry
            }
        }
    }

    private func open(_ day: Date) {
        guard day != current else { return }
        if let editing { clear(editing) }
        edge = day > current ? .trailing : .leading
        withAnimation(.easeInOut(duration: 0.25)) { app.openDay = day == today ? nil : day }
    }

    private func clear(_ key: UUID) {
        if editing == key { app.editing[AppModel.dailyKey] = nil }
        app.drafts[key] = nil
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
        .frame(width: 264)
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
