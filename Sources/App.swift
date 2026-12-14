// خطوتك — © 0xF8D

import SwiftUI
import BackgroundTasks
import UIKit

@main
struct DarbakApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings.shared
    @StateObject private var health = HealthStore.shared
    @StateObject private var walk = WalkMode.shared
    @StateObject private var food = FoodStore.shared
    @StateObject private var friends = FriendStore.shared
    @Environment(\.scenePhase) var phase
    private let timer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    init() {
        ThemeStore.shared.applyUIKit()
        // التحديث بالخلفية: لازم يتسجل أول ما يشتغل التطبيق
        BackgroundSync.shared.launch()
        WatchSync.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .appEnvironment()
                .task {
                    // المستخدم الجديد: نطلب إذن الصحة في صفحة الموافقة (مب الحين)
                    if Onboarding.accepted { health.start() }
                    friends.start()
                    RemoteConfig.shared.refresh(force: true)
                    // الإشعارات تنطلب في صفحة التهيئة، مب أول ما يفتح. بعد القبول فقط.
                    if Onboarding.accepted { Reminder.requestAuthorization() }
                    _ = PlusStore.shared
                    await CommunityStore.shared.refreshStatus()
                    await CommunityStore.shared.migrateBoardDefaultOn()
                    PushManager.shared.send()
                }
                .onReceive(timer) { _ in
                    health.tick()
                    WaterStore.shared.refreshDay()
                }
                .onOpenURL { url in
                    // رابط قروب: darbak://join/ABCD1234 ، ودعوة صديق: darbak://invite/A1B2C3D4
                    friends.handleURL(url)
                }
                .onChange(of: phase) { new in
                    if new == .active {
                        health.tick(force: true)
                        Task { await friends.sync(force: true) }
                        RemoteConfig.shared.refresh()
                        WaterStore.shared.refreshDay()
                        WatchSync.shared.push()
                    }
                    if new == .background {
                        health.pushWidget(force: true)
                        friends.syncOnClose()
                        BackgroundRefresh.schedule()
                    }
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { friends.handleURL(url) }
                }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            BackgroundRefresh.schedule()
            await HealthStore.shared.backgroundRefresh()
        }
    }
}

enum BackgroundRefresh {
    static let id = "com.f8d.steps.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date().addingTimeInterval(20 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

enum AppTab: Hashable {
    case home, progress, friends, calories, stats
}

struct RootView: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject private var config = RemoteConfig.shared
    @ObservedObject private var theme = ThemeStore.shared
    @State private var tab: AppTab = .home
    @State private var showOnboarding = false
    @State private var splash = true
    @ObservedObject private var community = CommunityStore.shared
    @ObservedObject private var streak = StreakStore.shared

    struct ShareDay: Identifiable {
        let days: Int
        var id: Int { days }
    }

    private var locked: Bool { (config.mustUpdate || config.maintenance) && !friends.isAdmin }

    var body: some View {
        ZStack {
            themedTabs
                .overlay { CelebrationHost() }
                // ملخص السنة: يطلع يوم ١ يناير أول ما تفتح التطبيق
                .overlay { YearRecapHost(ready: !splash && !showOnboarding && !locked) }
                // تحديث إجباري: التطبيق يتغبش وراه ويوقف
                .blur(radius: locked ? 18 : 0)
                .allowsHitTesting(!locked)
                .animation(.easeInOut(duration: 0.35), value: locked)
                .overlay { ForceUpdateGate() }
                .overlay { MaintenanceGate() }

            // التهيئة فوق كل شي وخارج نطاق إعادة بناء الثيم: لو تغيّر الثيم أثناءها
            // (مثلاً بعد «رجّع حسابي») ما تتهدم ولا يومض التطبيق تحتها ولا يرجع الترتيب لورا.
            if showOnboarding {
                OnboardingView { withAnimation(.easeInOut(duration: 0.3)) { showOnboarding = false } }
                    .appEnvironment()
                    .transition(.opacity)
                    .zIndex(100)
            }

            if splash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(200)
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            withAnimation(.easeOut(duration: 0.35)) { splash = false }
            YearRecap.scheduleNotification()
            if !Onboarding.accepted { showOnboarding = true }
        }
        // أثناء التهيئة ما نطلع أي شيت فوقها (لا بطاقة سلسلة ولا رائد ولا هدية)
        .sheet(isPresented: Binding(get: { community.showPioneer && !showOnboarding },
                                    set: { community.showPioneer = $0 })) {
            if let n = community.pioneer {
                PioneerSheet(number: n, name: friends.trimmedName, joined: community.pioneerAt, isMe: true)
                    .appEnvironment()
                    .presentationDetents([.large])
            }
        }
        .sheet(item: Binding(get: { showOnboarding ? nil : streak.shareDay.map { ShareDay(days: $0) } },
                             set: { streak.shareDay = $0?.days })) { s in
            StreakShareSheet(days: s.days)
                .appEnvironment()
                .presentationDetents([.large])
        }
        .sheet(isPresented: Binding(get: { community.showGift && !showOnboarding },
                                    set: { community.showGift = $0 })) {
            GiftThemeSheet()
                .appEnvironment()
                .presentationDetents([.large])
        }
        .onChange(of: friends.importTick) { _ in
            // فتحت رابط دعوة: نوديك لصفحة القروب
            tab = .friends
        }
    }

    // التبويبات بألوان الثيم. الـ id هنا فقط عشان تنعاد الألوان لما يتغيّر الثيم،
    // وهو معزول عن التهيئة فوقها (ما يأثّر عليها).
    private var themedTabs: some View {
        TabView(selection: $tab) {
            HomeView(openProgress: { tab = .progress })
                .tabItem { Label(L("خطواتي"), systemImage: "figure.walk") }
                .tag(AppTab.home)
            BadgesView()
                .tabItem { Label(L("إنجازاتي"), systemImage: "star.circle.fill") }
                .tag(AppTab.progress)
            FriendsView()
                .tabItem { Label(L("القروب"), systemImage: "person.3.fill") }
                .tag(AppTab.friends)
            CaloriesView()
                .tabItem { Label(L("السعرات"), systemImage: "fork.knife") }
                .tag(AppTab.calories)
            StatsView()
                .tabItem { Label(L("أرقامي"), systemImage: "chart.bar.fill") }
                .tag(AppTab.stats)
        }
        .tint(Palette.cyan)
        .id(theme.current)
    }
}

/// منفصل عشان تحديثات الخطوات ما تعيد رسم التطبيق كله
struct CelebrationHost: View {
    @EnvironmentObject var health: HealthStore

    var body: some View {
        ZStack {
            if let event = health.celebration {
                CelebrationView(event: event) {
                    health.dismissCelebration(event.id)
                }
                .id(event.id)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: health.celebration?.id)
        .allowsHitTesting(health.celebration != nil)
    }
}
