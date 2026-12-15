import SwiftUI
import SwiftData

@main
struct MeloApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.theme) private var themeRaw = ThemeMode.system.rawValue
    @AppStorage(SettingsKey.accent) private var accentRaw = AccentChoice.orange.rawValue

    init() {
        Defaults.register()
        NotificationManager.shared.setup()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar_EG"))
                .preferredColorScheme(ThemeMode(rawValue: themeRaw)?.colorScheme)
                .tint((AccentChoice(rawValue: accentRaw) ?? .orange).color)
        }
        .modelContainer(AppStore.container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background || phase == .active {
                NotificationManager.shared.rescheduleAll()
            }
        }
    }
}

struct RootView: View {
    @State private var tab = 0
    @AppStorage(SettingsKey.onboarded) private var onboarded = false

    var body: some View {
        TabView(selection: $tab) {
            TodayView(selectedTab: $tab)
                .tabItem { Label("النهارده", systemImage: "house.fill") }
                .tag(0)
            TasksView()
                .tabItem { Label("المهام", systemImage: "checklist") }
                .tag(1)
            HabitsView()
                .tabItem { Label("العادات", systemImage: "flame.fill") }
                .tag(2)
            DietView()
                .tabItem { Label("الدايت", systemImage: "fork.knife") }
                .tag(3)
            MoreView()
                .tabItem { Label("المزيد", systemImage: "square.grid.2x2.fill") }
                .tag(4)
        }
        .onAppear {
            NotificationManager.shared.onOpenTab = { t in tab = t }
        }
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
            OnboardingView { onboarded = true }
                .environment(\.layoutDirection, .rightToLeft)
        }
    }
}
