import SwiftUI

struct Theme {
    static var accent: AccentChoice {
        AccentChoice(rawValue: UserDefaults.standard.string(forKey: SettingsKey.accent) ?? "") ?? .orange
    }
}

struct AccentGradient: View {
    @AppStorage(SettingsKey.accent) private var accentRaw = AccentChoice.orange.rawValue
    var body: some View {
        let a = AccentChoice(rawValue: accentRaw) ?? .orange
        LinearGradient(colors: [a.color, a.secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}

struct SectionHeader: View {
    let title: String
    var icon: String? = nil
    var trailing: AnyView? = nil

    var body: some View {
        HStack {
            if let icon { Image(systemName: icon).foregroundStyle(.tint) }
            Text(title).font(.headline)
            Spacer()
            if let trailing { trailing }
        }
        .padding(.horizontal, 4)
    }
}

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 10
    var colors: [Color] = [.orange, .pink]

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(AngularGradient(colors: colors + [colors.first ?? .orange], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.6), value: progress)
        }
    }
}

struct Chip: View {
    let text: String
    var icon: String? = nil
    var color: Color = .accentColor
    var selected: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.caption2) }
            Text(text).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(selected ? color : color.opacity(0.15)))
        .foregroundStyle(selected ? Color.white : color)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(.tint)
            Text(title).font(.headline)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
    }
}

struct WeekdayPicker: View {
    @Binding var selected: [Int]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DateFormatting.weekdaySymbols, id: \.0) { wd, name in
                let on = selected.contains(wd)
                Button {
                    if on { selected.removeAll { $0 == wd } } else { selected.append(wd) }
                } label: {
                    Text(name)
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.accentColor : Color.primary.opacity(0.08)))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct HourMinutePicker: View {
    let title: String
    @Binding var hour: Int
    @Binding var minute: Int

    var body: some View {
        DatePicker(title, selection: Binding(
            get: { Calendar.current.date(bySettingHour: max(hour, 0), minute: minute, second: 0, of: Date()) ?? Date() },
            set: { d in
                hour = Calendar.current.component(.hour, from: d)
                minute = Calendar.current.component(.minute, from: d)
            }), displayedComponents: .hourAndMinute)
    }
}

extension View {
    func haptic() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}
