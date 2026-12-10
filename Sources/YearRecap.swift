// خطوتك — © 0xF8D
//
// ملخص السنة: يطلع يوم ١ يناير بس (يوم كامل)، كل سنة تلقائيًا.
//   - إشعار ١ يناير الساعة ١٠ الصبح (يتكرر كل سنة)
//   - نافذة بنص الشاشة أول ما تفتح التطبيق ذاك اليوم (مرة وحدة)
//   - بطاقة في «أرقامي» طول اليوم
// كل شي محسوب من الجوال نفسه، بدون سيرفر.

import SwiftUI
import UserNotifications

struct YearSummary {
    let year: Int
    let total: Int
    let average: Int
    let km: Double
    let bestSteps: Int
    let bestDay: Date?
    let bestMonth: Date?
    let bestMonthSteps: Int
    let goalDays: Int
    let activeDays: Int
    let longestStreak: Int

    /// متوسط طول الخطوة تقريبًا (٠٫٧٥ م)
    static let strideKm = 0.00075

    static func make(year: Int, steps: [Date: Int], goal: Int, today: Date) -> YearSummary? {
        let cal = AppCalendar.local
        guard let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = cal.date(byAdding: .year, value: 1, to: start) else { return nil }
        var total = 0, goalDays = 0, active = 0, counted = 0, best = 0
        var bestDay: Date?
        var months: [Int: Int] = [:]
        var d = start
        while d < end && d <= today {
            let s = steps[d] ?? 0
            total += s
            counted += 1
            if s > 0 { active += 1 }
            if s >= goal { goalDays += 1 }
            if s > best { best = s; bestDay = d }
            months[cal.component(.month, from: d), default: 0] += s
            guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        let top = months.max { $0.value < $1.value }
        let bestMonth = top.flatMap { cal.date(from: DateComponents(year: year, month: $0.key, day: 1)) }
        let longest = StreakStore.shared.longest(from: start, to: min(end, cal.date(byAdding: .day, value: 1, to: today) ?? end),
                                                 steps: steps, goal: goal)
        return YearSummary(year: year, total: total, average: total / max(active, 1),
                           km: Double(total) * strideKm, bestSteps: best, bestDay: bestDay,
                           bestMonth: bestMonth, bestMonthSteps: top?.value ?? 0,
                           goalDays: goalDays, activeDays: active, longestStreak: longest)
    }
}

enum YearRecap {
    private static let shownKey = "yearRecap.shownYear"
    private static let notifID = "darbak.yearRecap"

    /// اليوم ١ يناير؟
    static func isRecapDay(_ date: Date = Date()) -> Bool {
        let c = AppCalendar.local.dateComponents([.month, .day], from: date)
        return c.month == 1 && c.day == 1
    }

    /// السنة اللي يلخصها (اللي خلصت)
    static func recapYear(_ date: Date = Date()) -> Int {
        AppCalendar.local.component(.year, from: date) - 1
    }

    static var popupDue: Bool {
        isRecapDay() && UserDefaults.standard.integer(forKey: shownKey) != recapYear()
    }

    static func markShown() {
        UserDefaults.standard.set(recapYear(), forKey: shownKey)
    }

    /// إشعار ١ يناير ١٠ الصبح، يتكرر كل سنة
    static func scheduleNotification() {
        let content = UNMutableNotificationContent()
        content.title = L("ملخص سنتك جاهز 🎆")
        content.body = L("افتح خطوتك وشوف كم مشيت السنة اللي فاتت، وشاركها مع أخوياك")
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(month: 1, day: 1, hour: 10, minute: 0),
                                                    repeats: true)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notifID, content: content, trigger: trigger))
    }

    /// صورة البطاقة للمشاركة
    @MainActor
    static func render(year: Int, health: HealthStore, goal: Int) -> UIImage? {
        guard let s = YearSummary.make(year: year, steps: health.steps, goal: goal, today: health.today) else { return nil }
        let r = ImageRenderer(content:
            YearRecapCard(summary: s, level: health.progress.level.level, goal: goal)
                .environment(\.layoutDirection, AppLang.direction)
                .environment(\.locale, AppLang.locale)
        )
        r.scale = 3
        return r.uiImage
    }
}

struct YearRecapCard: View {
    let summary: YearSummary
    let level: Int
    let goal: Int

    private var rank: Rank { Rank.of(level: level) }
    private var name: String { FriendStore.shared.trimmedName }

