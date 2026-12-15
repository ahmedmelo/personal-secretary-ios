import SwiftUI
import SwiftData
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.userName) private var userName = "ميلو"
    @AppStorage(SettingsKey.theme) private var themeRaw = ThemeMode.system.rawValue
    @AppStorage(SettingsKey.accent) private var accentRaw = AccentChoice.orange.rawValue

    @AppStorage(SettingsKey.morningEnabled) private var morningEnabled = true
    @AppStorage(SettingsKey.morningHour) private var morningHour = 8
    @AppStorage(SettingsKey.morningMinute) private var morningMinute = 0
    @AppStorage(SettingsKey.suggestionEnabled) private var suggestionEnabled = true
    @AppStorage(SettingsKey.suggestionHour) private var suggestionHour = 11
    @AppStorage(SettingsKey.suggestionMinute) private var suggestionMinute = 0
    @AppStorage(SettingsKey.eveningEnabled) private var eveningEnabled = true
    @AppStorage(SettingsKey.eveningHour) private var eveningHour = 21
    @AppStorage(SettingsKey.eveningMinute) private var eveningMinute = 0
    @AppStorage(SettingsKey.followUpMinutes) private var followUpMinutes = 30
    @AppStorage(SettingsKey.busySnoozeMinutes) private var busySnoozeMinutes = 120
    @AppStorage(SettingsKey.waterTarget) private var waterTarget = 8

    @AppStorage(SettingsKey.renewalEnabled) private var renewalEnabled = true
    @AppStorage(SettingsKey.manualInstallDate) private var manualInstallDate = 0.0

    @State private var pendingCount = 0
    @State private var testSent = false

    var body: some View {
        Form {
            Section("عنك") {
                TextField("اسمك", text: $userName)
            }

            Section("الشكل") {
                Picker("الوضع", selection: $themeRaw) {
                    ForEach(ThemeMode.allCases, id: \.rawValue) { m in Text(m.title).tag(m.rawValue) }
                }
                .pickerStyle(.segmented)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(AccentChoice.allCases, id: \.rawValue) { a in
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(LinearGradient(colors: [a.color, a.secondary], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 40, height: 40)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: accentRaw == a.rawValue ? 3 : 0))
                                Text(a.title).font(.caption2)
                            }
                            .onTapGesture { accentRaw = a.rawValue }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                Toggle("☀️ ملخص الصبح", isOn: $morningEnabled)
                if morningEnabled { HourMinutePicker(title: "الساعة", hour: $morningHour, minute: $morningMinute) }
                Toggle("💡 اقتراح اليوم", isOn: $suggestionEnabled)
                if suggestionEnabled { HourMinutePicker(title: "الساعة", hour: $suggestionHour, minute: $suggestionMinute) }
                Toggle("🌙 إيه اللي ناقصك", isOn: $eveningEnabled)
                if eveningEnabled { HourMinutePicker(title: "الساعة", hour: $eveningHour, minute: $eveningMinute) }
            } header: {
                Text("التنبيهات اليومية")
            }

            Section {
                Stepper("\"بعمله\": اسألني بعد \(followUpMinutes) دقيقة", value: $followUpMinutes, in: 5...240, step: 5)
                Stepper("\"مش فاضي\": فكرني بعد \(busySnoozeMinutes / 60 > 0 ? "\(busySnoozeMinutes / 60) ساعة" : "\(busySnoozeMinutes) دقيقة")",
                        value: $busySnoozeMinutes, in: 15...480, step: 15)
                Stepper("هدف المية: \(waterTarget) كوبايات", value: $waterTarget, in: 1...20)
            } header: {
                Text("الردود")
            } footer: {
                Text("لما توصلك تنبيه مهمة، اضغط عليه مطوّل (أو اسحبه لتحت) هتلاقي الأزرار: عملته، بعمله، أجّل، مش فاضي، بكرة.")
            }

            Section {
                Toggle("فكرني بميعاد التجديد", isOn: $renewalEnabled)
                if let expiry = SigningInfo.expiry {
                    LabeledContent("التوقيع بينتهي", value: DateFormatting.dayAndTime(expiry))
                    if let d = SigningInfo.daysLeft {
                        LabeledContent("فاضل", value: d <= 0 ? "النهارده!" : "\(d) يوم")
                    }
                }
                if !SigningInfo.isAutoDetected {
                    Button("جددت التطبيق النهارده") {
                        manualInstallDate = Date().timeIntervalSince1970
                        NotificationManager.shared.rescheduleAll()
                    }
                }
            } header: {
                Text("تجديد التطبيق (Sideloadly)")
            } footer: {
                Text(SigningInfo.isAutoDetected
                     ? "التطبيق بيعرف ميعاد انتهاء التوقيع لوحده، وهيفكرك قبلها بيوم الساعة 8 بالليل، وتاني يوم الانتهاء."
                     : "لو التاريخ مش ظاهر، دوس \"جددت التطبيق النهارده\" بعد كل تجديد.")
            }

            Section("فحص") {
                Button(testSent ? "اتبعت، استنى 5 ثواني ✓" : "ابعتلي تنبيه تجربة بالأزرار") {
                    sendTest()
                }
                LabeledContent("تنبيهات متجدولة", value: "\(pendingCount)")
            }

            Section {
                LabeledContent("الإصدار", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
            } footer: {
                Text("مساعد ميلو الشخصي • كل بياناتك على الموبايل بس.")
            }
        }
        .navigationTitle("الإعدادات")
        .onChange(of: morningHour) { _, _ in reschedule() }
        .onChange(of: morningMinute) { _, _ in reschedule() }
        .onChange(of: suggestionHour) { _, _ in reschedule() }
        .onChange(of: suggestionMinute) { _, _ in reschedule() }
        .onChange(of: eveningHour) { _, _ in reschedule() }
        .onChange(of: eveningMinute) { _, _ in reschedule() }
        .onChange(of: morningEnabled) { _, _ in reschedule() }
        .onChange(of: suggestionEnabled) { _, _ in reschedule() }
        .onChange(of: eveningEnabled) { _, _ in reschedule() }
        .onChange(of: renewalEnabled) { _, _ in reschedule() }
        .task { await refreshPending() }
    }

    private func reschedule() {
        NotificationManager.shared.rescheduleAll()
        Task { await refreshPending() }
    }

    private func refreshPending() async {
        pendingCount = await UNUserNotificationCenter.current().pendingNotificationRequests().count
    }

    private func sendTest() {
        let t = TaskItem(title: "تجربة: اشرب كوباية مية", notes: "جرّب الأزرار اللي تحت", remindAt: Date().addingTimeInterval(5))
        context.insert(t)
        try? context.save()
        NotificationManager.shared.rescheduleAll()
        testSent = true
        Task { await refreshPending() }
    }
}

