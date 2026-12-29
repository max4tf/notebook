import SwiftUI

struct TodosPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var adding: Todo.Status?
    @State private var editing: UUID?
    @State private var deleting: Todo?
    @State private var isClearing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Todos").font(Theme.display(32))
                Spacer()
                Button("Neues Todo") { add(.open) }.buttonStyle(FilledButton()).fixedSize()
            }
            .padding(.bottom, 22)
            HStack(alignment: .top, spacing: 16) {
                ForEach(Todo.Status.allCases, id: \.self) { status in
                    BoardColumn(
                        status: status, todos: store.todos.filter { $0.status == status },
                        adding: $adding, editing: $editing,
                        onMove: move, onDelete: { deleting = $0 }, onClear: { isClearing = true }
                    )
                }
            }
        }
        .padding(EdgeInsets(top: 30, leading: 40, bottom: 28, trailing: 40))
        .onAppear { if app.writeRequest != app.handledRequest { add(.open) } }
        .onChange(of: app.writeRequest) { add(.open) }
        .confirmationDialog("Dieses Todo löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { todo in
            Button("Löschen", role: .destructive) { store.deleteTodos([todo.id]) }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
        .confirmationDialog("Alle erledigten Todos löschen?", isPresented: $isClearing) {
            Button("Löschen", role: .destructive) { store.deleteTodos(Set(store.todos.filter(\.isDone).map(\.id))) }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private func add(_ status: Todo.Status) {
        app.handledRequest = app.writeRequest
        editing = nil
        adding = status
    }

    private func move(_ id: UUID, _ status: Todo.Status, _ target: UUID?) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { store.moveTodo(id, to: status, before: target) }
    }
}

private struct BoardColumn: View {
    let status: Todo.Status
    let todos: [Todo]
    @Binding var adding: Todo.Status?
    @Binding var editing: UUID?
    let onMove: (UUID, Todo.Status, UUID?) -> Void
    let onDelete: (Todo) -> Void
    let onClear: () -> Void
    @Environment(NotebookStore.self) private var store
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(status.title).font(Theme.display(18, 600))
                Text("\(todos.count)").font(Theme.body(15)).foregroundStyle(Theme.muted)
                Spacer()
                if status == .done {
                    if !todos.isEmpty { MoreMenu { Button("Alle erledigten löschen …", role: .destructive, action: onClear) } }
                } else {
                    Button {
                        editing = nil
                        adding = status
                    } label: {
                        Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.accent)
                            .frame(width: 32, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Todo hinzufügen")
                    .accessibilityLabel("Todo zu \(status.title) hinzufügen")
                }
            }
            .frame(height: 28)
            .padding(EdgeInsets(top: 14, leading: 18, bottom: 10, trailing: 10))
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 10) {
                        if adding == status {
                            TodoEditor(text: "", due: nil, saveTitle: "Hinzufügen", staysOpen: true) { text, due in
                                store.addTodo(text, due: due, status: status)
                            } onCancel: {
                                adding = nil
                            }
                        }
                        ForEach(todos) { card($0) }
                        if todos.isEmpty, adding != status {
                            Text(hint).font(Theme.body(15)).foregroundStyle(Theme.muted)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(EdgeInsets(top: 0, leading: 10, bottom: 12, trailing: 10))
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
                    .contentShape(Rectangle())
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isTargeted ? Theme.selected : Theme.column, in: RoundedRectangle(cornerRadius: 22))
        .overlay { if isTargeted { RoundedRectangle(cornerRadius: 21).strokeBorder(Theme.accent, lineWidth: 2) } }
        .dropDestination(for: String.self) { items, _ in drop(items, before: nil) } isTargeted: { isTargeted = $0 }
    }

    private var hint: String {
        switch status {
        case .open: "Nichts offen."
        case .doing: "Zieh hierher, woran du gerade arbeitest."
        case .done: "Zieh hierher, was fertig ist."
        }
    }

    private func drop(_ items: [String], before target: UUID?) -> Bool {
        guard let id = items.first.flatMap(UUID.init(uuidString:)), store.todos.contains(where: { $0.id == id }) else { return false }
        onMove(id, status, target)
        return true
    }

    @ViewBuilder private func card(_ todo: Todo) -> some View {
        if editing == todo.id {
            TodoEditor(text: todo.text, due: todo.due, saveTitle: "Speichern", staysOpen: false) { text, due in
                store.editTodo(todo.id, text: text, due: due)
                editing = nil
            } onCancel: {
                editing = nil
            }
        } else {
            TodoCard(todo: todo) { onMove(todo.id, $0, nil) } onEdit: {
                adding = nil
                editing = todo.id
            } onDelete: {
                onDelete(todo)
            }
            .draggable(todo.id.uuidString) {
                Text(todo.text).font(Theme.body(16)).foregroundStyle(Theme.ink).lineLimit(2)
                    .padding(14).frame(width: 240, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            }
            .dropDestination(for: String.self) { items, _ in drop(items, before: todo.id) }
        }
    }
}

