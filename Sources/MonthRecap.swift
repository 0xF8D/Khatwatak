// خطوتك — © 0xF8D
//
// ملخص الشهر: بطاقة فيها مجموع خطواتك ومعدلك وأفضل يوم وأيام الهدف، تشاركها في السناب والستوري.

import SwiftUI

struct MonthSummary {
    let start: Date
    let total: Int
    let average: Int
    let bestSteps: Int
    let bestDay: Date?
    let goalDays: Int
    let activeDays: Int
    let daysCounted: Int
    let longestStreak: Int

    static func make(monthOffset: Int, steps: [Date: Int], goal: Int, today: Date) -> MonthSummary? {
        let cal = AppCalendar.local
        guard let ref = cal.date(byAdding: .month, value: monthOffset, to: today),
              let interval = cal.dateInterval(of: .month, for: ref) else { return nil }
        var total = 0, goalDays = 0, active = 0, counted = 0
        var best = 0
        var bestDay: Date?
        var d = interval.start
        while d < interval.end && d <= today {
            let s = steps[d] ?? 0
            total += s
            counted += 1
            if s > 0 { active += 1 }
            if s >= goal { goalDays += 1 }
            if s > best {
                best = s
                bestDay = d
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        let streakEnd = min(interval.end, cal.date(byAdding: .day, value: 1, to: today) ?? interval.end)
        let longest = StreakStore.shared.longest(from: interval.start, to: streakEnd, steps: steps, goal: goal)
        return MonthSummary(start: interval.start, total: total, average: total / max(counted, 1),
                            bestSteps: best, bestDay: bestDay, goalDays: goalDays,
                            activeDays: active, daysCounted: counted, longestStreak: longest)
    }
}

enum RecapFormat {
    static let month: DateFormatter = {
        let f = DateFormatter()
        f.calendar = AppCalendar.local
        f.locale = AppLang.locale
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "MMMM yyyy"
        return f
    }()
}

struct MonthRecapCard: View {
    let summary: MonthSummary
    let level: Int
    let goal: Int

    private var rank: Rank { Rank.of(level: level) }
    private var name: String { FriendStore.shared.trimmedName }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom, Palette.cardDeep],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(rank.primary.opacity(0.28)).frame(width: 320, height: 320).blur(radius: 100).offset(y: -140)
            Circle().fill(Palette.violet.opacity(0.25)).frame(width: 260, height: 260).blur(radius: 90).offset(x: 130, y: 230)

            VStack(spacing: 0) {
                HStack {
                    Text(L("خطوتك"))
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                    Spacer()
                    Text(L("ملخص الشهر"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }

                Text(RecapFormat.month.string(from: summary.start))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 22)

                VStack(spacing: 2) {
                    Text(Fmt.num(summary.total))
                        .font(.system(size: 52, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, Palette.cyan], startPoint: .top, endPoint: .bottom))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(L("خطوة هذا الشهر"))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                .padding(.top, 14)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    tile("chart.line.uptrend.xyaxis", Fmt.num(summary.average), L("معدلك باليوم"), Palette.cyan)
                    tile("bolt.fill", Fmt.num(summary.bestSteps),
                         summary.bestDay.map { L("أفضل يوم · %1$@", "\(Fmt.dayMonth($0))") } ?? L("أفضل يوم"), Palette.violet)
                    tile("target", L("%1$@ يوم", "\(Fmt.num(summary.goalDays))"), L("وصلت هدفك %1$@", "\(Fmt.thousands(goal))"), Palette.green)
                    tile("flame.fill", L("%1$@ يوم", "\(Fmt.num(summary.longestStreak))"), L("أطول سلسلة"), Palette.orange)
                }
                .padding(.top, 22)

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    RankGem(style: rank.gem, size: 46, effects: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name.isEmpty ? L("بطل خطوتك") : name)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(L("%1$@ · مستوى %2$@", "\(rank.title)", "\(Fmt.num(level))"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(rank.primary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                HStack(spacing: 10) {
                    Image(AppTheme.active.logoName)
                        .resizable()
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("حمّل خطوتك وتحداني"))
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("0xf8d.com/khatwatak")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: 4)
                    Text("Saudi Made 🇸🇦")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(LinearGradient(colors: [Palette.cyan.opacity(0.12), Palette.violet.opacity(0.15)],
                                           startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .padding(.top, 12)
            }
            .padding(22)
        }
        .frame(width: 360, height: 640)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }

    private func tile(_ icon: String, _ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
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
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct MonthRecapSheet: View {
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var settings: AppSettings
    @State private var offset = 0
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                Text(L("ملخص الشهر"))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 24)

                Picker("", selection: $offset) {
                    Text(L("الشهر اللي فات")).tag(-1)
                    Text(L("هذا الشهر")).tag(0)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 460)
                        .shadow(color: Palette.violet.opacity(0.4), radius: 20)

                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview(L("ملخص شهري في خطوتك"), image: Image(uiImage: image))) {
                        Label(L("شارك"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
                    .padding(.horizontal, 24)
                } else {
                    ProgressView().tint(.white)
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .screenWidth()
        }
        .onAppear { render() }
        .onChange(of: offset) { _ in render() }
    }

    @MainActor
    private func render() {
        guard let s = MonthSummary.make(monthOffset: offset, steps: health.steps, goal: settings.goal, today: health.today) else { return }
        let renderer = ImageRenderer(content:
            MonthRecapCard(summary: s, level: health.progress.level.level, goal: settings.goal)
                .environment(\.layoutDirection, AppLang.direction)
                .environment(\.locale, AppLang.locale)
        )
        renderer.scale = 3
        image = renderer.uiImage
    }
}

/// زر «ملخص الشهر» (في صفحة أرقامي)
struct MonthRecapButton: View {
    @State private var open = false

    var body: some View {
        Button {
            Haptics.tap()
            open = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.violet)
                    .frame(width: 42, height: 42)
                    .background(Palette.violet.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("ملخص الشهر 📊"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("بطاقة فيها إنجازاتك، شاركها مع أخوياك"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text3)
            }
            .padding(14)
            .glassCard(tint: Palette.violet)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) {
            MonthRecapSheet()
                .appEnvironment()
                .presentationDragIndicator(.visible)
        }
    }
}
