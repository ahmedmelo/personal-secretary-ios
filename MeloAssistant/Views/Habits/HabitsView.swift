import SwiftUI
import SwiftData

struct HabitsView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Habit> { !$0.archived }, sort: \Habit.createdAt) private var habits: [Habit]
    @State private var showNew = false
    @State private var editing: Habit?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if habits.isEmpty {
                        Card {
                            EmptyStateView(icon: "flame.fill", title: "ابدأ أول عادة",
                                           subtitle: "عادة صغيرة كل يوم أحسن من عادة كبيرة مرة في الأسبوع.")
                        }
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("أفكار سريعة").font(.headline)
                                ForEach(HabitTemplate.all, id: \.name) { t in
                                    Button { addTemplate(t) } label: {
                                        HStack {
                                            Image(systemName: t.icon).foregroundStyle(Color(hex: t.color)).frame(width: 28)
                                            Text(t.name)
                                            Spacer()
                                            Image(systemName: "plus.circle.fill")
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    } else {
                        ForEach(habits) { h in
                            HabitCard(habit: h)
                                .onTapGesture { editing = h }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("العادات")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNew = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                }
            }
            .sheet(isPresented: $showNew) { HabitEditorView(habit: nil) }
            .sheet(item: $editing) { h in HabitEditorView(habit: h) }
        }
    }

    private func addTemplate(_ t: HabitTemplate) {
        let h = Habit(name: t.name, icon: t.icon, colorHex: t.color, targetPerDay: t.target, unit: t.unit)
        h.reminderHour = t.hour
        context.insert(h)
        try? context.save()
        NotificationManager.shared.rescheduleAll()
    }
}

struct HabitTemplate {
    let name: String, icon: String, color: String, target: Int, unit: String, hour: Int
    static let all: [HabitTemplate] = [
        .init(name: "قراءة 10 صفحات", icon: "book.fill", color: "#7B4DFF", target: 1, unit: "", hour: 22),
        .init(name: "رياضة", icon: "figure.run", color: "#16A34A", target: 1, unit: "", hour: 18),
        .init(name: "تعلم حاجة جديدة", icon: "graduationcap.fill", color: "#2F6BFF", target: 1, unit: "", hour: 20),
        .init(name: "الصلاة في وقتها", icon: "moon.stars.fill", color: "#0EA5A4", target: 5, unit: "صلوات", hour: -1),
        .init(name: "نوم بدري", icon: "bed.double.fill", color: "#6366F1", target: 1, unit: "", hour: 23),
        .init(name: "مشي 30 دقيقة", icon: "figure.walk", color: "#FF7A00", target: 1, unit: "", hour: 17)
    ]
}

struct HabitBubble: View {
    @Bindable var habit: Habit

    var body: some View {
        let done = habit.isDone(on: Date())
        let count = habit.count(on: Date())
        let color = Color(hex: habit.colorHex)
        Button {
            Haptics.success()
            withAnimation(.spring) { NotificationManager.shared.logHabit(habit) }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    ProgressRing(progress: Double(count) / Double(max(habit.targetPerDay, 1)), lineWidth: 5, colors: [color, color.opacity(0.6)])
                    Image(systemName: done ? "checkmark" : habit.icon)
                        .font(.title3.bold())
                        .foregroundStyle(color)
                }
                .frame(width: 58, height: 58)
                Text(habit.name).font(.caption2).lineLimit(1).frame(width: 74)
                if habit.currentStreak > 0 {
                    Text("🔥 \(habit.currentStreak)").font(.caption2.bold())
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(done)
    }
}

struct HabitCard: View {
    @Environment(\.modelContext) private var context
    @Bindable var habit: Habit

    var body: some View {
        let color = Color(hex: habit.colorHex)
        let count = habit.count(on: Date())
        let done = habit.isDone(on: Date())
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: habit.icon)
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(color))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name).font(.headline)
                        HStack(spacing: 10) {
                            Label("\(habit.currentStreak) يوم", systemImage: "flame.fill").foregroundStyle(.orange)
                            Label("أفضل \(habit.bestStreak)", systemImage: "trophy.fill").foregroundStyle(.yellow)
                        }
                        .font(.caption)
                    }
                    Spacer()
                    Button {
                        Haptics.success()
                        withAnimation(.spring) { NotificationManager.shared.logHabit(habit) }
                    } label: {
                        ZStack {
                            ProgressRing(progress: Double(count) / Double(max(habit.targetPerDay, 1)), lineWidth: 5,
                                         colors: [color, color.opacity(0.6)])
                            if habit.targetPerDay > 1 {
                                Text("\(count)/\(habit.targetPerDay)").font(.caption2.bold())
                            } else {
                                Image(systemName: done ? "checkmark" : "plus").font(.headline).foregroundStyle(color)
                            }
                        }
                        .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .disabled(done && habit.targetPerDay <= 1)
                }
                HabitHeatmap(habit: habit)
                if habit.missedDaysInRow >= 2 {
                    Label("وقفت \(habit.missedDaysInRow) أيام. ارجع بنسخة صغيرة النهارده.", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .contextMenu {
            if count > 0 {
                Button {
                    let cal = Calendar.current
                    if let last = (habit.logs ?? []).filter({ cal.isDateInToday($0.date) }).max(by: { $0.date < $1.date }) {
                        context.delete(last)
                        try? context.save()
                    }
                } label: { Label("تراجع عن آخر تسجيل", systemImage: "arrow.uturn.backward") }
            }
            Button {
                habit.archived = true
                try? context.save()
                NotificationManager.shared.rescheduleAll()
            } label: { Label("أرشفة", systemImage: "archivebox") }
        }
    }
}

