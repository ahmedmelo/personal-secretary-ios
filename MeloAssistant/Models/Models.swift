import Foundation
import SwiftData

// MARK: - Enums (stored as raw strings in SwiftData)

enum TaskStatus: String, CaseIterable, Codable {
    case pending, inProgress, done, cancelled

    var title: String {
        switch self {
        case .pending: return "لسه"
        case .inProgress: return "شغال عليه"
        case .done: return "خلصت"
        case .cancelled: return "اتلغت"
        }
    }

    var icon: String {
        switch self {
        case .pending: return "circle"
        case .inProgress: return "arrow.triangle.2.circlepath.circle.fill"
        case .done: return "checkmark.circle.fill"
        case .cancelled: return "xmark.circle.fill"
        }
    }
}

enum TaskCategory: String, CaseIterable, Codable {
    case work, daily, personal, idea

    var title: String {
        switch self {
        case .work: return "شغل"
        case .daily: return "يومي"
        case .personal: return "شخصي"
        case .idea: return "فكرة"
        }
    }

    var icon: String {
        switch self {
        case .work: return "briefcase.fill"
        case .daily: return "sun.max.fill"
        case .personal: return "person.fill"
        case .idea: return "lightbulb.fill"
        }
    }

    var colorName: String {
        switch self {
        case .work: return "blue"
        case .daily: return "orange"
        case .personal: return "purple"
        case .idea: return "yellow"
        }
    }
}

enum TaskPriority: Int, CaseIterable, Codable {
    case low = 0, normal = 1, high = 2, urgent = 3

    var title: String {
        switch self {
        case .low: return "عادي"
        case .normal: return "متوسط"
        case .high: return "مهم"
        case .urgent: return "عاجل"
        }
    }
}

enum RepeatRule: String, CaseIterable, Codable {
    case none, daily, weekdays, weekly, monthly

    var title: String {
        switch self {
        case .none: return "مرة واحدة"
        case .daily: return "كل يوم"
        case .weekdays: return "أيام الشغل"
        case .weekly: return "كل أسبوع"
        case .monthly: return "كل شهر"
        }
    }
}

// MARK: - Task

@Model
final class TaskItem {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var categoryRaw: String = TaskCategory.daily.rawValue
    var priorityRaw: Int = TaskPriority.normal.rawValue
    var statusRaw: String = TaskStatus.pending.rawValue
    var repeatRaw: String = RepeatRule.none.rawValue
    var project: String = ""
    var dueDate: Date?
    var remindAt: Date?
    var snoozeCount: Int = 0
    var busyCount: Int = 0
    var createdAt: Date = Date()
    var completedAt: Date?
    var lastActionAt: Date?

    init(title: String,
         notes: String = "",
         category: TaskCategory = .daily,
         priority: TaskPriority = .normal,
         repeatRule: RepeatRule = .none,
         project: String = "",
         dueDate: Date? = nil,
         remindAt: Date? = nil) {
        self.id = UUID()
        self.title = title
        self.notes = notes
        self.categoryRaw = category.rawValue
        self.priorityRaw = priority.rawValue
        self.repeatRaw = repeatRule.rawValue
        self.project = project
        self.dueDate = dueDate
        self.remindAt = remindAt
        self.createdAt = Date()
    }

    var category: TaskCategory {
        get { TaskCategory(rawValue: categoryRaw) ?? .daily }
        set { categoryRaw = newValue.rawValue }
    }

    var priority: TaskPriority {
        get { TaskPriority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var status: TaskStatus {
        get { TaskStatus(rawValue: statusRaw) ?? .pending }
        set { statusRaw = newValue.rawValue }
    }

    var repeatRule: RepeatRule {
        get { RepeatRule(rawValue: repeatRaw) ?? .none }
        set { repeatRaw = newValue.rawValue }
    }

    var isOpen: Bool { status == .pending || status == .inProgress }

    var isOverdue: Bool {
        guard isOpen, let due = dueDate else { return false }
        return due < Date()
    }

    /// Marks done; for repeating tasks it rolls over to the next occurrence instead.
    func complete() {
        completedAt = Date()
        lastActionAt = Date()
        if repeatRule == .none {
            status = .done
        } else {
            status = .pending
            snoozeCount = 0
            busyCount = 0
            if let due = dueDate { dueDate = RepeatHelper.next(after: due, rule: repeatRule) }
            if let r = remindAt { remindAt = RepeatHelper.next(after: r, rule: repeatRule) }
        }
    }
}

enum RepeatHelper {
    static func next(after date: Date, rule: RepeatRule) -> Date {
        let cal = Calendar.current
        var next = date
        let now = Date()
        repeat {
            switch rule {
            case .none: return date
            case .daily: next = cal.date(byAdding: .day, value: 1, to: next) ?? next
            case .weekly: next = cal.date(byAdding: .day, value: 7, to: next) ?? next
            case .monthly: next = cal.date(byAdding: .month, value: 1, to: next) ?? next
            case .weekdays:
                next = cal.date(byAdding: .day, value: 1, to: next) ?? next
                // Egypt work week: Friday (6) and Saturday (7) are off
                while [6, 7].contains(cal.component(.weekday, from: next)) {
                    next = cal.date(byAdding: .day, value: 1, to: next) ?? next
                }
            }
        } while next < now
        return next
    }
}

// MARK: - Habit

@Model
final class Habit {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "star.fill"
    var colorHex: String = "#FF8A00"
    var targetPerDay: Int = 1
    var unit: String = ""
    var reminderHour: Int = -1
    var reminderMinute: Int = 0
    var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var createdAt: Date = Date()
    var archived: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog]? = []

    init(name: String, icon: String = "star.fill", colorHex: String = "#FF8A00",
         targetPerDay: Int = 1, unit: String = "") {
        self.id = UUID()
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.targetPerDay = targetPerDay
        self.unit = unit
        self.createdAt = Date()
    }

    var hasReminder: Bool { reminderHour >= 0 }

    func isScheduled(on date: Date) -> Bool {
        weekdays.contains(Calendar.current.component(.weekday, from: date))
    }

    func count(on date: Date) -> Int {
        let cal = Calendar.current
        return (logs ?? []).filter { cal.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.count }
    }

    func isDone(on date: Date) -> Bool { count(on: date) >= max(targetPerDay, 1) }

    /// Consecutive scheduled days completed, ending today (or yesterday if today isn't done yet).
    var currentStreak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: Date())
        if !isDone(on: day) { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var streak = 0
        var guardCount = 0
        while guardCount < 1000 {
            guardCount += 1
            if day < cal.startOfDay(for: createdAt) { break }
            if isScheduled(on: day) {
                if isDone(on: day) { streak += 1 } else { break }
            }
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return streak
    }

    var bestStreak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: createdAt)
        let end = cal.startOfDay(for: Date())
        var best = 0, cur = 0
        while day <= end {
            if isScheduled(on: day) {
                if isDone(on: day) { cur += 1; best = max(best, cur) } else if day < end { cur = 0 }
            }
            day = cal.date(byAdding: .day, value: 1, to: day) ?? end.addingTimeInterval(86400)
        }
        return best
    }

    /// Days in a row this habit was scheduled and missed (excluding today).
    var missedDaysInRow: Int {
        let cal = Calendar.current
        var day = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())) ?? Date()
        var missed = 0
        for _ in 0..<30 {
            if day < cal.startOfDay(for: createdAt) { break }
            if isScheduled(on: day) {
                if isDone(on: day) { break } else { missed += 1 }
            }
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return missed
    }
}

