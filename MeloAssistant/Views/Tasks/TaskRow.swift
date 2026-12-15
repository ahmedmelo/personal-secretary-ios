import SwiftUI
import SwiftData

struct TaskRow: View {
    @Bindable var task: TaskItem
    var onEdit: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                Haptics.success()
                withAnimation(.spring) {
                    NotificationManager.shared.handleTaskAction(NotifAction.done, task: task)
                }
            } label: {
                Image(systemName: task.status == .done ? "checkmark.circle.fill" :
                        (task.status == .inProgress ? "circle.dotted.circle" : "circle"))
                    .font(.title2)
                    .foregroundStyle(task.status == .done ? Color.green : Color.named(task.category.colorName))
            }
            .buttonStyle(.plain)
            .disabled(!task.isOpen)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(task.status == .done || task.status == .cancelled)
                    .foregroundStyle(task.isOpen ? Color.primary : Color.secondary)
                HStack(spacing: 6) {
                    Chip(text: task.category.title, icon: task.category.icon, color: .named(task.category.colorName))
                    if task.priority.rawValue >= TaskPriority.high.rawValue {
                        Chip(text: task.priority.title, icon: "exclamationmark",
                             color: task.priority == .urgent ? .red : .orange)
                    }
                    if task.status == .inProgress {
                        Chip(text: "شغال عليه", icon: "arrow.triangle.2.circlepath", color: .teal)
                    }
                    if task.repeatRule != .none {
                        Image(systemName: "repeat").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let when = task.remindAt ?? task.dueDate, task.isOpen {
                    Label(DateFormatting.dayAndTime(when), systemImage: "bell")
                        .font(.caption)
                        .foregroundStyle(task.isOverdue ? Color.red : Color.secondary)
                }
                if task.snoozeCount + task.busyCount >= 3 && task.isOpen {
                    Label("اتأجلت \(task.snoozeCount + task.busyCount) مرات. قسّمها؟", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { onEdit?() }
        .contextMenu { TaskActionsMenu(task: task) }
    }
}

struct TaskActionsMenu: View {
    let task: TaskItem
    @Environment(\.modelContext) private var context

    var body: some View {
        if task.isOpen {
            Button { act(NotifAction.done) } label: { Label("عملته خلاص", systemImage: "checkmark.circle") }
            Button { act(NotifAction.working) } label: { Label("فاكر وبعمله دلوقتي", systemImage: "arrow.triangle.2.circlepath") }
            Button { act(NotifAction.snooze10) } label: { Label("فكرني بعد 10 دقايق", systemImage: "clock") }
            Button { act(NotifAction.snooze60) } label: { Label("فكرني بعد ساعة", systemImage: "hourglass") }
            Button { act(NotifAction.busy) } label: { Label("مش فاضي دلوقتي", systemImage: "hand.raised") }
            Button { act(NotifAction.tomorrow) } label: { Label("خليها لبكرة", systemImage: "calendar") }
            Divider()
            Button {
                task.status = .cancelled
                try? context.save()
                NotificationManager.shared.rescheduleAll()
            } label: { Label("إلغاء المهمة", systemImage: "xmark.circle") }
        } else {
            Button {
                task.status = .pending
                task.completedAt = nil
                try? context.save()
            } label: { Label("رجّعها مفتوحة", systemImage: "arrow.uturn.backward") }
        }
        Button(role: .destructive) {
            context.delete(task)
            try? context.save()
            NotificationManager.shared.rescheduleAll()
        } label: { Label("حذف", systemImage: "trash") }
    }

    private func act(_ a: String) {
        Haptics.tap()
        NotificationManager.shared.handleTaskAction(a, task: task)
    }
}