struct OnboardingView: View {
    var onDone: () -> Void
    @AppStorage(SettingsKey.userName) private var userName = "ميلو"
    @State private var page = 0

    var body: some View {
        ZStack {
            AccentGradient().ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                TabView(selection: $page) {
                    slide(icon: "person.crop.circle.badge.checkmark", title: "أهلاً بيك في مساعد ميلو",
                          text: "سكرتيرك الشخصي: يفكرك بشغلك ومهامك وعاداتك والدايت، ويديك أفكار تطور بيها نفسك.").tag(0)
                    slide(icon: "bell.badge.fill", title: "رد من التنبيه على طول",
                          text: "اضغط مطوّل على أي تنبيه: عملته، فاكر وبعمله، حاضر فكرني بعدين، مش فاضي، أو خليها لبكرة.").tag(1)
                    slide(icon: "lightbulb.max.fill", title: "اقتراحات من غير ذكاء اصطناعي",
                          text: "كل يوم الساعة 11 الصبح هيوصلك اقتراح، وكل ما تستخدم التطبيق أكتر، الاقتراحات هتبقى من واقع بياناتك.").tag(2)
                    VStack(spacing: 16) {
                        Image(systemName: "hand.wave.fill").font(.system(size: 70))
                        Text("نناديك بإيه؟").font(.title.bold())
                        TextField("اسمك", text: $userName)
                            .multilineTextAlignment(.center)
                            .font(.title3)
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.25)))
                            .padding(.horizontal, 40)
                    }
                    .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .frame(height: 420)

                Button {
                    if page < 3 { withAnimation { page += 1 } } else {
                        Task {
                            _ = await NotificationManager.shared.requestPermission()
                            NotificationManager.shared.rescheduleAll()
                            onDone()
                        }
                    }
                } label: {
                    Text(page < 3 ? "التالي" : "يلا نبدأ")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Capsule().fill(.white))
                        .foregroundStyle(Theme.accent.color)
                }
                .padding(.horizontal, 40)
                Spacer()
            }
            .foregroundStyle(.white)
        }
    }

    private func slide(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: icon).font(.system(size: 70))
            Text(title).font(.title.bold()).multilineTextAlignment(.center)
            Text(text).font(.body).multilineTextAlignment(.center).padding(.horizontal, 30).opacity(0.95)
        }
    }
}
