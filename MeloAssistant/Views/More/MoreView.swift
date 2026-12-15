import SwiftUI
import SwiftData
import UserNotifications

struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { NotesView() } label: { row("المفكرة", "note.text", .yellow) }
                    NavigationLink { AppointmentsView() } label: { row("المواعيد", "calendar", .red) }
                    NavigationLink { SuggestionsLibraryView() } label: { row("بنك الأفكار والمقترحات", "lightbulb.fill", .orange) }
                    NavigationLink { FocusTimerView() } label: { row("مؤقت التركيز", "timer", .teal) }
                }
                Section {
                    NavigationLink { StatsView() } label: { row("الإحصائيات والمراجعة", "chart.bar.xaxis", .purple) }
                    NavigationLink { WeeklyReviewView() } label: { row("المراجعة الأسبوعية", "text.badge.checkmark", .green) }
                }
                Section {
                    NavigationLink { SettingsView() } label: { row("الإعدادات", "gearshape.fill", .gray) }
                }
            }
            .navigationTitle("المزيد")
        }
    }

    private func row(_ title: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(color))
            Text(title)
        }
    }
}

// MARK: - Appointments

struct AppointmentsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Appointment.date) private var appointments: [Appointment]
    @State private var showNew = false
    @State private var editing: Appointment?

    private var upcoming: [Appointment] { appointments.filter { !$0.done && $0.date >= Calendar.current.startOfDay(for: Date()) } }
    private var past: [Appointment] { appointments.filter { $0.done || $0.date < Calendar.current.startOfDay(for: Date()) }.reversed() }

    var body: some View {
        List {
            if upcoming.isEmpty {
                EmptyStateView(icon: "calendar.badge.plus", title: "مفيش مواعيد", subtitle: "ضيف ميتنج أو معاد وأنا هفكرك قبله.")
                    .listRowBackground(Color.clear)
            }
            let grouped = Dictionary(grouping: upcoming) { Calendar.current.startOfDay(for: $0.date) }
            ForEach(grouped.keys.sorted(), id: \.self) { day in
                Section(DateFormatting.day(day)) {
                    ForEach(grouped[day] ?? []) { a in apptRow(a) }
                }
            }
            if !past.isEmpty {
                Section("اللي فات") {
                    ForEach(past.prefix(20)) { a in apptRow(a).opacity(0.6) }
                }
            }
        }
        .navigationTitle("المواعيد")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "plus.circle.fill") }
            }
        }
        .sheet(isPresented: $showNew) { AppointmentEditorView(appointment: nil) }
        .sheet(item: $editing) { a in AppointmentEditorView(appointment: a) }
    }

    private func apptRow(_ a: Appointment) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(a.title).font(.body.weight(.medium)).strikethrough(a.done)
                HStack {
                    Text(DateFormatting.time(a.date))
                    if !a.location.isEmpty { Text("• \(a.location)") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture { editing = a }
        .swipeActions(edge: .leading) {
            Button { a.done.toggle(); try? context.save(); NotificationManager.shared.rescheduleAll() } label: {
                Label("تم", systemImage: "checkmark")
            }.tint(.green)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { context.delete(a); try? context.save(); NotificationManager.shared.rescheduleAll() } label: {
                Label("حذف", systemImage: "trash")
            }
        }
    }
}

struct AppointmentEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let appointment: Appointment?

    @State private var title = ""
    @State private var location = ""
    @State private var notes = ""
    @State private var date = Date().addingTimeInterval(3600)
    @State private var before = 30

    var body: some View {
        NavigationStack {
            Form {
                TextField("الموعد", text: $title)
                TextField("المكان (اختياري)", text: $location)
                DatePicker("إمتى", selection: $date)
                Picker("فكرني قبلها", selection: $before) {
                    Text("في وقتها").tag(0)
                    Text("10 دقايق").tag(10)
                    Text("30 دقيقة").tag(30)
                    Text("ساعة").tag(60)
                    Text("ساعتين").tag(120)
                    Text("يوم").tag(1440)
                }
                TextField("ملاحظات", text: $notes, axis: .vertical).lineLimit(1...5)
            }
            .navigationTitle(appointment == nil ? "موعد جديد" : "تعديل الموعد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let a = appointment ?? Appointment(title: title, date: date)
                        a.title = title; a.location = location; a.notes = notes; a.date = date; a.remindMinutesBefore = before
                        if appointment == nil { context.insert(a) }
                        try? context.save()
                        NotificationManager.shared.rescheduleAll()
                        dismiss()
                    }
                    .bold()
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let a = appointment else { return }
                title = a.title; location = a.location; notes = a.notes; date = a.date; before = a.remindMinutesBefore
            }
        }
    }
}

// MARK: - Suggestions library

