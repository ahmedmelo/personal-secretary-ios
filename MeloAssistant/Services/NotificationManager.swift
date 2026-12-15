import Foundation
import SwiftData
import UserNotifications

enum NotifCategory {
    static let task = "TASK"
    static let taskFollow = "TASK_FOLLOW"
    static let habit = "HABIT"
    static let meal = "MEAL"
    static let appointment = "APPT"
    static let summary = "SUMMARY"
    static let renewal = "RENEWAL"
}

enum NotifAction {
    static let done = "DONE"
    static let working = "WORKING"
    static let snooze10 = "SNOOZE10"
    static let snooze60 = "SNOOZE60"
    static let tomorrow = "TOMORROW"
    static let busy = "BUSY"
    static let notDone = "NOT_DONE"
    static let habitDone = "HABIT_DONE"
    static let habitSnooze = "HABIT_SNOOZE"
    static let habitSkip = "HABIT_SKIP"
    static let ate = "ATE"
    static let skipped = "SKIPPED"
    static let changed = "CHANGED"
    static let ok = "OK"
    static let renewTomorrow = "RENEW_TOMORROW"
}

@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    private let center = UNUserNotificationCenter.current()
    private let maxPending = 60

    /// Set when the user taps a notification, so the UI can jump to the right tab.
    var onOpenTab: ((Int) -> Void)?

    func setup() {
        center.delegate = self
        registerCategories()
    }

    func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    private func registerCategories() {
        func a(_ id: String, _ title: String, _ icon: String, destructive: Bool = false, foreground: Bool = false) -> UNNotificationAction {
            var opts: UNNotificationActionOptions = []
            if destructive { opts.insert(.destructive) }
            if foreground { opts.insert(.foreground) }
            return UNNotificationAction(identifier: id, title: title, options: opts,
                                        icon: UNNotificationActionIcon(systemImageName: icon))
        }

        let task = UNNotificationCategory(identifier: NotifCategory.task, actions: [
            a(NotifAction.done, "✅ عملته خلاص", "checkmark.circle"),
            a(NotifAction.working, "🔄 فاكر وبعمله دلوقتي", "arrow.triangle.2.circlepath"),
            a(NotifAction.snooze10, "⏰ حاضر، فكرني بعد 10 دقايق", "clock"),
            a(NotifAction.snooze60, "⏳ فكرني بعد ساعة", "hourglass"),
            a(NotifAction.busy, "🙅 مش فاضي دلوقتي", "hand.raised"),
            a(NotifAction.tomorrow, "📅 خليها لبكرة", "calendar")
        ], intentIdentifiers: [], options: [.customDismissAction])

        let follow = UNNotificationCategory(identifier: NotifCategory.taskFollow, actions: [
            a(NotifAction.done, "✅ خلصت", "checkmark.circle"),
            a(NotifAction.working, "🔄 لسه شغال", "arrow.triangle.2.circlepath"),
            a(NotifAction.notDone, "↩️ موقفة، فكرني تاني", "arrow.uturn.backward"),
            a(NotifAction.tomorrow, "📅 خليها لبكرة", "calendar")
        ], intentIdentifiers: [], options: [])

        let habit = UNNotificationCategory(identifier: NotifCategory.habit, actions: [
            a(NotifAction.habitDone, "✅ عملتها", "checkmark.circle"),
            a(NotifAction.habitSnooze, "⏰ بعد نص ساعة", "clock"),
            a(NotifAction.habitSkip, "⏭️ مش النهارده", "forward", destructive: true)
        ], intentIdentifiers: [], options: [])

        let meal = UNNotificationCategory(identifier: NotifCategory.meal, actions: [
            a(NotifAction.ate, "✅ أكلتها", "checkmark.circle"),
            a(NotifAction.changed, "🔁 أكلت حاجة تانية", "arrow.left.arrow.right"),
            a(NotifAction.skipped, "❌ فوّتها", "xmark.circle", destructive: true)
        ], intentIdentifiers: [], options: [])

        let appt = UNNotificationCategory(identifier: NotifCategory.appointment, actions: [
            a(NotifAction.ok, "👍 تمام، فاكر", "hand.thumbsup"),
            a(NotifAction.snooze10, "⏰ فكرني بعد 10 دقايق", "clock")
        ], intentIdentifiers: [], options: [])

        let summary = UNNotificationCategory(identifier: NotifCategory.summary, actions: [],
                                             intentIdentifiers: [], options: [])

        let renewal = UNNotificationCategory(identifier: NotifCategory.renewal, actions: [
            a(NotifAction.renewTomorrow, "فكرني بكرة", "clock")
        ], intentIdentifiers: [], options: [])

        center.setNotificationCategories([task, follow, habit, meal, appt, summary, renewal])
    }

    // MARK: - Scheduling

    /// Rebuilds every pending notification from the current data. Cheap enough to call often.
    func rescheduleAll() {
        let context = AppStore.container.mainContext
        center.removeAllPendingNotificationRequests()
        var requests: [UNNotificationRequest] = []
        let now = Date()
        let cal = Calendar.current
        let d = UserDefaults.standard

        // 1. Renewal (most important: if it expires the app won't open)
        if d.bool(forKey: SettingsKey.renewalEnabled), let expiry = SigningInfo.expiry {
            let dayBefore = cal.date(byAdding: .day, value: -1, to: expiry) ?? expiry
            var c1 = cal.dateComponents([.year, .month, .day], from: dayBefore)
            c1.hour = 20; c1.minute = 0
            if let t = cal.date(from: c1), t > now {
                requests.append(oneOff(id: "renewal-1", title: "🔑 بكرة ميعاد تجديد التطبيق",
                                       body: "وصّل الموبايل بالكمبيوتر وافتح Sideloadly وجدد مساعد ميلو. بياناتك مش هتتمسح.",
                                       category: NotifCategory.renewal, at: t))
            }
            let sameDay = expiry.addingTimeInterval(-3 * 3600)
            if sameDay > now {
                requests.append(oneOff(id: "renewal-2", title: "⚠️ التطبيق هيقف النهارده",
                                       body: "جدده دلوقتي من Sideloadly عشان ميقفش. التوقيع بينتهي \(DateFormatting.time(expiry)).",
                                       category: NotifCategory.renewal, at: sameDay))
            }
        }

        // 2. Tasks
        let tasks = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? [])
            .filter { $0.isOpen && ($0.remindAt ?? .distantPast) > now }
            .sorted { ($0.remindAt ?? now) < ($1.remindAt ?? now) }
        for t in tasks.prefix(30) {
            requests.append(taskRequest(t, at: t.remindAt!, followUp: t.status == .inProgress))
        }

        // 3. Appointments
        let appts = ((try? context.fetch(FetchDescriptor<Appointment>())) ?? [])
            .filter { !$0.done }
        for ap in appts {
            let at = ap.date.addingTimeInterval(TimeInterval(-ap.remindMinutesBefore * 60))
            guard at > now else { continue }
            var body = "الساعة \(DateFormatting.time(ap.date))"
            if !ap.location.isEmpty { body += " في \(ap.location)" }
            requests.append(oneOff(id: "appt-\(ap.id.uuidString)", title: "📍 \(ap.title)", body: body,
                                   category: NotifCategory.appointment, at: at,
                                   info: ["kind": "appt", "id": ap.id.uuidString]))
        }

        // 4. Habits (repeating)
        let habits = ((try? context.fetch(FetchDescriptor<Habit>())) ?? []).filter { !$0.archived && $0.hasReminder }
        for h in habits {
            let body = h.targetPerDay > 1 ? "الهدف: \(h.targetPerDay) \(h.unit)" : "يلا نحافظ على السلسلة 🔥 \(h.currentStreak) يوم"
            requests.append(contentsOf: repeating(idPrefix: "habit-\(h.id.uuidString)", title: "🔁 \(h.name)", body: body,
                                                  category: NotifCategory.habit, hour: h.reminderHour, minute: h.reminderMinute,
                                                  weekdays: h.weekdays, info: ["kind": "habit", "id": h.id.uuidString]))
        }

        // 5. Meals (repeating)
        let meals = ((try? context.fetch(FetchDescriptor<Meal>())) ?? []).filter { $0.remind }
        for m in meals {
            requests.append(contentsOf: repeating(idPrefix: "meal-\(m.id.uuidString)", title: "🍽️ ميعاد \(m.name)",
                                                  body: m.details.isEmpty ? "التزم بالخطة النهارده 💪" : m.details,
                                                  category: NotifCategory.meal, hour: m.hour, minute: m.minute,
                                                  weekdays: m.weekdays, info: ["kind": "meal", "id": m.id.uuidString]))
        }

        // 6. Daily summaries for the next days
        let snapshot = UserSnapshot.build(context)
        for offset in 0..<5 {
            guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)) else { continue }

            if d.bool(forKey: SettingsKey.morningEnabled),
               let t = time(on: day, h: d.integer(forKey: SettingsKey.morningHour), m: d.integer(forKey: SettingsKey.morningMinute)), t > now {
                requests.append(oneOff(id: "morning-\(offset)", title: "☀️ \(DateFormatting.greeting()) يا \(userName)",
                                       body: morningBody(for: day, context: context),
                                       category: NotifCategory.summary, at: t, info: ["kind": "summary", "tab": "0"]))
            }

            if d.bool(forKey: SettingsKey.suggestionEnabled),
               let t = time(on: day, h: d.integer(forKey: SettingsKey.suggestionHour), m: d.integer(forKey: SettingsKey.suggestionMinute)), t > now {
                let s = SuggestionEngine.daily(for: day, snapshot: offset == 0 ? snapshot : nil)
                requests.append(oneOff(id: "suggest-\(offset)", title: "💡 اقتراح النهارده: \(s.title)", body: s.body,
                                       category: NotifCategory.summary, at: t, info: ["kind": "summary", "tab": "0"]))
            }

            if d.bool(forKey: SettingsKey.eveningEnabled),
               let t = time(on: day, h: d.integer(forKey: SettingsKey.eveningHour), m: d.integer(forKey: SettingsKey.eveningMinute)), t > now {
                let body = offset == 0 ? eveningBody(snapshot) : "افتح التطبيق وشوف إيه اللي ناقصك النهارده، وجهّز مهام بكرة."
                requests.append(oneOff(id: "evening-\(offset)", title: "🌙 إيه اللي ناقصك النهارده؟", body: body,
                                       category: NotifCategory.summary, at: t, info: ["kind": "summary", "tab": "0"]))
            }
        }

        for r in requests.prefix(maxPending) {
            center.add(r) { _ in }
        }
        updateBadge(context)
    }

    private var userName: String {
        UserDefaults.standard.string(forKey: SettingsKey.userName) ?? "ميلو"
    }

    private func time(on day: Date, h: Int, m: Int) -> Date? {
        Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: day)
    }

    private func morningBody(for day: Date, context: ModelContext) -> String {
        let cal = Calendar.current
        let tasks = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? []).filter { t in
            guard t.isOpen else { return false }
            if let due = t.dueDate ?? t.remindAt { return cal.isDate(due, inSameDayAs: day) || (cal.isDateInToday(day) && due < day) }
            return false
        }
        let appts = ((try? context.fetch(FetchDescriptor<Appointment>())) ?? []).filter { cal.isDate($0.date, inSameDayAs: day) && !$0.done }
        var parts: [String] = []
        if !tasks.isEmpty {
            let top = tasks.sorted { $0.priorityRaw > $1.priorityRaw }.prefix(3).map { "• \($0.title)" }.joined(separator: "\n")
            parts.append("عندك \(tasks.count) مهام:\n\(top)")
        }
        if !appts.isEmpty { parts.append("📍 \(appts.count) مواعيد") }
        if parts.isEmpty { return "يومك فاضي لحد دلوقتي. افتح التطبيق وحط أهم 3 حاجات عاوز تعملهم النهارده." }
        return parts.joined(separator: "\n")
    }

    private func eveningBody(_ s: UserSnapshot) -> String {
        var parts: [String] = []
        let tasksLeft = Array(Set(s.todayOpenTasks + s.overdueTasks))
        if !tasksLeft.isEmpty { parts.append("📝 \(tasksLeft.count) مهام: \(tasksLeft.prefix(3).joined(separator: "، "))") }
        if !s.habitsLeftToday.isEmpty { parts.append("🔁 عادات: \(s.habitsLeftToday.prefix(3).joined(separator: "، "))") }
        if s.waterToday < s.waterTarget { parts.append("💧 مية: \(s.waterToday)/\(s.waterTarget)") }
        if parts.isEmpty { return "برافو! مفيش حاجة ناقصة النهارده 🎉 جهّز مهام بكرة." }
        return parts.joined(separator: "\n")
    }

    // MARK: Builders

    private func taskRequest(_ t: TaskItem, at date: Date, followUp: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let icon = t.priority == .urgent ? "🚨" : (t.category == .work ? "💼" : "📌")
        if followUp {
            content.title = "🔄 \(t.title)"
            content.body = "خلصت ولا لسه شغال عليها؟"
            content.categoryIdentifier = NotifCategory.taskFollow
        } else {
            content.title = "\(icon) \(t.title)"
            var body = t.notes.isEmpty ? "ميعادها دلوقتي" : t.notes
            let delays = t.snoozeCount + t.busyCount
            if delays >= 3 {
                body = "⚠️ أجّلتها \(delays) مرات. قسّمها لخطوة صغيرة أو قرر تلغيها.\n" + body
            }
            content.body = body
            content.categoryIdentifier = NotifCategory.task
        }
        content.sound = .default
        content.userInfo = ["kind": "task", "id": t.id.uuidString]
        content.threadIdentifier = "tasks"
        if t.priority == .urgent { content.relevanceScore = 1 }
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: "task-\(t.id.uuidString)", content: content, trigger: trigger)
    }

    private func oneOff(id: String, title: String, body: String, category: String, at date: Date,
                        info: [String: String] = [:]) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = info
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNNotificationRequest(identifier: id, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }

    private func repeating(idPrefix: String, title: String, body: String, category: String,
                           hour: Int, minute: Int, weekdays: [Int], info: [String: String]) -> [UNNotificationRequest] {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = info
        if Set(weekdays).count == 7 || weekdays.isEmpty {
            var c = DateComponents(); c.hour = hour; c.minute = minute
            return [UNNotificationRequest(identifier: idPrefix, content: content,
                                          trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: true))]
        }
        return weekdays.map { wd in
            var c = DateComponents(); c.hour = hour; c.minute = minute; c.weekday = wd
            return UNNotificationRequest(identifier: "\(idPrefix)-\(wd)", content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: true))
        }
    }

    private func scheduleQuick(id: String, title: String, body: String, category: String, after seconds: TimeInterval,
                               info: [String: String]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = info
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 5), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
    }

    func updateBadge(_ context: ModelContext) {
        let overdue = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? []).filter { $0.isOverdue }.count
        center.setBadgeCount(overdue) { _ in }
    }

    // MARK: - Actions (shared by notifications and in-app buttons)

    func handleTaskAction(_ action: String, task t: TaskItem) {
        let context = AppStore.container.mainContext
        let d = UserDefaults.standard
        let now = Date()
        t.lastActionAt = now
        switch action {
        case NotifAction.done:
            t.complete()
            context.insert(ActivityEvent(kind: "done", refTitle: t.title))
        case NotifAction.working:
            t.status = .inProgress
            let mins = max(d.integer(forKey: SettingsKey.followUpMinutes), 5)
            t.remindAt = now.addingTimeInterval(TimeInterval(mins * 60))
            context.insert(ActivityEvent(kind: "working", refTitle: t.title))
        case NotifAction.snooze10:
            t.snoozeCount += 1
            t.remindAt = now.addingTimeInterval(600)
            context.insert(ActivityEvent(kind: "snooze", refTitle: t.title))
        case NotifAction.snooze60:
            t.snoozeCount += 1
            t.remindAt = now.addingTimeInterval(3600)
            context.insert(ActivityEvent(kind: "snooze", refTitle: t.title))
        case NotifAction.busy:
            t.busyCount += 1
            let mins = max(d.integer(forKey: SettingsKey.busySnoozeMinutes), 10)
            t.remindAt = now.addingTimeInterval(TimeInterval(mins * 60))
            context.insert(ActivityEvent(kind: "busy", refTitle: t.title))
        case NotifAction.notDone:
            t.status = .pending
            t.snoozeCount += 1
            t.remindAt = now.addingTimeInterval(1800)
        case NotifAction.tomorrow:
            t.snoozeCount += 1
            let cal = Calendar.current
            let base = t.remindAt ?? now
            let h = cal.component(.hour, from: base), m = cal.component(.minute, from: base)
            let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
            t.remindAt = cal.date(bySettingHour: max(h, 8), minute: m, second: 0, of: tomorrow)
            if let due = t.dueDate, due < (t.remindAt ?? now) { t.dueDate = t.remindAt }
            context.insert(ActivityEvent(kind: "snooze", refTitle: t.title))
        default:
            break
        }
        try? context.save()
        rescheduleAll()
    }

    func logHabit(_ h: Habit, count: Int = 1) {
        let context = AppStore.container.mainContext
        let log = HabitLog(date: Date(), count: count, habit: h)
        context.insert(log)
        if h.logs == nil { h.logs = [] }
        h.logs?.append(log)
        context.insert(ActivityEvent(kind: "habit", refTitle: h.name))
        try? context.save()
    }

    func logMeal(_ m: Meal, status: MealStatus) {
        let context = AppStore.container.mainContext
        let cal = Calendar.current
        let existing = ((try? context.fetch(FetchDescriptor<MealLog>())) ?? [])
            .filter { $0.mealID == m.id && cal.isDateInToday($0.date) }
        existing.forEach { context.delete($0) }
        context.insert(MealLog(mealID: m.id, status: status))
        context.insert(ActivityEvent(kind: "meal", refTitle: m.name))
        try? context.save()
    }

    private func handle(response: UNNotificationResponse) {
        let info = response.notification.request.content.userInfo
        let kind = info["kind"] as? String ?? ""
        let idString = info["id"] as? String ?? ""
        let action = response.actionIdentifier
        let context = AppStore.container.mainContext
        let content = response.notification.request.content

        if action == UNNotificationDefaultActionIdentifier {
            switch kind {
            case "task": onOpenTab?(1)
            case "habit": onOpenTab?(2)
            case "meal": onOpenTab?(3)
            default: onOpenTab?(0)
            }
            return
        }

        switch kind {
        case "task":
            guard let id = UUID(uuidString: idString),
                  let t = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? []).first(where: { $0.id == id }) else { return }
            if action == UNNotificationDismissActionIdentifier {
                // Dismissed without answering: nudge again in 15 minutes.
                t.remindAt = Date().addingTimeInterval(900)
                try? context.save()
                rescheduleAll()
            } else {
                handleTaskAction(action, task: t)
            }
        case "habit":
            guard let id = UUID(uuidString: idString),
                  let h = ((try? context.fetch(FetchDescriptor<Habit>())) ?? []).first(where: { $0.id == id }) else { return }
            switch action {
            case NotifAction.habitDone: logHabit(h, count: max(h.targetPerDay, 1))
            case NotifAction.habitSnooze:
                scheduleQuick(id: "habit-snooze-\(idString)", title: content.title, body: content.body,
                              category: NotifCategory.habit, after: 1800, info: ["kind": "habit", "id": idString])
            default: break
            }
        case "meal":
            guard let id = UUID(uuidString: idString),
                  let m = ((try? context.fetch(FetchDescriptor<Meal>())) ?? []).first(where: { $0.id == id }) else { return }
            switch action {
            case NotifAction.ate: logMeal(m, status: .eaten)
            case NotifAction.skipped: logMeal(m, status: .skipped)
            case NotifAction.changed: logMeal(m, status: .changed)
            default: break
            }
        case "appt":
            if action == NotifAction.snooze10 {
                scheduleQuick(id: "appt-snooze-\(idString)", title: content.title, body: content.body,
                              category: NotifCategory.appointment, after: 600, info: ["kind": "appt", "id": idString])
            }
        default:
            if action == NotifAction.renewTomorrow {
                scheduleQuick(id: "renewal-snooze", title: content.title, body: content.body,
                              category: NotifCategory.renewal, after: 86400, info: [:])
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in
            NotificationManager.shared.handle(response: response)
            completionHandler()
        }
    }
}