    /// الرياض ← جدة تقريبًا
    private var tripText: String {
        let trips = summary.km / 950
        if trips >= 1 {
            return L("كأنك مشيت الرياض ← جدة %1$@ مرة", Fmt.dec(trips))
        }
        return L("%1$@٪ من طريق الرياض ← جدة", Fmt.num(Int(trips * 100)))
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom, Palette.cardDeep],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Palette.gold.opacity(0.26)).frame(width: 320, height: 320).blur(radius: 100).offset(y: -150)
            Circle().fill(Palette.pink.opacity(0.22)).frame(width: 260, height: 260).blur(radius: 90).offset(x: -130, y: 240)
            Circle().fill(Palette.cyan.opacity(0.18)).frame(width: 220, height: 220).blur(radius: 90).offset(x: 140, y: 60)

            VStack(spacing: 0) {
                HStack {
                    Text(L("خطوتك"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                    Spacer()
                    Text(L("ملخص السنة 🎆"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }

                Text(verbatim: String(summary.year))
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [Palette.gold, Palette.orange], startPoint: .top, endPoint: .bottom))
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .padding(.top, 10)

                VStack(spacing: 2) {
                    Text(Fmt.num(summary.total))
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, Palette.cyan], startPoint: .top, endPoint: .bottom))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(L("خطوة في سنة"))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Text(tripText)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 4)
                }
                .padding(.top, 4)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    tile("map.fill", L("%1$@ كم", Fmt.num(Int(summary.km.rounded()))), L("مشيتها تقريبًا"), Palette.cyan)
                    tile("chart.line.uptrend.xyaxis", Fmt.num(summary.average), L("معدلك باليوم"), Palette.blue)
                    tile("bolt.fill", Fmt.num(summary.bestSteps),
                         summary.bestDay.map { L("أفضل يوم · %1$@", Fmt.dayMonth($0)) } ?? L("أفضل يوم"), Palette.violet)
                    tile("calendar", summary.bestMonth.map { YearRecapFormat.month.string(from: $0) } ?? "-",
                         L("أفضل شهر"), Palette.pink)
                    tile("target", L("%1$@ يوم", Fmt.num(summary.goalDays)), L("وصلت هدفك %1$@", Fmt.thousands(goal)), Palette.green)
                    tile("flame.fill", L("%1$@ يوم", Fmt.num(summary.longestStreak)), L("أطول سلسلة"), Palette.orange)
                }
                .padding(.top, 16)

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    RankGem(style: rank.gem, size: 40, effects: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name.isEmpty ? L("بطل خطوتك") : name)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(L("%1$@ · مستوى %2$@", rank.title, Fmt.num(level)))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(rank.primary)
                    }
                    Spacer()
                }
                .padding(10)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                HStack(spacing: 10) {
                    Image(AppTheme.active.logoName)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("حمّل خطوتك وتحداني"))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("0xf8d.com/khatwatak")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: 4)
                    Text("Saudi Made 🇸🇦")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(LinearGradient(colors: [Palette.gold.opacity(0.12), Palette.pink.opacity(0.14)],
                                           startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .padding(.top, 10)
            }
            .padding(20)
        }
        .frame(width: 360, height: 640)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }

    private func tile(_ icon: String, _ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

enum YearRecapFormat {
    static let month: DateFormatter = {
        let f = DateFormatter()
        f.calendar = AppCalendar.local
        f.locale = AppLang.locale
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "MMMM"
        return f
    }()
}

/// البطاقة مع زر المشاركة (تستخدمها النافذة والصفحة)
struct YearRecapContent: View {
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var settings: AppSettings
    let year: Int
    var onClose: (() -> Void)?
    @State private var image: UIImage?

    var body: some View {
        VStack(spacing: 14) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 500)
                    .shadow(color: Palette.gold.opacity(0.35), radius: 24)

                ShareLink(item: Image(uiImage: image),
                          preview: SharePreview(L("ملخص سنتي في خطوتك"), image: Image(uiImage: image))) {
                    Label(L("شارك"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.gold, Palette.orange]))
            } else {
                ProgressView().tint(.white).frame(height: 200)
            }
            if let onClose {
                Button(L("سكّر")) { onClose() }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .padding(.bottom, 4)
            }
        }
        .onAppear { image = YearRecap.render(year: year, health: health, goal: settings.goal) }
        .onChange(of: health.isLoading) { _ in image = YearRecap.render(year: year, health: health, goal: settings.goal) }
    }
}

/// النافذة اللي تطلع بنص الشاشة يوم ١ يناير
struct YearRecapHost: View {
    @EnvironmentObject var health: HealthStore
    let ready: Bool
    @State private var show = false

    var body: some View {
        ZStack {
            if show {
                Color.black.opacity(0.72)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                VStack(spacing: 10) {
                    Text(L("سنتك في خطوتك 🎆"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    YearRecapContent(year: YearRecap.recapYear(), onClose: close)
                }
                .padding(.horizontal, 28)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: show)
        .allowsHitTesting(show)
        .onChange(of: ready) { _ in check() }
        .onChange(of: health.isLoading) { _ in check() }
        .onAppear { check() }
    }

    private func check() {
        guard ready, !health.isLoading, !show, YearRecap.popupDue else { return }
        YearRecap.markShown()
        Haptics.tap()
        show = true
    }

    private func close() {
        show = false
    }
}

/// زر «ملخص السنة» في أرقامي (يوم ١ يناير، وللأدمن دايم عشان يجرب)
struct YearRecapButton: View {
    let year: Int
    @State private var open = false

    var body: some View {
        Button {
            Haptics.tap()
            open = true
        } label: {
            HStack(spacing: 12) {
                Text("🎆")
                    .font(.system(size: 22))
                    .frame(width: 42, height: 42)
                    .background(Palette.gold.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("ملخص سنتك %1$@", String(year)))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("كم مشيت السنة كلها؟ شوف وشارك"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text3)
            }
            .padding(14)
            .glassCard(tint: Palette.gold)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        Text(L("ملخص السنة 🎆"))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.top, 24)
                        YearRecapContent(year: year)
                            .padding(.horizontal, 24)
                    }
                }
            }
            .appEnvironment()
            .presentationDragIndicator(.visible)
        }
    }
}
