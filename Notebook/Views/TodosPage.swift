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

    private let colors = PanelColors.todos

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
        HStack(spacing: 12) {
            openPanel
            donePanel
        }
        .padding(20)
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

    private var openPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: -14) {
                Text("Zu tun").font(Theme.display(19, 600))
                Text("\(open.count)").font(Theme.display(108)).tracking(-5)
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(open.count) offene Todos")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if open.isEmpty {
                        Text(done.isEmpty ? "Schreib unten dein erstes Todo." : "Alles erledigt.").font(Theme.body(18))
                    }
                    ForEach(open) { row($0) }
                }
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            composer.padding(.horizontal, -14)
        }
        .foregroundStyle(colors.ink)
        .padding(EdgeInsets(top: 26, leading: 38, bottom: 24, trailing: 30))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(colors.fill, in: RoundedRectangle(cornerRadius: 30))
    }

    private var donePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Erledigt").font(Theme.display(19, 600))
                Spacer()
                if !done.isEmpty {
                    MoreMenu { Button("Alle erledigten löschen …", role: .destructive) { isClearing = true } }
                }
            }
            .frame(height: 28)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if done.isEmpty { Text("Noch nichts abgehakt.").foregroundStyle(Theme.muted) }
                    ForEach(done) { row($0) }
                }
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(EdgeInsets(top: 24, leading: 26, bottom: 16, trailing: 16))
        .frame(width: 300)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 30))
    }

    private func row(_ todo: Todo) -> some View {
        TodoRow(todo: todo, colors: todo.isDone ? PanelColors() : colors) {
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
                .placeholder("Was steht an?", isShown: draft.isEmpty, color: colors.ink.opacity(0.75))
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
                .frame(height: 46)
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
                        .padding(.bottom, 12)
                    }
                }
                .background(.white)
            }
            if editing != nil { Button("Abbrechen", action: clear).buttonStyle(TextButton(height: 46, color: colors.ink)) }
            Button(editing == nil ? "Hinzufügen" : "Speichern", action: save)
                .buttonStyle(FilledButton(height: 46))
                .fixedSize()
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(EdgeInsets(top: 9, leading: 22, bottom: 9, trailing: 9))
        .background(colors.soft, in: RoundedRectangle(cornerRadius: 32))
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
    let colors: PanelColors
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var isHovered = false

    private var detail: String? {
        if todo.isDone { return todo.doneOn.map(DateText.due) }
        guard let due = todo.due else { return nil }
        return due < Calendar.current.startOfDay(for: .now) ? "Überfällig: \(DateText.due(due))" : DateText.due(due)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: todo.isDone ? 18 : 22, weight: .medium))
                    .foregroundStyle(colors.label)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(todo.isDone ? "Wieder öffnen: \(todo.text)" : "Abhaken: \(todo.text)")
            VStack(alignment: .leading, spacing: 1) {
                Text(todo.text)
                    .font(Theme.body(todo.isDone ? 16 : 18))
                    .strikethrough(todo.isDone)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail { Text(detail).font(Theme.body(14, todo.isDone ? 400 : 600)) }
            }
            .foregroundStyle(todo.isDone ? Theme.muted : colors.ink)
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.top, todo.isDone ? 6 : 4)
            Spacer(minLength: 0)
            MoreMenu(color: colors.ink) { actions }.opacity(isHovered ? 1 : 0).padding(.top, 3)
        }
        .padding(.leading, -6)
        .padding(.bottom, 6)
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
