import SwiftUI
import SwiftData
import Charts

struct DayCount: Identifiable {
    let id = UUID()
    let day: Date
    let count: Int
}

struct StatsView: View {
    @Query private var tasks: [TaskItem]
    @Query private var events: [ActivityEvent]
    @Query(filter: #Predicate<Habit> { !$0.archived }) private var habits: [Habit]

    private var cal: Calendar { Calendar.current }

    private var last14: [DayCount] {
        (0..<14).reversed().compactMap { i in
            guard let d = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: Date())) else { return nil }
            let c = events.filter { $0.kind == "done" && cal.isDate($0.date, inSameDayAs: d) }.count
            return DayCount(day: d, count: c)
        }
    }

    private var byHour: [(Int, Int)] {
        var dict: [Int: Int] = [:]
        for e in events where e.kind == "done" { dict[e.hour, default: 0] += 1 }
        return dict.sorted { $0.key < $1.key }
    }

    private var weekDone: Int {
        let weekAgo = cal.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return events.filter { $0.kind == "done" && $0.date > weekAgo }.count
    }

    private var weekDelays: Int {
        let weekAgo = cal.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return events.filter { ($0.kind == "snooze" || $0.kind == "busy") && $0.date > weekAgo }.count
    }

    private var focusWeek: Int {
        let weekAgo = cal.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return events.filter { $0.kind == "focus" && $0.date > weekAgo }.count
    }

    private var mostDelayed: [TaskItem] {
        tasks.filter { $0.isOpen && ($0.snoozeCount + $0.busyCount) > 0 }
            .sorted { ($0.snoozeCount + $0.busyCount) > ($1.snoozeCount + $1.busyCount) }
            .prefix(5).map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    stat("خلصت الأسبوع ده", "\(weekDone)", "checkmark.circle.fill", .green)
                    stat("مرات التأجيل", "\(weekDelays)", "clock.arrow.circlepath", .orange)
                    stat("جلسات تركيز", "\(focusWeek)", "timer", .teal)
                }

                Card {
                    VStack(alignment: .leading) {
                        Text("المهام اللي خلصت آخر 14 يوم").font(.headline)
                        Chart(last14) { d in
                            BarMark(x: .value("اليوم", d.day, unit: .day), y: .value("مهام", d.count))
                                .foregroundStyle(Theme.accent.color.gradient)
                                .cornerRadius(4)
                        }
                        .frame(height: 180)
                    }
                }

                if !byHour.isEmpty {
                    Card {
                        VStack(alignment: .leading) {
                            Text("أكتر ساعات بتنجز فيها").font(.headline)
                            Chart(byHour, id: \.0) { item in
                                BarMark(x: .value("الساعة", item.0), y: .value("مهام", item.1))
                                    .foregroundStyle(Color.purple.gradient)
                            }
                            .chartXScale(domain: 0...23)
                            .frame(height: 150)
                            if let best = byHour.max(by: { $0.1 < $1.1 }) {
                                Text("أحسن وقت ليك: \(DateFormatting.time(hour: best.0, minute: 0)). حط فيه أصعب مهامك.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if !habits.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("العادات").font(.headline)
                            ForEach(habits) { h in
                                HStack {
                                    Image(systemName: h.icon).foregroundStyle(Color(hex: h.colorHex)).frame(width: 24)
                                    Text(h.name)
                                    Spacer()
                                    Text("🔥 \(h.currentStreak)  🏆 \(h.bestStreak)").font(.caption.bold())
                                }
                            }
                        }
                    }
                }

                if !mostDelayed.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("أكتر حاجات بتأجلها").font(.headline)
                            ForEach(mostDelayed) { t in
                                HStack {
                                    Text(t.title).lineLimit(1)
                                    Spacer()
                                    Text("\(t.snoozeCount + t.busyCount)×").bold().foregroundStyle(.orange)
                                }
                                .font(.subheadline)
                            }
                            Text("المهام دي محتاجة قرار: تتقسم، تتفوض، أو تتلغي.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("الإحصائيات")
    }

    private func stat(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.title3.bold())
            Text(title).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
    }
}

struct WeeklyReviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var answers: [String] = Array(repeating: "", count: 5)

    private let questions = [
        "إيه أكتر حاجة نجحت الأسبوع ده؟",
        "إيه اللي اتعطل أو اتأجل؟ وليه؟",
        "إيه اللي اتعلمته؟",
        "إيه أهم 3 حاجات الأسبوع الجاي؟",
        "عادة واحدة عاوز تحسنها؟"
    ]

    var body: some View {
        Form {
            Section {
                Text("خد 10 دقايق تراجع أسبوعك. الإجابات هتتحفظ في المفكرة.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(questions.indices, id: \.self) { i in
                Section(questions[i]) {
                    TextField("اكتب هنا...", text: $answers[i], axis: .vertical).lineLimit(2...6)
                }
            }
            Section {
                Button {
                    let body = questions.indices.map { "• \(questions[$0])\n\(answers[$0])" }.joined(separator: "\n\n")
                    context.insert(Note(title: "مراجعة أسبوع \(DateFormatting.shortDay(Date()))", body: body, tag: "مراجعة أسبوعية"))
                    try? context.save()
                    Haptics.success()
                    dismiss()
                } label: {
                    Label("احفظ المراجعة", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .disabled(answers.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty })
            }
        }
        .navigationTitle("المراجعة الأسبوعية")
    }
}
