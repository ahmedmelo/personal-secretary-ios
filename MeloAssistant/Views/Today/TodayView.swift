import SwiftUI
import SwiftData
import UserNotifications

struct TodayView: View {
    @Binding var selectedTab: Int
    @Environment(\.modelContext) private var context
    @Query private var tasks: [TaskItem]
    @Query(filter: #Predicate<Habit> { !$0.archived }, sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \Meal.hour) private var meals: [Meal]
    @Query private var mealLogs: [MealLog]
    @Query(sort: \Appointment.date) private var appointments: [Appointment]
    @Query private var water: [WaterLog]
    @AppStorage(SettingsKey.userName) private var userName = "ميلو"
    @AppStorage(SettingsKey.accent) private var accentRaw = AccentChoice.orange.rawValue
    @AppStorage(SettingsKey.waterTarget) private var waterTarget = 8

    @State private var suggestion: Suggestion?
    @State private var editing: TaskItem?
    @State private var notificationsDenied = false
    @State private var savedToast = false

    private var accent: AccentChoice { AccentChoice(rawValue: accentRaw) ?? .orange }
    private var cal: Calendar { Calendar.current }

    private var todayTasks: [TaskItem] {
        tasks.filter { t in
            guard let d = t.remindAt ?? t.dueDate else { return false }
            return cal.isDateInToday(d) || (t.isOpen && d < Date())
        }
        .sorted { a, b in
            if a.isOpen != b.isOpen { return a.isOpen }
            if a.isOverdue != b.isOverdue { return a.isOverdue }
            return (a.remindAt ?? a.dueDate ?? .distantFuture) < (b.remindAt ?? b.dueDate ?? .distantFuture)
        }
    }

    private var doneToday: Int {
        tasks.filter { ($0.completedAt).map { cal.isDateInToday($0) } ?? false }.count
    }

    private var todaysHabits: [Habit] { habits.filter { $0.isScheduled(on: Date()) } }

    private var todaysMeals: [Meal] {
        let wd = cal.component(.weekday, from: Date())
        return meals.filter { $0.weekdays.contains(wd) }.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    private var todaysAppointments: [Appointment] {
        appointments.filter { cal.isDateInToday($0.date) && !$0.done }
    }

    private var waterToday: Int {
        water.filter { cal.isDateInToday($0.date) }.reduce(0) { $0 + $1.cups }
    }

    private var progress: Double {
        let openToday = todayTasks.filter { $0.isOpen }.count
        let totalTasks = doneToday + openToday
        let habitDone = todaysHabits.filter { $0.isDone(on: Date()) }.count
        let total = totalTasks + todaysHabits.count
        guard total > 0 else { return 0 }
        return Double(doneToday + habitDone) / Double(total)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    if notificationsDenied { permissionBanner }
                    renewalBanner
                    QuickAddBar()
                    suggestionCard
                    tasksSection
                    if !todaysAppointments.isEmpty { appointmentsSection }
                    if !todaysHabits.isEmpty { habitsSection }
                    if !todaysMeals.isEmpty || waterTarget > 0 { dietSection }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarHidden(true)
            .sheet(item: $editing) { t in TaskEditorView(task: t) }
            .task {
                if suggestion == nil {
                    suggestion = SuggestionEngine.daily(for: Date(), snapshot: UserSnapshot.build(context))
                }
                let status = await NotificationManager.shared.authorizationStatus()
                if status == .notDetermined {
                    _ = await NotificationManager.shared.requestPermission()
                    NotificationManager.shared.rescheduleAll()
                }
                notificationsDenied = await NotificationManager.shared.authorizationStatus() == .denied
            }
            .overlay(alignment: .bottom) {
                if savedToast {
                    Text("اتحفظ ✓")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .background(Capsule().fill(.ultraThickMaterial))
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .padding(.bottom, 20)
                }
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        ZStack(alignment: .topLeading) {
            AccentGradient()
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(DateFormatting.greeting()) يا \(userName) 👋")
                        .font(.title2.bold())
                    Text(DateFormatting.day(Date()))
                        .font(.subheadline)
                        .opacity(0.9)
                    let open = todayTasks.filter { $0.isOpen }.count
                    Text(open == 0 ? "مفيش مهام مفتوحة النهارده" : "فاضلك \(open) مهام النهارده")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(.white.opacity(0.25)))
                }
                Spacer()
                ZStack {
                    ProgressRing(progress: progress, lineWidth: 9, colors: [.white, .white.opacity(0.7)])
                    Text("\(Int(progress * 100))%")
                        .font(.headline.bold())
                }
                .frame(width: 72, height: 72)
            }
            .foregroundStyle(.white)
            .padding(20)
        }
    }

