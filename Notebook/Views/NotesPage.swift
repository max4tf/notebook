import SwiftUI

struct NotesPage: View {
    private struct Column: Identifiable {
        enum Kind { case strip, preview, open }
        let day: Date
        let kind: Kind
        var id: Date { day }
    }

    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isWriting: Bool
    @State private var deleting: DayEntry?
    @State private var isPickingDay = false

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
        GeometryReader { geometry in
            HStack(spacing: 12) {
                ForEach(columns(width: geometry.size.width)) { column in
                    switch column.kind {
                    case .strip: strip(column.day)
                    case .preview: preview(column.day)
                    case .open: panel(column.day)
                    }
                }
            }
        }
        .padding(20)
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

    private func columns(width: CGFloat) -> [Column] {
        let days = days
        guard let index = days.firstIndex(of: current) else { return [] }
        var later: [Date] = []
        if index + 1 < days.count { later.append(days[index + 1]) }
        if current != today, !later.contains(today) { later.append(today) }
        var room = width - 500 - CGFloat(later.count) * 116
        var result = [Column(day: current, kind: .open)]
        var earlier = Array(days[..<index])
        if room >= 262, let last = earlier.popLast() {
            result.insert(Column(day: last, kind: .preview), at: 0)
            room -= 262
        }
        while room >= 116, let last = earlier.popLast() {
            result.insert(Column(day: last, kind: .strip), at: 0)
            room -= 116
        }
        return result + later.map { Column(day: $0, kind: .strip) }
    }

    private func open(_ day: Date) {
        guard day != current else { return }
        if editing != nil { clear() }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { app.openDay = day == today ? nil : day }
        if day == today { isWriting = true }
    }

    private func count(_ day: Date) -> String {
        let count = store.pad(on: day)?.entries.count ?? 0
        return count == 1 ? "1 Notiz" : "\(count) Notizen"
    }

    private func strip(_ day: Date) -> some View {
        let colors = PanelColors.day(day)
        return Button { open(day) } label: {
            VStack(spacing: 2) {
                Text(DateText.short(day)).font(Theme.display(16, 600))
                Text(DateText.number(day)).font(Theme.display(44))
                Text(DateText.month(day)).font(Theme.body(14))
                Spacer()
                Text(count(day)).font(Theme.body(14))
            }
            .lineLimit(1)
            .foregroundStyle(colors.ink)
            .padding(.vertical, 26)
            .frame(width: 104)
            .frame(maxHeight: .infinity)
            .background(colors.fill, in: RoundedRectangle(cornerRadius: 30))
            .contentShape(RoundedRectangle(cornerRadius: 30))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(DateText.weekday(day)), \(count(day))")
        .accessibilityAddTraits(.isButton)
    }

    private func preview(_ day: Date) -> some View {
        let colors = PanelColors.day(day)
        return Button { open(day) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(DateText.title(day)).font(Theme.display(16, 600))
                Text(DateText.number(day)).font(Theme.display(44))
                Text(DateText.month(day)).font(Theme.body(14))
                VStack(alignment: .leading, spacing: 16) {
                    ForEach((store.pad(on: day)?.entries ?? []).prefix(4)) { entry in
                        Text(entry.text).font(Theme.body(17)).lineSpacing(3).lineLimit(5)
                    }
                }
                .padding(.top, 24)
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
                Text(count(day)).font(Theme.body(14)).padding(.top, 12)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(colors.ink)
            .padding(26)
            .frame(width: 250, alignment: .leading)
            .frame(maxHeight: .infinity)
            .background(colors.fill, in: RoundedRectangle(cornerRadius: 30))
            .contentShape(RoundedRectangle(cornerRadius: 30))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(DateText.weekday(day)), \(count(day))")
    }

    private func panel(_ day: Date) -> some View {
        let colors = PanelColors.day(day)
        let entries = store.pad(on: day)?.entries ?? []
        return VStack(alignment: .leading, spacing: 0) {
            header(day, colors)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if entries.isEmpty { Text("Noch nichts notiert.").font(Theme.body(18)) }
                    ForEach(entries) { entry in
                        EntryRow(label: entry.time, text: entry.text, colors: colors) {
                            app.editing[AppModel.dailyKey] = entry.id
                            app.drafts[AppModel.dailyKey] = entry.text
                            isWriting = true
                        } onDelete: {
                            deleting = entry
                        }
                    }
                }
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if day == today || editing != nil {
                composer(day, colors).padding(.horizontal, -14)
            }
        }
        .foregroundStyle(colors.ink)
        .padding(EdgeInsets(top: 26, leading: 38, bottom: 24, trailing: 30))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(colors.fill, in: RoundedRectangle(cornerRadius: 30))
    }

    private func header(_ day: Date, _ colors: PanelColors) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: -14) {
                Text(DateText.heading(day)).font(Theme.display(19, 600))
                Text(DateText.number(day)).font(Theme.display(108)).tracking(-5)
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DateText.weekday(day))
            Spacer(minLength: 12)
            turn("chevron.left", "Früherer Tag", days.last { $0 < day }, .leftArrow)
            turn("chevron.right", "Späterer Tag", days.first { $0 > day }, .rightArrow)
            Button { isPickingDay = true } label: {
                HStack(spacing: 8) {
                    Text(DateText.monthYear(day))
                    Image(systemName: "calendar")
                }
                .font(Theme.body(15, 600))
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(colors.soft, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .padding(.leading, 6)
            .help("Tag auswählen")
            .popover(isPresented: $isPickingDay, arrowEdge: .bottom) {
                MonthCalendar(selected: day, marked: Set(days)) { picked in
                    isPickingDay = false
                    open(picked)
                }
            }
        }
    }

    private func turn(_ symbol: String, _ label: String, _ target: Date?, _ key: KeyEquivalent) -> some View {
        Button { if let target { open(target) } } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(target == nil ? 0.3 : 1)
        .disabled(target == nil)
        .keyboardShortcut(key, modifiers: [.command, .option])
        .help(label)
        .accessibilityLabel(label)
    }

    private func composer(_ day: Date, _ colors: PanelColors) -> some View {
        Composer(placeholder: "Was willst du festhalten?", text: draft, isEditing: editing != nil, colors: colors, focus: $isWriting) {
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
                Text(DateText.monthYear(month)).font(Theme.display(17, 600))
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
        .padding(18)
        .frame(width: 302, height: 330, alignment: .top)
        .background(.white)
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
                .foregroundStyle(isSelected ? .white : hasNotes || allowsAll ? Theme.ink : Theme.muted)
                .frame(width: 36, height: 36)
                .background(isSelected ? Theme.cover : .clear, in: RoundedRectangle(cornerRadius: 11))
                .overlay(alignment: .bottom) {
                    if hasNotes { Circle().fill(isSelected ? Theme.band : Theme.cover).frame(width: 4, height: 4).padding(.bottom, 4) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!hasNotes && !allowsAll)
        .accessibilityLabel(DateText.weekday(day))
    }
}