/// Last 5 weeks, one square per day.
struct HabitHeatmap: View {
    let habit: Habit

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let days: [Date] = (0..<35).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        let color = Color(hex: habit.colorHex)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(days, id: \.self) { d in
                let scheduled = habit.isScheduled(on: d)
                let ratio = min(Double(habit.count(on: d)) / Double(max(habit.targetPerDay, 1)), 1)
                RoundedRectangle(cornerRadius: 4)
                    .fill(!scheduled ? Color.clear : (ratio > 0 ? color.opacity(0.3 + 0.7 * ratio) : Color.primary.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(cal.isDateInToday(d) ? color : .clear, lineWidth: 1.5))
                    .frame(height: 16)
            }
        }
    }
}

struct HabitEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let habit: Habit?

    @State private var name = ""
    @State private var icon = "star.fill"
    @State private var colorHex = "#FF7A00"
    @State private var target = 1
    @State private var unit = ""
    @State private var remind = true
    @State private var hour = 20
    @State private var minute = 0
    @State private var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]

    private let icons = ["star.fill", "book.fill", "figure.run", "figure.walk", "drop.fill", "bed.double.fill",
                         "brain.head.profile", "moon.stars.fill", "graduationcap.fill", "pencil", "dumbbell.fill",
                         "leaf.fill", "heart.fill", "music.note", "laptopcomputer", "phone.down.fill", "sun.max.fill", "cup.and.saucer.fill"]
    private let colors = ["#FF7A00", "#E8457C", "#7B4DFF", "#2F6BFF", "#0EA5A4", "#16A34A", "#EAB308", "#6366F1"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("اسم العادة", text: $name)
                    Stepper("الهدف في اليوم: \(target)", value: $target, in: 1...50)
                    if target > 1 { TextField("الوحدة (كوبايات، صفحات...)", text: $unit) }
                }
                Section("الشكل") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(icons, id: \.self) { i in
                            Image(systemName: i)
                                .font(.title3)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(icon == i ? Color(hex: colorHex) : Color.primary.opacity(0.06)))
                                .foregroundStyle(icon == i ? Color.white : Color.primary)
                                .onTapGesture { icon = i }
                        }
                    }
                    HStack {
                        ForEach(colors, id: \.self) { c in
                            Circle().fill(Color(hex: c))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Color.primary, lineWidth: colorHex == c ? 2 : 0))
                                .onTapGesture { colorHex = c }
                        }
                    }
                }
                Section("الأيام") {
                    WeekdayPicker(selected: $weekdays)
                }
                Section("التذكير") {
                    Toggle("فكرني", isOn: $remind)
                    if remind { HourMinutePicker(title: "الساعة", hour: $hour, minute: $minute) }
                }
                if let h = habit {
                    Section {
                        Button(role: .destructive) {
                            context.delete(h)
                            try? context.save()
                            NotificationManager.shared.rescheduleAll()
                            dismiss()
                        } label: { Label("حذف العادة وكل سجلها", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle(habit == nil ? "عادة جديدة" : "تعديل العادة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", action: save).bold().disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || weekdays.isEmpty)
                }
            }
            .onAppear {
                guard let h = habit else { return }
                name = h.name; icon = h.icon; colorHex = h.colorHex; target = h.targetPerDay; unit = h.unit
                remind = h.hasReminder; hour = h.hasReminder ? h.reminderHour : 20; minute = h.reminderMinute
                weekdays = h.weekdays
            }
        }
    }

    private func save() {
        let h = habit ?? Habit(name: name)
        h.name = name.trimmingCharacters(in: .whitespaces)
        h.icon = icon
        h.colorHex = colorHex
        h.targetPerDay = target
        h.unit = unit
        h.reminderHour = remind ? hour : -1
        h.reminderMinute = minute
        h.weekdays = weekdays
        if habit == nil { context.insert(h) }
        try? context.save()
        NotificationManager.shared.rescheduleAll()
        dismiss()
    }
}
