import SwiftUI
import SwiftData
import Charts

struct DietView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Meal.hour) private var meals: [Meal]
    @Query private var mealLogs: [MealLog]
    @Query private var water: [WaterLog]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @AppStorage(SettingsKey.waterTarget) private var waterTarget = 8
    @State private var showNewMeal = false
    @State private var editingMeal: Meal?
    @State private var showWeight = false

    private var cal: Calendar { Calendar.current }
    private var waterToday: Int { water.filter { cal.isDateInToday($0.date) }.reduce(0) { $0 + $1.cups } }
    private var todaysMeals: [Meal] {
        let wd = cal.component(.weekday, from: Date())
        return meals.filter { $0.weekdays.contains(wd) }.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    /// Adherence over the last 7 days: eaten / planned.
    private var adherence: Double {
        var planned = 0, eaten = 0
        for i in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: -i, to: Date()) else { continue }
            let wd = cal.component(.weekday, from: day)
            let dayMeals = meals.filter { $0.weekdays.contains(wd) }
            planned += dayMeals.count
            eaten += mealLogs.filter { cal.isDate($0.date, inSameDayAs: day) && $0.status == .eaten }.count
        }
        return planned == 0 ? 0 : Double(eaten) / Double(planned)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        statCard(title: "التزام 7 أيام", value: "\(Int(adherence * 100))%", icon: "chart.bar.fill", color: .green)
                        statCard(title: "المية النهارده", value: "\(waterToday)/\(waterTarget)", icon: "drop.fill", color: .blue)
                        statCard(title: "الوزن", value: weights.last.map { String(format: "%.1f", $0.kg) } ?? "-", icon: "scalemass.fill", color: .purple)
                    }

                    Card { WaterRow(cups: waterToday, target: waterTarget) }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "وجبات النهارده", icon: "fork.knife")
                        Card(padding: 12) {
                            if todaysMeals.isEmpty {
                                EmptyStateView(icon: "fork.knife.circle.fill", title: "ضيف خطة الدايت",
                                               subtitle: "ضيف وجباتك ومواعيدها، وأنا هفكرك بكل وجبة وتسجل أكلتها ولا لأ.")
                            } else {
                                VStack(spacing: 10) {
                                    ForEach(todaysMeals) { m in
                                        MealRow(meal: m, log: mealLogs.first { $0.mealID == m.id && cal.isDateInToday($0.date) })
                                            .onTapGesture { editingMeal = m }
                                        if m.id != todaysMeals.last?.id { Divider() }
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "الوزن", icon: "scalemass.fill",
                                      trailing: AnyView(Button("سجّل") { showWeight = true }.font(.subheadline)))
                        Card {
                            if weights.count >= 2 {
                                Chart(weights) { w in
                                    LineMark(x: .value("التاريخ", w.date), y: .value("كجم", w.kg))
                                        .interpolationMethod(.catmullRom)
                                    PointMark(x: .value("التاريخ", w.date), y: .value("كجم", w.kg))
                                }
                                .chartYScale(domain: .automatic(includesZero: false))
                                .frame(height: 160)
                            } else {
                                Text("سجّل وزنك مرة في الأسبوع وهيظهر هنا رسم بياني.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }

                    if !meals.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "الخطة كاملة", icon: "list.bullet")
                            Card(padding: 12) {
                                VStack(spacing: 8) {
                                    ForEach(meals.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }) { m in
                                        HStack {
                                            Text(m.timeText).font(.caption.bold()).foregroundStyle(.tint).frame(width: 70, alignment: .leading)
                                            VStack(alignment: .leading) {
                                                Text(m.name).font(.subheadline)
                                                if !m.details.isEmpty { Text(m.details).font(.caption).foregroundStyle(.secondary) }
                                            }
                                            Spacer()
                                            Image(systemName: m.remind ? "bell.fill" : "bell.slash").font(.caption).foregroundStyle(.secondary)
                                        }
                                        .contentShape(Rectangle())
                                        .onTapGesture { editingMeal = m }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("الدايت")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNewMeal = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                }
            }
            .sheet(isPresented: $showNewMeal) { MealEditorView(meal: nil) }
            .sheet(item: $editingMeal) { m in MealEditorView(meal: m) }
            .alert("سجّل وزنك", isPresented: $showWeight) {
                WeightInput()
            }
        }
    }

    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.headline.bold()).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
    }
}