    private var permissionBanner: some View {
        Card {
            HStack {
                Image(systemName: "bell.slash.fill").foregroundStyle(.red)
                VStack(alignment: .leading) {
                    Text("التنبيهات مقفولة").font(.subheadline.bold())
                    Text("من غيرها مش هقدر أفكرك. افتح الإعدادات وفعّلها.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("فتح") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    @ViewBuilder
    private var renewalBanner: some View {
        if let days = SigningInfo.daysLeft, days <= 2 {
            Card {
                HStack {
                    Image(systemName: "key.fill").foregroundStyle(days <= 0 ? .red : .orange)
                    VStack(alignment: .leading) {
                        Text(days <= 0 ? "جدد التطبيق النهارده!" : "فاضل \(days) يوم على تجديد التطبيق")
                            .font(.subheadline.bold())
                        Text("وصّل الموبايل بالكمبيوتر وجدده من Sideloadly.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
    }

    private var suggestionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "lightbulb.fill").foregroundStyle(.yellow)
                    Text("اقتراح النهارده").font(.headline)
                    Spacer()
                    if let s = suggestion {
                        Chip(text: s.isPersonal ? "من بياناتك" : s.area.title, icon: s.area.icon, color: .named(s.area.colorName))
                    }
                }
                if let s = suggestion {
                    Text(s.title).font(.subheadline.bold())
                    Text(s.body).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button {
                            let t = TaskItem(title: s.title, notes: s.body, category: s.area == .work || s.area == .marketing ? .work : .personal,
                                             remindAt: Date().addingTimeInterval(3600))
                            context.insert(t)
                            try? context.save()
                            NotificationManager.shared.rescheduleAll()
                            toast()
                        } label: { Label("حوّلها لمهمة", systemImage: "plus.circle") }
                        Button {
                            context.insert(Note(title: s.title, body: s.body, tag: s.area.title, isIdea: true))
                            try? context.save()
                            toast()
                        } label: { Label("احفظها", systemImage: "bookmark") }
                        Spacer()
                        Button {
                            withAnimation { suggestion = SuggestionEngine.randomFromLibrary() }
                        } label: { Image(systemName: "arrow.clockwise") }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "مهام النهارده", icon: "checklist",
                          trailing: AnyView(Button("الكل") { selectedTab = 1 }.font(.subheadline)))
            Card(padding: 12) {
                if todayTasks.isEmpty {
                    EmptyStateView(icon: "sun.max.fill", title: "يومك فاضي",
                                   subtitle: "اكتب فوق أهم حاجة عاوز تعملها النهارده")
                } else {
                    VStack(spacing: 6) {
                        ForEach(todayTasks.prefix(8)) { t in
                            TaskRow(task: t) { editing = t }
                            if t.id != todayTasks.prefix(8).last?.id { Divider() }
                        }
                    }
                }
            }
        }
    }

    private var appointmentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "مواعيد النهارده", icon: "calendar")
            Card(padding: 12) {
                VStack(spacing: 10) {
                    ForEach(todaysAppointments) { a in
                        HStack {
                            Text(DateFormatting.time(a.date))
                                .font(.subheadline.bold())
                                .foregroundStyle(.tint)
                                .frame(width: 80, alignment: .leading)
                            VStack(alignment: .leading) {
                                Text(a.title).font(.subheadline.weight(.medium))
                                if !a.location.isEmpty { Text(a.location).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private var habitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "عادات النهارده", icon: "flame.fill",
                          trailing: AnyView(Button("الكل") { selectedTab = 2 }.font(.subheadline)))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(todaysHabits) { h in
                        HabitBubble(habit: h)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var dietSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "الدايت", icon: "fork.knife",
                          trailing: AnyView(Button("الكل") { selectedTab = 3 }.font(.subheadline)))
            Card(padding: 12) {
                VStack(spacing: 10) {
                    WaterRow(cups: waterToday, target: waterTarget)
                    ForEach(todaysMeals) { m in
                        Divider()
                        MealRow(meal: m, log: mealLogs.first { $0.mealID == m.id && cal.isDateInToday($0.date) })
                    }
                }
            }
        }
    }

    private func toast() {
        Haptics.success()
        withAnimation { savedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { withAnimation { savedToast = false } }
    }
}
