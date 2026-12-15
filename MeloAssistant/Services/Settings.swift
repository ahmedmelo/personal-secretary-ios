import SwiftUI

enum ThemeMode: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: return "حسب الموبايل"
        case .light: return "فاتح"
        case .dark: return "غامق"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AccentChoice: String, CaseIterable {
    case orange, blue, purple, green, pink, teal

    var title: String {
        switch self {
        case .orange: return "برتقالي"
        case .blue: return "أزرق"
        case .purple: return "بنفسجي"
        case .green: return "أخضر"
        case .pink: return "وردي"
        case .teal: return "تركواز"
        }
    }

    var color: Color {
        switch self {
        case .orange: return Color(hex: "#FF7A00")
        case .blue: return Color(hex: "#2F6BFF")
        case .purple: return Color(hex: "#7B4DFF")
        case .green: return Color(hex: "#16A34A")
        case .pink: return Color(hex: "#E8457C")
        case .teal: return Color(hex: "#0EA5A4")
        }
    }

    var secondary: Color {
        switch self {
        case .orange: return Color(hex: "#FF3D71")
        case .blue: return Color(hex: "#00C2FF")
        case .purple: return Color(hex: "#E040FB")
        case .green: return Color(hex: "#A3E635")
        case .pink: return Color(hex: "#FF9A3C")
        case .teal: return Color(hex: "#3B82F6")
        }
    }
}

/// Keys for @AppStorage, kept in one place.
enum SettingsKey {
    static let theme = "themeMode"
    static let accent = "accentChoice"
    static let userName = "userName"

    static let morningHour = "morningHour"
    static let morningMinute = "morningMinute"
    static let suggestionHour = "suggestionHour"
    static let suggestionMinute = "suggestionMinute"
    static let eveningHour = "eveningHour"
    static let eveningMinute = "eveningMinute"
    static let followUpMinutes = "followUpMinutes"
    static let busySnoozeMinutes = "busySnoozeMinutes"

    static let morningEnabled = "morningEnabled"
    static let suggestionEnabled = "suggestionEnabled"
    static let eveningEnabled = "eveningEnabled"

    static let renewalEnabled = "renewalEnabled"
    static let manualInstallDate = "manualInstallDate"   // TimeInterval, 0 = unset
    static let waterTarget = "waterTarget"
    static let onboarded = "onboarded"
}

enum Defaults {
    static func register() {
        UserDefaults.standard.register(defaults: [
            SettingsKey.theme: ThemeMode.system.rawValue,
            SettingsKey.accent: AccentChoice.orange.rawValue,
            SettingsKey.userName: "ميلو",
            SettingsKey.morningHour: 8,
            SettingsKey.morningMinute: 0,
            SettingsKey.suggestionHour: 11,
            SettingsKey.suggestionMinute: 0,
            SettingsKey.eveningHour: 21,
            SettingsKey.eveningMinute: 0,
            SettingsKey.followUpMinutes: 30,
            SettingsKey.busySnoozeMinutes: 120,
            SettingsKey.morningEnabled: true,
            SettingsKey.suggestionEnabled: true,
            SettingsKey.eveningEnabled: true,
            SettingsKey.renewalEnabled: true,
            SettingsKey.manualInstallDate: 0.0,
            SettingsKey.waterTarget: 8,
            SettingsKey.onboarded: false
        ])
    }

    static var d: UserDefaults { .standard }
    static func int(_ key: String) -> Int { d.integer(forKey: key) }
    static func bool(_ key: String) -> Bool { d.bool(forKey: key) }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r, g, b: Double
        if s.count == 6 {
            r = Double((v >> 16) & 0xFF) / 255
            g = Double((v >> 8) & 0xFF) / 255
            b = Double(v & 0xFF) / 255
        } else {
            r = 1; g = 0.5; b = 0
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    static func named(_ name: String) -> Color {
        switch name {
        case "blue": return .blue
        case "orange": return .orange
        case "purple": return .purple
        case "yellow": return Color(hex: "#EAB308")
        case "green": return .green
        case "pink": return .pink
        case "red": return .red
        case "teal": return .teal
        default: return .gray
        }
    }
}

enum DateFormatting {
    static let arLocale = Locale(identifier: "ar_EG")

    static func time(hour: Int, minute: Int) -> String {
        var c = DateComponents()
        c.hour = hour
        c.minute = minute
        let date = Calendar.current.date(from: c) ?? Date()
        return time(date)
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = arLocale
        f.dateFormat = "h:mm a"
        return f.string(from: date)
    }

    static func dayAndTime(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "النهارده " + time(date) }
        if cal.isDateInTomorrow(date) { return "بكرة " + time(date) }
        if cal.isDateInYesterday(date) { return "امبارح " + time(date) }
        let f = DateFormatter()
        f.locale = arLocale
        f.dateFormat = "EEEE d MMM، h:mm a"
        return f.string(from: date)
    }

    static func day(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "النهارده" }
        if cal.isDateInTomorrow(date) { return "بكرة" }
        let f = DateFormatter()
        f.locale = arLocale
        f.dateFormat = "EEEE d MMMM"
        return f.string(from: date)
    }

    static func shortDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = arLocale
        f.dateFormat = "d MMM"
        return f.string(from: date)
    }

    static let weekdaySymbols: [(Int, String)] = [
        (7, "سبت"), (1, "حد"), (2, "اتنين"), (3, "تلات"), (4, "أربع"), (5, "خميس"), (6, "جمعة")
    ]

    static func greeting() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return "صباح الخير"
        case 12..<17: return "نهارك سعيد"
        case 17..<22: return "مساء الخير"
        default: return "سهران؟"
        }
    }
}