struct WeightInput: View {
    @Environment(\.modelContext) private var context
    @State private var text = ""

    var body: some View {
        TextField("مثلاً 82.5", text: $text).keyboardType(.decimalPad)
        Button("حفظ") {
            let normalized = QuickAddParser.normalizeDigits(text).replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: ":", with: ".")
            if let kg = Double(normalized), kg > 20, kg < 400 {
                context.insert(WeightEntry(kg: kg))
                try? context.save()
            }
        }
        Button("إلغاء", role: .cancel) {}
    }
}

struct WaterRow: View {
    @Environment(\.modelContext) private var context
    let cups: Int
    let target: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("المية", systemImage: "drop.fill").font(.subheadline.bold()).foregroundStyle(.blue)
                Spacer()
                Text("\(cups) من \(target) كوبايات").font(.caption).foregroundStyle(.secondary)
                Button {
                    Haptics.tap()
                    context.insert(WaterLog(cups: 1))
                    try? context.save()
                } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.blue) }
                .buttonStyle(.plain)
            }
            HStack(spacing: 4) {
                ForEach(0..<max(target, 1), id: \.self) { i in
                    Capsule()
                        .fill(i < cups ? Color.blue : Color.blue.opacity(0.15))
                        .frame(height: 8)
                }
            }
        }
    }
}

struct MealRow: View {
    let meal: Meal
    let log: MealLog?

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.name).font(.subheadline.weight(.medium))
                Text(meal.timeText + (meal.details.isEmpty ? "" : " • " + meal.details))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let log {
                Label(log.status.title, systemImage: log.status.icon)
                    .font(.caption.bold())
                    .foregroundStyle(log.status == .eaten ? .green : (log.status == .skipped ? .red : .orange))
            } else {
                Menu {
                    ForEach(MealStatus.allCases, id: \.self) { s in
                        Button { NotificationManager.shared.logMeal(meal, status: s); Haptics.tap() } label: {
                            Label(s.title, systemImage: s.icon)
                        }
                    }
                } label: {
                    Text("سجّل").font(.caption.bold())
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                }
            }
        }
    }
}

struct MealEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let meal: Meal?

    @State private var name = ""
    @State private var details = ""
    @State private var hour = 9
    @State private var minute = 0
    @State private var remind = true
    @State private var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("اسم الوجبة (فطار، سناك...)", text: $name)
                    TextField("المكونات / الكمية", text: $details, axis: .vertical).lineLimit(1...4)
                }
                Section("الميعاد") {
                    HourMinutePicker(title: "الساعة", hour: $hour, minute: $minute)
                    Toggle("فكرني بيها", isOn: $remind)
                    WeekdayPicker(selected: $weekdays)
                }
                if let m = meal {
                    Section {
                        Button(role: .destructive) {
                            context.delete(m)
                            try? context.save()
                            NotificationManager.shared.rescheduleAll()
                            dismiss()
                        } label: { Label("حذف الوجبة", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle(meal == nil ? "وجبة جديدة" : "تعديل الوجبة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let m = meal ?? Meal(name: name)
                        m.name = name.trimmingCharacters(in: .whitespaces)
                        m.details = details
                        m.hour = hour
                        m.minute = minute
                        m.remind = remind
                        m.weekdays = weekdays
                        if meal == nil { context.insert(m) }
                        try? context.save()
                        NotificationManager.shared.rescheduleAll()
                        dismiss()
                    }
                    .bold()
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || weekdays.isEmpty)
                }
            }
            .onAppear {
                guard let m = meal else { return }
                name = m.name; details = m.details; hour = m.hour; minute = m.minute; remind = m.remind; weekdays = m.weekdays
            }
        }
    }
}