@Model
final class HabitLog {
    var date: Date = Date()
    var count: Int = 1
    var habit: Habit?

    init(date: Date = Date(), count: Int = 1, habit: Habit? = nil) {
        self.date = date
        self.count = count
        self.habit = habit
    }
}

// MARK: - Diet

enum MealStatus: String, CaseIterable, Codable {
    case eaten, skipped, changed

    var title: String {
        switch self {
        case .eaten: return "أكلتها"
        case .skipped: return "فوّتها"
        case .changed: return "غيّرتها"
        }
    }

    var icon: String {
        switch self {
        case .eaten: return "checkmark.circle.fill"
        case .skipped: return "xmark.circle.fill"
        case .changed: return "arrow.left.arrow.right.circle.fill"
        }
    }
}

@Model
final class Meal {
    var id: UUID = UUID()
    var name: String = ""
    var details: String = ""
    var hour: Int = 9
    var minute: Int = 0
    var remind: Bool = true
    var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var order: Int = 0

    init(name: String, details: String = "", hour: Int = 9, minute: Int = 0) {
        self.id = UUID()
        self.name = name
        self.details = details
        self.hour = hour
        self.minute = minute
    }

    var timeText: String { DateFormatting.time(hour: hour, minute: minute) }
}

@Model
final class MealLog {
    var mealID: UUID = UUID()
    var date: Date = Date()
    var statusRaw: String = MealStatus.eaten.rawValue
    var note: String = ""

    init(mealID: UUID, date: Date = Date(), status: MealStatus, note: String = "") {
        self.mealID = mealID
        self.date = date
        self.statusRaw = status.rawValue
        self.note = note
    }

    var status: MealStatus { MealStatus(rawValue: statusRaw) ?? .eaten }
}

@Model
final class WaterLog {
    var date: Date = Date()
    var cups: Int = 1

    init(date: Date = Date(), cups: Int = 1) {
        self.date = date
        self.cups = cups
    }
}

@Model
final class WeightEntry {
    var date: Date = Date()
    var kg: Double = 0

    init(date: Date = Date(), kg: Double) {
        self.date = date
        self.kg = kg
    }
}

// MARK: - Notes

@Model
final class Note {
    var id: UUID = UUID()
    var title: String = ""
    var body: String = ""
    var tag: String = ""
    var pinned: Bool = false
    var isIdea: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(title: String = "", body: String = "", tag: String = "", isIdea: Bool = false) {
        self.id = UUID()
        self.title = title
        self.body = body
        self.tag = tag
        self.isIdea = isIdea
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

// MARK: - Appointments

@Model
final class Appointment {
    var id: UUID = UUID()
    var title: String = ""
    var location: String = ""
    var notes: String = ""
    var date: Date = Date()
    var remindMinutesBefore: Int = 30
    var done: Bool = false

    init(title: String, date: Date, location: String = "", notes: String = "", remindMinutesBefore: Int = 30) {
        self.id = UUID()
        self.title = title
        self.date = date
        self.location = location
        self.notes = notes
        self.remindMinutesBefore = remindMinutesBefore
    }
}

// MARK: - Activity log (for stats & suggestions)

@Model
final class ActivityEvent {
    var date: Date = Date()
    var kind: String = ""      // done, snooze, busy, working, habit, meal
    var refTitle: String = ""
    var hour: Int = 0

    init(kind: String, refTitle: String, date: Date = Date()) {
        self.kind = kind
        self.refTitle = refTitle
        self.date = date
        self.hour = Calendar.current.component(.hour, from: date)
    }
}

// MARK: - Container

enum AppStore {
    static let schema = Schema([
        TaskItem.self, Habit.self, HabitLog.self, Meal.self, MealLog.self,
        WaterLog.self, WeightEntry.self, Note.self, Appointment.self, ActivityEvent.self
    ])

    static let container: ModelContainer = {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
}
