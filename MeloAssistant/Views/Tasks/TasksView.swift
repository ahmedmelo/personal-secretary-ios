import SwiftUI
import SwiftData

enum TaskFilter: String, CaseIterable {
    case today, upcoming, all, work, ideas, done

    var title: String {
        switch self {
        case .today: return "النهارده"
        case .upcoming: return "الجاي"
        case .all: return "الكل"
        case .work: return "الشغل"
        case .ideas: return "أفكار"
        case .done: return "خلصت"
        }
    }
}

struct TasksView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @State private var filter: TaskFilter = .today
    @State private var editing: TaskItem?
    @State private var showNew = false
    @State private var search = ""

    private var filtered: [TaskItem] {
        let cal = Calendar.current
        var list: [TaskItem]
        switch filter {
        case .today:
            list = tasks.filter { t in
                guard t.isOpen else { return false }
                guard let d = t.remindAt ?? t.dueDate else { return true }  // undated tasks show in today
                return cal.isDateInToday(d) || d < Date()
            }
        case .upcoming:
            list = tasks.filter { t in
                guard t.isOpen, let d = t.remindAt ?? t.dueDate else { return false }
                return d > cal.startOfDay(for: Date()).addingTimeInterval(86400)
            }
        case .all: list = tasks.filter { $0.isOpen }
        case .work: list = tasks.filter { $0.isOpen && $0.category == .work }
        case .ideas: list = tasks.filter { $0.isOpen && $0.category == .idea }
        case .done: list = tasks.filter { !$0.isOpen }.sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
        }
        if !search.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.notes.localizedCaseInsensitiveContains(search) || $0.project.localizedCaseInsensitiveContains(search) }
        }
        if filter != .done {
            list.sort { a, b in
                if a.isOverdue != b.isOverdue { return a.isOverdue }
                if a.priorityRaw != b.priorityRaw { return a.priorityRaw > b.priorityRaw }
                return (a.remindAt ?? a.dueDate ?? .distantFuture) < (b.remindAt ?? b.dueDate ?? .distantFuture)
            }
        }
        return list
    }

    private var groupedByProject: [(String, [TaskItem])] {
        let groups = Dictionary(grouping: filtered) { $0.project.isEmpty ? "بدون مشروع" : $0.project }
        return groups.sorted { $0.key < $1.key }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                QuickAddBar()
                    .padding(.horizontal)
                    .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TaskFilter.allCases, id: \.self) { f in
                            Button { withAnimation { filter = f } } label: {
                                Chip(text: f.title, selected: filter == f)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }

                List {
                    if filtered.isEmpty {
                        EmptyStateView(icon: "checkmark.seal.fill", title: "مفيش مهام هنا",
                                       subtitle: "اكتب مهمة فوق زي: \"اتصل بالعميل بكرة الساعة 5 مهم شغل\"")
                            .listRowBackground(Color.clear)
                    } else if filter == .work {
                        ForEach(groupedByProject, id: \.0) { project, items in
                            Section(project) {
                                ForEach(items) { t in row(t) }
                            }
                        }
                    } else {
                        ForEach(filtered) { t in row(t) }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("المهام")
            .searchable(text: $search, prompt: "دوّر في المهام")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNew = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                }
            }
            .sheet(item: $editing) { t in TaskEditorView(task: t) }
            .sheet(isPresented: $showNew) { TaskEditorView(task: nil) }
        }
    }

    @ViewBuilder
    private func row(_ t: TaskItem) -> some View {
        TaskRow(task: t) { editing = t }
            .swipeActions(edge: .leading) {
                if t.isOpen {
                    Button { NotificationManager.shared.handleTaskAction(NotifAction.done, task: t) } label: {
                        Label("عملته", systemImage: "checkmark")
                    }.tint(.green)
                    Button { NotificationManager.shared.handleTaskAction(NotifAction.working, task: t) } label: {
                        Label("بعمله", systemImage: "arrow.triangle.2.circlepath")
                    }.tint(.teal)
                }
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    context.delete(t)
                    try? context.save()
                    NotificationManager.shared.rescheduleAll()
                } label: { Label("حذف", systemImage: "trash") }
                if t.isOpen {
                    Button { NotificationManager.shared.handleTaskAction(NotifAction.tomorrow, task: t) } label: {
                        Label("بكرة", systemImage: "calendar")
                    }.tint(.indigo)
                    Button { NotificationManager.shared.handleTaskAction(NotifAction.snooze60, task: t) } label: {
                        Label("ساعة", systemImage: "clock")
                    }.tint(.orange)
                }
            }
    }
}

struct QuickAddBar: View {
    @Environment(\.modelContext) private var context
    @State private var text = ""
    @FocusState private var focused: Bool
    @State private var preview: QuickAddParser.Result?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(.tint)
                TextField("أضف بسرعة: اجتماع التيم بكرة 11 الصبح مهم", text: $text)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .onChange(of: text) { _, v in
                        preview = v.trimmingCharacters(in: .whitespaces).isEmpty ? nil : QuickAddParser.parse(v)
                    }
                if !text.isEmpty {
                    Button(action: add) {
                        Image(systemName: "arrow.up.circle.fill").font(.title2)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))

            if let p = preview, focused {
                HStack(spacing: 6) {
                    if let d = p.date { Chip(text: DateFormatting.dayAndTime(d), icon: "bell") }
                    if let c = p.category { Chip(text: c.title, icon: c.icon, color: .named(c.colorName)) }
                    if let pr = p.priority { Chip(text: pr.title, icon: "exclamationmark", color: .red) }
                    if let r = p.repeatRule { Chip(text: r.title, icon: "repeat", color: .purple) }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func add() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let r = QuickAddParser.parse(trimmed)
        let t = TaskItem(title: r.title, category: r.category ?? .daily, priority: r.priority ?? .normal,
                         repeatRule: r.repeatRule ?? .none, dueDate: r.date, remindAt: r.date)
        context.insert(t)
        try? context.save()
        NotificationManager.shared.rescheduleAll()
        Haptics.success()
        text = ""
        preview = nil
    }
}
