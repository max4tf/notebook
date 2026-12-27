import SwiftUI

struct TodosPage: View {
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isWriting: Bool
    @State private var draft = ""
    @State private var due: Date?
    @State private var editing: UUID?
    @State private var deleting: Todo?
    @State private var isClearing = false
    @State private var isPickingDay = false

    private var open: [Todo] {
        store.todos.enumerated().filter { !$0.element.isDone }.sorted {
            ($0.element.due ?? .distantFuture, $0.offset) < ($1.element.due ?? .distantFuture, $1.offset)
        }.map(\.element)
    }

    private var done: [Todo] {
        store.todos.enumerated().filter(\.element.isDone).sorted {
            ($0.element.doneOn ?? .distantPast, $0.offset) > ($1.element.doneOn ?? .distantPast, $1.offset)
        }.map(\.element)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            openList
            doneList.frame(width: 288)
        }
        .padding(EdgeInsets(top: 30, leading: 40, bottom: 24, trailing: 28))
        .onAppear { isWriting = true }
        .onChange(of: app.writeRequest) { isWriting = true }
        .confirmationDialog("Dieses Todo löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { todo in
            Button("Löschen", role: .destructive) {
                store.deleteTodos([todo.id])
                if editing == todo.id { clear() }
            }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
        .confirmationDialog("Alle erledigten Todos löschen?", isPresented: $isClearing) {
            Button("Löschen", role: .destructive) { store.deleteTodos(Set(done.map(\.id))) }
            Button("Abbrechen", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
    }

    private var openList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Todos").font(Theme.display(32))
            Text(open.isEmpty ? "Nichts offen" : "\(open.count) offen").font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.bottom, 18)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if open.isEmpty {
                        Text(done.isEmpty ? "Schreib unten dein erstes Todo." : "Alles erledigt.")
                            .font(Theme.body(18)).foregroundStyle(Theme.muted).padding(.leading, 18).padding(.top, 10)
                    }
                    ForEach(open) { row($0) }
                }
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, -14)
            composer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var doneList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Erledigt").font(Theme.body(15, 600))
                Spacer()
                if !done.isEmpty {
                    MoreMenu { Button("Alle erledigten löschen …", role: .destructive) { isClearing = true } }
                }
            }
            .padding(EdgeInsets(top: 14, leading: 20, bottom: 6, trailing: 12))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if done.isEmpty { Text("Noch nichts abgehakt.").foregroundStyle(Theme.muted).padding(.leading, 12) }
                    ForEach(done) { row($0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 0, leading: 8, bottom: 14, trailing: 8))
            }
        }
        .card(radius: 22)
    }

    private func row(_ todo: Todo) -> some View {
        TodoRow(todo: todo) {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { store.toggleTodo(todo.id) }
        } onEdit: {
            editing = todo.id
            draft = todo.text
            due = todo.due
            isWriting = true
        } onDelete: {
            deleting = todo
        }
    }

    private var composer: some View {
        HStack(spacing: 8) {
            TextField("", text: $draft)
                .textFieldStyle(.plain)
                .placeholder("Was steht an?", isShown: draft.isEmpty, color: Theme.muted)
                .font(Theme.body(17))
                .focused($isWriting)
                .onSubmit(save)
                .accessibilityLabel("Neues Todo")
            Button { isPickingDay = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "calendar")
                    if let due { Text(DateText.due(due)) }
                }
                .font(Theme.body(15, 600))
                .padding(.horizontal, 13)
                .frame(height: 42)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help("Bis wann?")
            .accessibilityLabel(due.map { "Fällig \(DateText.due($0))" } ?? "Fälligkeit wählen")
            .popover(isPresented: $isPickingDay, arrowEdge: .top) {
                VStack(spacing: 0) {
                    MonthCalendar(selected: due ?? Calendar.current.startOfDay(for: .now), marked: [], allowsAll: true) { picked in
                        due = picked
                        isPickingDay = false
                        isWriting = true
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
            if editing != nil { Button("Abbrechen", action: clear).buttonStyle(TextButton(height: 42)) }
            Button(editing == nil ? "Hinzufügen" : "Speichern", action: save)
                .buttonStyle(FilledButton(height: 42))
                .fixedSize()
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(EdgeInsets(top: 8, leading: 19, bottom: 8, trailing: 8))
        .card(radius: 29)
    }

    private func save() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
            if let editing, store.todos.contains(where: { $0.id == editing }) {
                store.editTodo(editing, text: text, due: due)
            } else {
                store.addTodo(text, due: due)
            }
        }
        clear()
        isWriting = true
    }

    private func clear() {
        editing = nil
        draft = ""
        due = nil
    }
}

private struct TodoRow: View {
    let todo: Todo
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var isHovered = false

    private var isOverdue: Bool { (todo.due ?? .distantFuture) < Calendar.current.startOfDay(for: .now) }

    private var detail: String? {
        todo.due.map { isOverdue ? "Überfällig seit \(DateText.due($0).lowercasedIfRelative)" : DateText.due($0) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: todo.isDone ? 17 : 21, weight: .regular))
                    .foregroundStyle(todo.isDone ? Theme.muted : Theme.accent)
                    .frame(width: 34, height: todo.isDone ? 30 : 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(todo.isDone ? "Wieder öffnen: \(todo.text)" : "Abhaken: \(todo.text)")
            VStack(alignment: .leading, spacing: 1) {
                Text(todo.text)
                    .font(Theme.body(todo.isDone ? 15 : 18))
                    .foregroundStyle(todo.isDone ? Theme.muted : Theme.ink)
                    .strikethrough(todo.isDone)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !todo.isDone {
                    Text(detail).font(Theme.body(14, isOverdue ? 600 : 400)).foregroundStyle(isOverdue ? Theme.accent : Theme.muted)
                }
            }
            .padding(.top, 5)
            Spacer(minLength: 0)
            MoreMenu { actions }.opacity(isHovered ? 1 : 0).padding(.top, 2)
        }
        .padding(EdgeInsets(top: 6, leading: 6, bottom: 8, trailing: 8))
        .background(isHovered ? (todo.isDone ? Theme.selected : Theme.card) : .clear, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        if !todo.isDone {
            Button("Bearbeiten", action: onEdit)
            Divider()
        }
        Button("Löschen …", role: .destructive, action: onDelete)
    }
}

private extension String {
    var lowercasedIfRelative: String { self == "Gestern" ? "gestern" : self }
}
