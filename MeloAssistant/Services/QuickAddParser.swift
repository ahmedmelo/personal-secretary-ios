import Foundation

/// Understands short Arabic or English phrases like:
/// "اتصل بأحمد بكرة الساعة 5 م مهم"  or  "send report tomorrow at 3pm urgent work"
struct QuickAddParser {
    struct Result {
        var title: String
        var date: Date?
        var category: TaskCategory?
        var priority: TaskPriority?
        var repeatRule: RepeatRule?
    }

    static func parse(_ input: String, now: Date = Date()) -> Result {
        let cal = Calendar.current
        var text = " " + normalizeDigits(input) + " "
        var day: Date?
        var hour: Int?
        var minute = 0
        var category: TaskCategory?
        var priority: TaskPriority?
        var repeatRule: RepeatRule?

        func remove(_ words: [String]) -> Bool {
            var found = false
            for w in words {
                let pattern = "(?i)(^|\\s)" + NSRegularExpression.escapedPattern(for: w) + "(?=\\s|$)"
                if let re = try? NSRegularExpression(pattern: pattern) {
                    let range = NSRange(text.startIndex..., in: text)
                    if re.firstMatch(in: text, range: range) != nil {
                        text = re.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
                        found = true
                    }
                }
            }
            return found
        }

        // Day words
        if remove(["بعد بكرة", "بعد بكره", "day after tomorrow"]) {
            day = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: now))
        } else if remove(["بكرة", "بكره", "غدا", "غداً", "tomorrow", "tmrw"]) {
            day = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))
        } else if remove(["النهارده", "النهاردة", "اليوم", "today", "tonight", "بالليل"]) {
            day = cal.startOfDay(for: now)
        }

        // Weekdays
        let weekdayWords: [(Int, [String])] = [
            (7, ["السبت", "saturday", "sat"]), (1, ["الحد", "الأحد", "الاحد", "sunday", "sun"]),
            (2, ["الاتنين", "الإثنين", "الاثنين", "monday", "mon"]), (3, ["التلات", "الثلاثاء", "tuesday", "tue"]),
            (4, ["الأربع", "الاربع", "الأربعاء", "الاربعاء", "wednesday", "wed"]), (5, ["الخميس", "thursday", "thu"]),
            (6, ["الجمعة", "الجمعه", "friday", "fri"])
        ]
        if day == nil {
            for (wd, words) in weekdayWords {
                let withYom = words.map { "يوم " + $0 }
                if remove(withYom) || remove(words) {
                    var comps = DateComponents(); comps.weekday = wd
                    day = cal.nextDate(after: now, matching: comps, matchingPolicy: .nextTime)
                    break
                }
            }
        }

        // Repeat
        if remove(["كل يوم", "يوميا", "يومياً", "every day", "daily"]) { repeatRule = .daily }
        else if remove(["كل أسبوع", "كل اسبوع", "اسبوعيا", "أسبوعياً", "every week", "weekly"]) { repeatRule = .weekly }
        else if remove(["كل شهر", "شهريا", "every month", "monthly"]) { repeatRule = .monthly }

        // Priority
        if remove(["عاجل", "ضروري", "urgent", "asap", "!!"]) { priority = .urgent }
        else if remove(["مهم", "important", "!"]) { priority = .high }

        // Category
        if remove(["#شغل", "شغل", "#work", "work"]) { category = .work }
        else if remove(["#شخصي", "شخصي", "#personal", "personal"]) { category = .personal }
        else if remove(["#فكرة", "فكرة", "#idea", "idea"]) { category = .idea }

        // Time: "الساعة 5:30 م", "5pm", "at 17:00", "الساعه 9 الصبح"
        let timePatterns = [
            "(?i)(?:الساعة|الساعه|at|@)?\\s*(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm|ص|م|الصبح|صباحا|صباحاً|بالليل|مساء|مساءً|العصر|الضهر|بليل)",
            "(?i)(?:الساعة|الساعه|at|@)\\s*(\\d{1,2})(?::(\\d{2}))?",
            "(\\d{1,2}):(\\d{2})"
        ]
        for p in timePatterns {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            guard let m = re.firstMatch(in: text, range: range),
                  let hr = Range(m.range(at: 1), in: text), var h = Int(text[hr]) else { continue }
            if m.numberOfRanges > 2, let mr = Range(m.range(at: 2), in: text) { minute = Int(text[mr]) ?? 0 }
            if m.numberOfRanges > 3, let sr = Range(m.range(at: 3), in: text) {
                let suffix = text[sr].lowercased()
                let pmWords = ["pm", "م", "بالليل", "مساء", "مساءً", "العصر", "بليل"]
                if pmWords.contains(suffix) && h < 12 { h += 12 }
                if suffix == "الضهر" && h < 6 { h += 12 }
                if ["am", "ص", "الصبح", "صباحا", "صباحاً"].contains(suffix) && h == 12 { h = 0 }
            } else if h >= 1 && h <= 7 {
                h += 12   // "الساعة 5" without suffix most likely means 5 PM
            }
            hour = min(max(h, 0), 23)
            if let whole = Range(m.range, in: text) { text.replaceSubrange(whole, with: " ") }
            break
        }

        var date: Date?
        if let h = hour {
            var base = day ?? cal.startOfDay(for: now)
            var candidate = cal.date(bySettingHour: h, minute: minute, second: 0, of: base)
            if day == nil, let c = candidate, c < now {
                base = cal.date(byAdding: .day, value: 1, to: base) ?? base
                candidate = cal.date(bySettingHour: h, minute: minute, second: 0, of: base)
            }
            date = candidate
        } else if let d = day {
            date = cal.date(bySettingHour: 9, minute: 0, second: 0, of: d)
        }

        let title = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return Result(title: title.isEmpty ? input : title, date: date,
                      category: category, priority: priority, repeatRule: repeatRule)
    }

    static func normalizeDigits(_ s: String) -> String {
        let map: [Character: Character] = ["٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
                                           "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9", "٫": ":"]
        return String(s.map { map[$0] ?? $0 })
    }
}