private struct TodoCard: View {
    let todo: Todo
    let onMove: (Todo.Status) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var isHovered = false

    private var isOverdue: Bool { !todo.isDone && (todo.due ?? .distantFuture) < Calendar.current.startOfDay(for: .now) }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Button { onMove(todo.isDone ? .open : .done) } label: {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(todo.isDone ? Theme.muted : Theme.accent)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(todo.isDone ? "Wieder öffnen: \(todo.text)" : "Abhaken: \(todo.text)")
            VStack(alignment: .leading, spacing: 4) {
                Text(todo.text)
                    .font(Theme.body(16))
                    .strikethrough(todo.isDone)
                    .foregroundStyle(todo.isDone ? Theme.muted : Theme.ink)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let due = todo.due, !todo.isDone {
                    Label(isOverdue ? "Überfällig: \(DateText.due(due))" : DateText.due(due), systemImage: "calendar")
                        .font(Theme.body(13, isOverdue ? 600 : 400))
                        .foregroundStyle(isOverdue ? Theme.accent : Theme.muted)
                }
            }
            .padding(.top, 5)
            Spacer(minLength: 0)
            MoreMenu { actions }.opacity(isHovered ? 1 : 0)
        }
        .padding(EdgeInsets(top: 9, leading: 8, bottom: 12, trailing: 6))
        .card(radius: 14)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        ForEach(Todo.Status.allCases.filter { $0 != todo.status }, id: \.self) { status in
            Button("Nach „\(status.title)“") { onMove(status) }
        }
        Divider()
        Button("Bearbeiten", action: onEdit)
        Button("Löschen …", role: .destructive, action: onDelete)
    }
}

private struct TodoEditor: View {
    @State var text: String
    @State var due: Date?
    let saveTitle: String
    let staysOpen: Bool
    let onSave: (String, Date?) -> Void
    let onCancel: () -> Void
    @Environment(AppModel.self) private var app
    @FocusState private var isFocused: Bool
    @State private var isPickingDay = false
    @State private var key = UUID()

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .placeholder("Was steht an?", isShown: text.isEmpty, color: Theme.muted)
                .font(Theme.body(16))
                .lineLimit(1...5)
                .focused($isFocused)
                .onSubmit(save)
                .onExitCommand(perform: onCancel)
                .accessibilityLabel("Todo")
            Button { isPickingDay = true } label: {
                Label(due.map(DateText.due) ?? "Datum", systemImage: "calendar").font(Theme.body(14, 600)).foregroundStyle(Theme.accent)
                    .frame(height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $isPickingDay, arrowEdge: .bottom) {
                VStack(spacing: 6) {
                    MonthCalendar(selected: due ?? Calendar.current.startOfDay(for: .now), marked: [], allowsAll: true) { picked in
                        due = picked
                        isPickingDay = false
                    }
                    if due != nil {
                        Button("Ohne Datum") {
                            due = nil
                            isPickingDay = false
                        }
                        .buttonStyle(TextButton())
                    }
                }
                .padding(18)
                .background(Theme.card)
            }
            Dictated(key: key, isCompact: true) { spoken in
                let line = Dictation.join(text, spoken).replacingOccurrences(of: "\n", with: " ")
                text = line.hasSuffix(".") ? String(line.dropLast()) : line
            } content: {
                Button(saveTitle, action: save).buttonStyle(FilledButton(height: 36)).disabled(trimmed.isEmpty)
                Button("Abbrechen", action: onCancel).buttonStyle(TextButton(height: 36))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.accent, lineWidth: 1.5))
        .onAppear { isFocused = true }
    }

    private func save() {
        guard !trimmed.isEmpty, app.dictation.target != key else { return }
        onSave(trimmed, due)
        if staysOpen {
            text = ""
            due = nil
            isFocused = true
        }
    }
}
