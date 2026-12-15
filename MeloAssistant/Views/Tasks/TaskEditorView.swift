import SwiftUI
import SwiftData

struct TaskEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allTasks: [TaskItem]

    let task: TaskItem?

    @State private var title = ""
    @State private var notes = ""
    @State private var category: TaskCategory = .daily
    @State private var priority: TaskPriority = .normal
    @State private var repeatRule: RepeatRule = .none
    @State private var project = ""
    @State private var hasReminder = true
    @State private var remindAt = Date().addingTimeInterval(3600)
    @State private var hasDue = false
    @State private var dueDate = Date().addingTimeInterval(86400)
    @State private var subtasksText = ""

    private var projects: [String] {
        Array(Set(allTasks.map { $0.project }.filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("المهمة", text: $title)
                        .font(.title3.weight(.semibold))
                    TextField("تفاصيل (اختياري)", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }

                Section("النوع والأولوية") {
                    Picker("النوع", selection: $category) {
                        ForEach(TaskCategory.allCases, id: \.self) { c in
                            Label(c.title, systemImage: c.icon).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    Picker("الأولوية", selection: $priority) {
                        ForEach(TaskPriority.allCases, id: \.self) { p in Text(p.title).tag(p) }
                    }
                    .pickerStyle(.segmented)
                    if category == .work {
                        TextField("المشروع / العميل", text: $project)
                        if !projects.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(projects, id: \.self) { p in
                                        Button { project = p } label: { Chip(text: p, selected: project == p) }
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("التنبيه") {
                    Toggle("فكرني", isOn: $hasReminder)
                    if hasReminder {
                        DatePicker("إمتى", selection: $remindAt)
                        HStack {
                            quick("بعد ساعة") { remindAt = Date().addingTimeInterval(3600) }
                            quick("الليلة 9") { remindAt = at(hour: 21, daysFromNow: 0) }
                            quick("بكرة 9 ص") { remindAt = at(hour: 9, daysFromNow: 1) }
                        }
                    }
                    Picker("التكرار", selection: $repeatRule) {
                        ForEach(RepeatRule.allCases, id: \.self) { r in Text(r.title).tag(r) }
                    }
                    Toggle("آخر معاد للتسليم", isOn: $hasDue)
                    if hasDue {
                        DatePicker("التسليم", selection: $dueDate)
                    }
                }

                if task == nil {
                    Section {
                        TextField("خطوات صغيرة، كل خطوة في سطر", text: $subtasksText, axis: .vertical)
                            .lineLimit(2...8)
                    } header: {
                        Text("قسّمها لخطوات (اختياري)")
                    } footer: {
                        Text("كل سطر هيتعمل مهمة لوحده بنفس الإعدادات. المهام الكبيرة بتتأجل، والصغيرة بتخلص.")
                    }
                }

                if let t = task {
                    Section("الحالة") {
                        LabeledContent("الحالة", value: t.status.title)
                        if t.snoozeCount + t.busyCount > 0 {
                            LabeledContent("مرات التأجيل", value: "\(t.snoozeCount + t.busyCount)")
                        }
                        LabeledContent("اتضافت", value: DateFormatting.dayAndTime(t.createdAt))
                    }
                }
            }
            .navigationTitle(task == nil ? "مهمة جديدة" : "تعديل المهمة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", action: save).bold()
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func quick(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
    }

    private func at(hour: Int, daysFromNow: Int) -> Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: daysFromNow, to: Date()) ?? Date()
        return cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? Date()
    }

    private func load() {
        guard let t = task else { return }
        title = t.title
        notes = t.notes
        category = t.category
        priority = t.priority
        repeatRule = t.repeatRule
        project = t.project
        hasReminder = t.remindAt != nil
        remindAt = t.remindAt ?? Date().addingTimeInterval(3600)
        hasDue = t.dueDate != nil
        dueDate = t.dueDate ?? Date().addingTimeInterval(86400)
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let t = task {
            t.title = cleanTitle
            t.notes = notes
            t.category = category
            t.priority = priority
            t.repeatRule = repeatRule
            t.project = category == .work ? project : ""
            t.remindAt = hasReminder ? remindAt : nil
            t.dueDate = hasDue ? dueDate : nil
        } else {
            let t = TaskItem(title: cleanTitle, notes: notes, category: category, priority: priority,
                             repeatRule: repeatRule, project: category == .work ? project : "",
                             dueDate: hasDue ? dueDate : nil, remindAt: hasReminder ? remindAt : nil)
            context.insert(t)
            let steps = subtasksText.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            for (i, s) in steps.enumerated() {
                let st = TaskItem(title: "\(cleanTitle): \(s)", category: category, priority: priority,
                                  project: category == .work ? project : "",
                                  remindAt: hasReminder ? remindAt.addingTimeInterval(TimeInterval((i + 1) * 1800)) : nil)
                context.insert(st)
            }
        }
        try? context.save()
        NotificationManager.shared.rescheduleAll()
        Haptics.success()
        dismiss()
    }
}
