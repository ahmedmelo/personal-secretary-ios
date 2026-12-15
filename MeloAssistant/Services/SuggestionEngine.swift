import Foundation
import SwiftData

enum SuggestionArea: String, CaseIterable {
    case work, marketing, productivity, health, habits, diet, growth

    var title: String {
        switch self {
        case .work: return "البرمجة والشغل"
        case .marketing: return "التسويق وقيادة التيم"
        case .productivity: return "الإنتاجية"
        case .health: return "الصحة"
        case .habits: return "العادات"
        case .diet: return "الأكل والدايت"
        case .growth: return "التطوير الشخصي"
        }
    }

    var icon: String {
        switch self {
        case .work: return "chevron.left.forwardslash.chevron.right"
        case .marketing: return "megaphone.fill"
        case .productivity: return "bolt.fill"
        case .health: return "heart.fill"
        case .habits: return "repeat"
        case .diet: return "fork.knife"
        case .growth: return "leaf.fill"
        }
    }

    var colorName: String {
        switch self {
        case .work: return "blue"
        case .marketing: return "pink"
        case .productivity: return "orange"
        case .health: return "red"
        case .habits: return "green"
        case .diet: return "teal"
        case .growth: return "purple"
        }
    }
}

struct Suggestion: Identifiable, Hashable {
    let id = UUID()
    let area: SuggestionArea
    let title: String
    let body: String
    var isPersonal: Bool = false   // generated from the user's own data
}

/// A light snapshot of the user's data, so the rules don't depend on SwiftData directly.
struct UserSnapshot {
    var openTasks: Int = 0
    var overdueTasks: [String] = []
    var todayOpenTasks: [String] = []
    var mostSnoozed: (title: String, count: Int)?
    var doneLast7: Int = 0
    var createdLast7: Int = 0
    var bestHour: Int?
    var brokenHabits: [(name: String, days: Int)] = []
    var bestStreak: (name: String, days: Int)?
    var habitsLeftToday: [String] = []
    var mealsLeftToday: [String] = []
    var waterToday: Int = 0
    var waterTarget: Int = 8
    var daysSinceLastNote: Int?
    var workOpen: Int = 0
    var urgentOpen: Int = 0
    var appointmentsToday: [String] = []

    @MainActor
    static func build(_ context: ModelContext) -> UserSnapshot {
        var s = UserSnapshot()
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        let weekAgo = cal.date(byAdding: .day, value: -7, to: now) ?? now

        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let open = tasks.filter { $0.isOpen }
        s.openTasks = open.count
        s.overdueTasks = open.filter { $0.isOverdue }.map { $0.title }
        s.todayOpenTasks = open.filter { t in
            guard let d = t.dueDate ?? t.remindAt else { return false }
            return cal.isDateInToday(d)
        }.map { $0.title }
        if let m = open.max(by: { ($0.snoozeCount + $0.busyCount) < ($1.snoozeCount + $1.busyCount) }),
           m.snoozeCount + m.busyCount >= 3 {
            s.mostSnoozed = (m.title, m.snoozeCount + m.busyCount)
        }
        s.doneLast7 = tasks.filter { ($0.completedAt ?? .distantPast) > weekAgo }.count
        s.createdLast7 = tasks.filter { $0.createdAt > weekAgo }.count
        s.workOpen = open.filter { $0.category == .work }.count
        s.urgentOpen = open.filter { $0.priority == .urgent }.count

        let events = (try? context.fetch(FetchDescriptor<ActivityEvent>())) ?? []
        let doneEvents = events.filter { $0.kind == "done" && $0.date > cal.date(byAdding: .day, value: -30, to: now)! }
        if doneEvents.count >= 5 {
            var byHour: [Int: Int] = [:]
            for e in doneEvents { byHour[e.hour, default: 0] += 1 }
            s.bestHour = byHour.max(by: { $0.value < $1.value })?.key
        }

        let habits = ((try? context.fetch(FetchDescriptor<Habit>())) ?? []).filter { !$0.archived }
        s.brokenHabits = habits.map { ($0.name, $0.missedDaysInRow) }.filter { $0.1 >= 2 }
        if let b = habits.map({ ($0.name, $0.currentStreak) }).max(by: { $0.1 < $1.1 }), b.1 >= 3 {
            s.bestStreak = b
        }
        s.habitsLeftToday = habits.filter { $0.isScheduled(on: now) && !$0.isDone(on: now) }.map { $0.name }

        let meals = (try? context.fetch(FetchDescriptor<Meal>())) ?? []
        let mealLogs = (try? context.fetch(FetchDescriptor<MealLog>())) ?? []
        let todayLogs = Set(mealLogs.filter { cal.isDate($0.date, inSameDayAs: now) }.map { $0.mealID })
        let weekday = cal.component(.weekday, from: now)
        let nowMinutes = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        s.mealsLeftToday = meals.filter { m in
            m.weekdays.contains(weekday) && !todayLogs.contains(m.id) && (m.hour * 60 + m.minute) <= nowMinutes
        }.map { $0.name }

        let water = (try? context.fetch(FetchDescriptor<WaterLog>())) ?? []
        s.waterToday = water.filter { $0.date >= today }.reduce(0) { $0 + $1.cups }
        s.waterTarget = max(UserDefaults.standard.integer(forKey: SettingsKey.waterTarget), 1)

        let notes = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        if let last = notes.map({ $0.updatedAt }).max() {
            s.daysSinceLastNote = cal.dateComponents([.day], from: last, to: now).day
        }

        let appts = (try? context.fetch(FetchDescriptor<Appointment>())) ?? []
        s.appointmentsToday = appts.filter { cal.isDateInToday($0.date) && !$0.done }.map { $0.title }
        return s
    }
}