struct SuggestionsLibraryView: View {
    @Environment(\.modelContext) private var context
    @State private var area: SuggestionArea?
    @State private var personal: [Suggestion] = []
    @State private var savedID: UUID?

    private var list: [Suggestion] {
        guard let area else { return SuggestionEngine.library }
        return SuggestionEngine.library.filter { $0.area == area }
    }

    var body: some View {
        List {
            if !personal.isEmpty && area == nil {
                Section("مقترحات من بياناتك") {
                    ForEach(personal) { s in suggestionRow(s) }
                }
            }
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Button { area = nil } label: { Chip(text: "الكل", selected: area == nil) }.buttonStyle(.plain)
                        ForEach(SuggestionArea.allCases, id: \.self) { a in
                            Button { area = a } label: { Chip(text: a.title, icon: a.icon, color: .named(a.colorName), selected: area == a) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section(area?.title ?? "كل المقترحات") {
                ForEach(list) { s in suggestionRow(s) }
            }
        }
        .navigationTitle("بنك الأفكار")
        .onAppear { personal = SuggestionEngine.personal(UserSnapshot.build(context)) }
    }

    private func suggestionRow(_ s: Suggestion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: s.area.icon).foregroundStyle(Color.named(s.area.colorName))
                Text(s.title).font(.subheadline.bold())
            }
            Text(s.body).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .leading) {
            Button {
                context.insert(TaskItem(title: s.title, notes: s.body,
                                        category: (s.area == .work || s.area == .marketing) ? .work : .personal,
                                        remindAt: Date().addingTimeInterval(3600)))
                try? context.save()
                NotificationManager.shared.rescheduleAll()
                Haptics.success()
            } label: { Label("مهمة", systemImage: "checklist") }.tint(.blue)
            Button {
                context.insert(Note(title: s.title, body: s.body, tag: s.area.title, isIdea: true))
                try? context.save()
                Haptics.success()
            } label: { Label("احفظ", systemImage: "bookmark") }.tint(.orange)
        }
    }
}

// MARK: - Focus timer

struct FocusTimerView: View {
    @State private var focusMinutes = 25
    @State private var breakMinutes = 5
    @State private var remaining = 25 * 60
    @State private var running = false
    @State private var onBreak = false
    @State private var sessions = 0
    @State private var endDate: Date?
    @Environment(\.modelContext) private var context
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 30) {
            Text(onBreak ? "استراحة ☕" : "تركيز 🎯").font(.title.bold())
            ZStack {
                ProgressRing(progress: 1 - Double(remaining) / Double((onBreak ? breakMinutes : focusMinutes) * 60), lineWidth: 16,
                             colors: onBreak ? [.green, .teal] : [Theme.accent.color, Theme.accent.secondary])
                Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .environment(\.layoutDirection, .leftToRight)
            }
            .frame(width: 250, height: 250)

            HStack(spacing: 20) {
                Button(running ? "إيقاف مؤقت" : "ابدأ") { running ? pause() : start() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button("إعادة") { reset() }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            Text("جلسات النهارده: \(sessions)").foregroundStyle(.secondary)
            if !running {
                Stepper("التركيز: \(focusMinutes) دقيقة", value: $focusMinutes, in: 5...120, step: 5)
                    .onChange(of: focusMinutes) { _, v in if !onBreak { remaining = v * 60 } }
                Stepper("الاستراحة: \(breakMinutes) دقايق", value: $breakMinutes, in: 1...30)
            }
            Spacer()
        }
        .padding()
        .navigationTitle("مؤقت التركيز")
        .onReceive(timer) { _ in
            guard running, let end = endDate else { return }
            remaining = max(0, Int(end.timeIntervalSinceNow.rounded()))
            if remaining == 0 { finishPhase() }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func start() {
        running = true
        endDate = Date().addingTimeInterval(TimeInterval(remaining))
        scheduleEndNotification()
    }

    private func pause() {
        running = false
        endDate = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["focus-end"])
    }

    private func reset() {
        pause()
        onBreak = false
        remaining = focusMinutes * 60
    }

    private func finishPhase() {
        Haptics.success()
        if !onBreak {
            sessions += 1
            context.insert(ActivityEvent(kind: "focus", refTitle: "جلسة تركيز"))
            try? context.save()
        }
        onBreak.toggle()
        remaining = (onBreak ? breakMinutes : focusMinutes) * 60
        start()
    }

    private func scheduleEndNotification() {
        let c = UNMutableNotificationContent()
        c.title = onBreak ? "خلصت الاستراحة" : "خلصت جلسة التركيز 🎉"
        c.body = onBreak ? "يلا نرجع نركز." : "خد \(breakMinutes) دقايق راحة."
        c.sound = .default
        let t = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(remaining, 1)), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus-end", content: c, trigger: t))
    }
}