enum SuggestionEngine {

    // MARK: Personal, rule-based suggestions from the user's own data

    static func personal(_ s: UserSnapshot) -> [Suggestion] {
        var out: [Suggestion] = []

        if let m = s.mostSnoozed {
            out.append(Suggestion(area: .productivity,
                                  title: "\"\(m.title)\" اتأجلت \(m.count) مرات",
                                  body: "غالباً المهمة كبيرة أو مش واضحة. قسّمها لخطوة أولى صغيرة تاخد 10 دقايق بس، أو قرر تلغيها لو مبقتش مهمة.",
                                  isPersonal: true))
        }
        if s.overdueTasks.count >= 3 {
            out.append(Suggestion(area: .productivity,
                                  title: "عندك \(s.overdueTasks.count) مهام متأخرة",
                                  body: "خصص نص ساعة النهارده \"لتنضيف المتأخر\": اعمل أسهل اتنين، وأجّل الباقي بتاريخ واقعي.",
                                  isPersonal: true))
        } else if let first = s.overdueTasks.first {
            out.append(Suggestion(area: .productivity,
                                  title: "\"\(first)\" لسه متأخرة",
                                  body: "ابدأ بيها قبل أي حاجة جديدة النهارده، حتى لو 15 دقيقة.",
                                  isPersonal: true))
        }
        if let h = s.bestHour {
            out.append(Suggestion(area: .productivity,
                                  title: "أحسن وقت بتنجز فيه: \(DateFormatting.time(hour: h, minute: 0))",
                                  body: "حط أصعب مهمة في اليوم في الساعة دي، وقفّل الإشعارات خلالها.",
                                  isPersonal: true))
        }
        for b in s.brokenHabits.prefix(2) {
            out.append(Suggestion(area: .habits,
                                  title: "\"\(b.name)\" وقفت بقالها \(b.days) أيام",
                                  body: "ارجعلها بنسخة صغيرة جداً النهارده (دقيقتين بس). المهم ترجع السلسلة، مش الكمية.",
                                  isPersonal: true))
        }
        if let b = s.bestStreak {
            out.append(Suggestion(area: .habits,
                                  title: "\(b.days) يوم ورا بعض في \"\(b.name)\" 🔥",
                                  body: "ممتاز. اربط بيها عادة جديدة صغيرة بعدها مباشرة (Habit stacking).",
                                  isPersonal: true))
        }
        if s.createdLast7 > 0 && s.doneLast7 * 2 < s.createdLast7 {
            out.append(Suggestion(area: .productivity,
                                  title: "بتضيف مهام أكتر من اللي بتخلصه",
                                  body: "الأسبوع ده ضفت \(s.createdLast7) وخلصت \(s.doneLast7). جرّب قاعدة: متضيفش مهمة جديدة للنهارده قبل ما تخلص 3.",
                                  isPersonal: true))
        }
        if s.urgentOpen >= 4 {
            out.append(Suggestion(area: .work,
                                  title: "\(s.urgentOpen) مهام عاجلة في نفس الوقت",
                                  body: "لو كله عاجل يبقى مفيش حاجة عاجلة. اختار واحدة بس عاجلة فعلاً، وفوّض أو أجّل الباقي.",
                                  isPersonal: true))
        }
        if s.workOpen >= 8 {
            out.append(Suggestion(area: .marketing,
                                  title: "مهام الشغل كتير (\(s.workOpen))",
                                  body: "كتيم ليدر، شوف مين في التيم يقدر ياخد مهمتين منهم. التفويض جزء من شغلك مش هروب منه.",
                                  isPersonal: true))
        }
        if s.waterToday < s.waterTarget / 2 && Calendar.current.component(.hour, from: Date()) >= 14 {
            out.append(Suggestion(area: .health,
                                  title: "شربت \(s.waterToday) من \(s.waterTarget) كوبايات بس",
                                  body: "حط كوباية مية جنبك دلوقتي واشربها قبل ما تكمل الشغل.",
                                  isPersonal: true))
        }
        if let d = s.daysSinceLastNote, d >= 5 {
            out.append(Suggestion(area: .growth,
                                  title: "بقالك \(d) أيام مكتبتش في المفكرة",
                                  body: "اكتب 3 سطور: إيه اللي اتعلمته الأسبوع ده؟ وإيه فكرة جديدة نفسك تجربها؟",
                                  isPersonal: true))
        }
        return out
    }

    // MARK: Daily pick

    /// One suggestion for a given day: personal first (if any), else from the library, deterministic per day.
    static func daily(for date: Date, snapshot: UserSnapshot?) -> Suggestion {
        if let s = snapshot {
            let p = personal(s)
            if !p.isEmpty && Calendar.current.isDateInToday(date) {
                return p[seed(date) % p.count]
            }
        }
        let lib = library
        return lib[seed(date) % lib.count]
    }

    static func seed(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let v = (c.year ?? 0) * 372 + (c.month ?? 0) * 31 + (c.day ?? 0)
        return abs(v &* 2654435761) % 100_003
    }

    static func randomFromLibrary(area: SuggestionArea? = nil) -> Suggestion {
        let pool = area == nil ? library : library.filter { $0.area == area! }
        return pool.randomElement() ?? library[0]
    }

    // MARK: Library

    static let library: [Suggestion] = [
        // Work / programming
        S(.work, "قاعدة الـ 2 ساعة عميقة", "احجز ساعتين من غير ميتنجز ولا شات للكود الصعب. اعتبرها ميتنج مع نفسك ومتلغيهاش."),
        S(.work, "اكتب الخطة قبل الكود", "قبل أي فيتشر، اكتب 5 سطور: المشكلة، الحل، الحالات الصعبة، إزاي هتختبره. هيوفر عليك ساعات."),
        S(.work, "نضّف حاجة صغيرة كل يوم", "Refactor لدالة واحدة أو تسمية متغيرات في ملف واحد. التحسين الصغير اليومي بيفرق جداً بعد شهر."),
        S(.work, "اتعلم اختصار جديد", "اختار اختصار كيبورد واحد في الـ IDE واستخدمه طول اليوم لحد ما يبقى تلقائي."),
        S(.work, "سجّل المشاكل اللي حليتها", "اعمل نوت فيه كل bug صعب حليته وإزاي. هيبقى مرجعك ومصدر بوستات ومحتوى."),
        S(.work, "مراجعة كود بعين جديدة", "راجع كود كتبته من أسبوع. هتلاقي حاجات تتحسن بسهولة دلوقتي."),
        S(.work, "أتمتة حاجة بتكررها", "فكر في مهمة بتعملها يدوي أكتر من مرة في الأسبوع واكتب لها script صغير."),
        S(.work, "اقفل التابات", "قبل ما تبدأ مهمة جديدة اقفل كل التابات والملفات اللي مالهاش علاقة بيها."),
        S(.work, "تعلم 20 دقيقة", "خصص 20 دقيقة النهارده تقرأ عن تقنية جديدة في مجالك أو توثيق مكتبة بتستخدمها."),

        // Marketing / team lead
        S(.marketing, "One-on-one قصير", "اعمل 10 دقايق مع حد من التيم واسأله: إيه اللي معطلك؟ وإزاي أساعدك؟"),
        S(.marketing, "اشكر حد قدام التيم", "التقدير العلني لمجهود محدد بيرفع الحماس أكتر من أي مكافأة."),
        S(.marketing, "راجع أرقام حملة واحدة", "اختار حملة شغالة وشوف أهم رقم فيها (التكلفة لكل عميل أو التحويل). قرار واحد مبني على الرقم أحسن من عشرة بالإحساس."),
        S(.marketing, "اختبار A/B صغير", "غيّر عنصر واحد بس (عنوان، صورة، زرار) في إعلان أو صفحة، وقارن بعد أسبوع."),
        S(.marketing, "فوّض مهمة النهارده", "اختار مهمة بتعملها بنفسك وحد من التيم يقدر يعملها بنسبة 80%، وسلّمها له بشرح واضح."),
        S(.marketing, "اجتماع أقصر", "خلي الميتنج الجاي 15 دقيقة بأجندة مكتوبة وقرار في الآخر. الوقت أغلى حاجة عند التيم."),
        S(.marketing, "اكتب فكرة محتوى", "دوّن 3 أفكار بوستات أو حملات من مشاكل العملاء اللي سمعتها الأسبوع ده."),
        S(.marketing, "ادرس منافس", "خصص 15 دقيقة تشوف آخر حملات منافس واحد. إيه اللي عاجبك؟ وإيه اللي تقدر تعمله أحسن؟"),
        S(.marketing, "أهداف واضحة للتيم", "اتأكد إن كل فرد في التيم عارف أهم هدف واحد ليه الأسبوع ده، ومكتوب."),
        S(.marketing, "اسمع العميل", "اقرأ 10 تعليقات أو رسائل من العملاء بنفسك. أفضل الأفكار التسويقية بتيجي من هناك."),

        // Productivity
        S(.productivity, "أهم 3 حاجات", "الصبح اختار 3 مهام بس لو خلصتهم يبقى يومك ناجح. ابدأ بالأصعب."),
        S(.productivity, "قاعدة الدقيقتين", "أي حاجة بتاخد أقل من دقيقتين اعملها فوراً بدل ما تكتبها."),
        S(.productivity, "Pomodoro", "اشتغل 25 دقيقة تركيز كامل وبعدها 5 دقايق راحة. جرّب 4 دورات النهارده من شاشة التركيز."),
        S(.productivity, "اكل الضفدعة", "أكتر مهمة تقيلة ومأجلها، اعملها أول حاجة قبل ما تفتح الإيميل أو السوشيال."),
        S(.productivity, "جمّع المهام المتشابهة", "رد على كل الرسايل مرة واحدة، والمكالمات مرة واحدة. التنقل بين أنواع الشغل بيستهلك تركيزك."),
        S(.productivity, "قول لأ", "قبل ما توافق على أي طلب جديد، اسأل: ده هيقربني من أهدافي ولا هيبعدني؟"),
        S(.productivity, "خطط بكرة النهارده", "قبل ما تنام بـ 5 دقايق، حط مهام بكرة في التطبيق. هتصحى عارف هتبدأ بإيه."),
        S(.productivity, "الموبايل بعيد", "وانت بتشتغل على حاجة مهمة، حط الموبايل في أوضة تانية أو شغّل وضع التركيز."),
        S(.productivity, "مراجعة أسبوعية", "يوم الخميس خصص 20 دقيقة: إيه اللي اتعمل؟ إيه اللي اتأجل وليه؟ إيه أهم 3 حاجات الأسبوع الجاي؟"),

        // Health
        S(.health, "قوم اتحرك", "كل ساعة قعدة قوم 3 دقايق. اتمشى أو اعمل إطالة بسيطة."),
        S(.health, "قاعدة 20-20-20", "كل 20 دقيقة قدام الشاشة، بص على حاجة بعيدة 20 قدم لمدة 20 ثانية. عينك هتشكرك."),
        S(.health, "مشي بعد الأكل", "10 دقايق مشي بعد الغدا بيحسن الهضم ومستوى السكر والتركيز."),
        S(.health, "نوم ثابت", "حاول تنام وتصحى في نفس المعاد حتى في الإجازة. ده أهم من عدد الساعات."),
        S(.health, "شاشة أقل قبل النوم", "آخر 30 دقيقة قبل النوم من غير موبايل. اقرأ أو اكتب في المفكرة."),
        S(.health, "تنفس", "لما تحس بضغط: شهيق 4 ثواني، احبس 4، زفير 6. كرر 5 مرات."),
        S(.health, "شمس الصبح", "10 دقايق في الشمس الصبح بتظبط ساعتك البيولوجية وتحسن المزاج."),

        // Habits
        S(.habits, "ابدأ صغير جداً", "عاوز تقرأ؟ ابدأ بصفحة واحدة. عاوز تتمرن؟ ابدأ بـ 5 ضغط. الاستمرار أهم من الكمية."),
        S(.habits, "اربط العادة بعادة", "بعد ما أشرب قهوة الصبح، هقرأ 5 دقايق. ربط العادة الجديدة بحاجة بتعملها أصلاً بيثبتها."),
        S(.habits, "متكسرش السلسلة مرتين", "لو فوّت يوم عادي، بس متفوتش يومين ورا بعض."),
        S(.habits, "سهّل العادة", "حضّر هدوم الجيم بالليل، حط الكتاب على المخدة. قلل الخطوات بينك وبين العادة."),
        S(.habits, "صعّب العادة الوحشة", "عاوز تقلل السوشيال؟ اخرج من الحساب أو انقل الأبلكيشن لآخر صفحة."),
        S(.habits, "كافئ نفسك", "بعد أسبوع كامل التزام في عادة، كافئ نفسك بحاجة صغيرة بتحبها."),

        // Diet
        S(.diet, "مية قبل الأكل", "اشرب كوباية مية قبل كل وجبة بـ 15 دقيقة."),
        S(.diet, "حضّر أكلك", "حضّر وجبات يومين أو تلاتة مرة واحدة. كده هتلتزم بالدايت حتى في الأيام المزحومة."),
        S(.diet, "بروتين في كل وجبة", "اتأكد إن كل وجبة فيها مصدر بروتين، هيشبعك أطول."),
        S(.diet, "كُل ببطء", "حط الشوكة بين كل لقمة والتانية. المخ بياخد 20 دقيقة عشان يحس بالشبع."),
        S(.diet, "سناك جاهز", "خلي معاك سناك صحي (مكسرات، فاكهة) عشان لما تجوع متلجأش للأكل السريع."),
        S(.diet, "متشربش سعراتك", "قلل العصاير والمشروبات المحلاة. القهوة والشاي من غير سكر أو بسكر قليل."),

        // Growth
        S(.growth, "10 صفحات", "اقرأ 10 صفحات من كتاب في مجالك أو في تطوير الذات. ده 15 كتاب في السنة."),
        S(.growth, "اكتب 3 حاجات كويسة", "قبل النوم اكتب في المفكرة 3 حاجات حلوة حصلت النهارده."),
        S(.growth, "اتعلم من حد", "ابعت لحد سابقك في المجال واسأله سؤال واحد محدد."),
        S(.growth, "راجع أهدافك", "افتح أهدافك الكبيرة للسنة. المهام اللي في التطبيق بتقربك منها فعلاً؟"),
        S(.growth, "مهارة واحدة في الشهر", "اختار مهارة واحدة الشهر ده (تقديم، كتابة، تصميم...) وخصص لها 15 دقيقة يومياً."),
        S(.growth, "يوم من غير شكوى", "جرب يوم كامل من غير ما تشتكي من حاجة. ركز على الحلول."),
        S(.growth, "ابني شبكتك", "اتواصل مع شخص واحد في مجالك النهارده على LinkedIn برسالة حقيقية مش مجرد Add.")
    ]

    private static func S(_ a: SuggestionArea, _ t: String, _ b: String) -> Suggestion {
        Suggestion(area: a, title: t, body: b)
    }
}
