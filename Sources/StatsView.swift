// خطوتك — © 0xF8D
//
// أرقامي: المجاني يشوف هذا الأسبوع. بلس يطلع له تقويم: يوم، أسبوع، شهر، أو سنة.

import SwiftUI
import Charts

enum StatsMode: String, CaseIterable, Identifiable {
    case day, week, month, year
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return AppLang.isArabic ? "يوم" : "Day"
        case .week: return L("أسبوع")
        case .month: return L("شهر")
        case .year: return AppLang.isArabic ? "سنة" : "Year"
        }
    }
}

struct StatsView: View {
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var plus = PlusStore.shared
    @EnvironmentObject var friends: FriendStore
    @State private var mode: StatsMode = .week
    @State private var offset = 0
    @State private var pickedDay = Date()
    @State private var showPlus = false
    @State private var detail: DayStat?

    private struct Bar: Identifiable {
        let id: Int
        let label: String
        let steps: Int
        let future: Bool
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenTitle(title: L("أرقامي"))

                    if YearRecap.isRecapDay() {
                        YearRecapButton(year: YearRecap.recapYear())
                    } else if friends.isAdmin {
                        // للأدمن بس: تجربة ملخص السنة الحالية قبل ١ يناير
                        YearRecapButton(year: AppCalendar.local.component(.year, from: Date()))
                    }

                    MonthRecapButton()

                    modePicker

                    if mode == .day {
                        dayView
                    } else {
                        periodView
                    }

                    if !plus.active {
                        plusTeaser
                    }
                }
                .padding(.horizontal, 18)
                .screenWidth()
                .padding(.bottom, 30)
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusOffer(feature: L("التقويم الكامل"), icon: "calendar",
                      perk: L("تختار أي يوم أو أسبوع أو شهر أو سنة من أرقامك القديمة")).appEnvironment()
        }
        .sheet(item: $detail) { d in
            DayDetailView(day: d)
                .appEnvironment()
                .presentationDetents([.large])
        }
        .onChange(of: mode) { _ in offset = 0 }
    }

    // MARK: - الاختيار

    private var modePicker: some View {
        HStack(spacing: 6) {
            ForEach(StatsMode.allCases) { m in
                let locked = !plus.active && m != .week
                Button {
                    Haptics.tap()
                    if locked { showPlus = true } else { mode = m }
                } label: {
                    HStack(spacing: 4) {
                        if locked {
                            Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                        }
                        Text(m.title)
                    }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(mode == m ? Palette.bgTop : (locked ? Palette.text3 : .white))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(mode == m ? AnyShapeStyle(Palette.cyan) : AnyShapeStyle(Color.white.opacity(0.06)), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var plusTeaser: some View {
        Button {
            showPlus = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("كل أرقامك القديمة مع بلس 👑"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("تقويم تختار منه أي يوم، أو أسبوع، أو شهر، أو سنة"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.text3)
            }
            .padding(14)
            .glassCard(tint: Palette.gold)
        }
        .buttonStyle(.plain)
    }

    // MARK: - يوم (تقويم)

    private var dayView: some View {
        let cal = AppCalendar.local
        let day = cal.startOfDay(for: pickedDay)
        let steps = health.steps[day] ?? 0
        let goal = settings.goal
        let earliest = health.steps.keys.min() ?? day
        return VStack(spacing: 14) {
            DatePicker("", selection: $pickedDay, in: earliest...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(Palette.cyan)
                .environment(\.colorScheme, .dark)
                .padding(10)
                .glassCard()

            Button {
                detail = DayStat(date: day, steps: steps, isFuture: false)
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Fmt.longDate(day))
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Palette.text2)
                        Text(L("%1$@ خطوة", "\(Fmt.num(steps))"))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(steps >= goal ? L("وصلت هدفك ✓") : L("باقي %1$@ على الهدف", "\(Fmt.num(goal - steps))"))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(steps >= goal ? Palette.green : Palette.text3)
                    }
                    Spacer()
                    Text(L("التفاصيل"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.cyan)
                }
                .padding(16)
                .glassCard()
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - أسبوع / شهر / سنة

    private var periodView: some View {
        let goal = settings.goal
        let (bars, days) = data()
        let past = days.filter { !$0.isFuture }
        let total = past.reduce(0) { $0 + $1.steps }
        let avg = total / max(past.count, 1)
        let best = past.max { $0.steps < $1.steps }
        let goalDays = past.filter { $0.steps >= goal }.count
        let maxBar = bars.map(\.steps).max() ?? 0
        let ruleValue = mode == .year ? goal * 30 : goal
        let axisLabels = mode == .month
            ? bars.filter { $0.id == 0 || ($0.id + 1) % 5 == 0 }.map(\.label)
            : bars.map(\.label)
        return VStack(alignment: .leading, spacing: 16) {
            switcher

            Chart {
                ForEach(bars) { b in
                    BarMark(x: .value(L("الفترة"), b.label),
                            y: .value(L("الخطوات"), b.steps))
                        .foregroundStyle(barGradient(mode == .year ? b.steps / 30 : b.steps))
                        .cornerRadius(mode == .month ? 3 : 7)
                }
                if mode != .year {
                    RuleMark(y: .value(L("الهدف"), ruleValue))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(Palette.gold.opacity(0.7))
                }
            }
            .chartYScale(domain: 0...max(mode == .year ? maxBar + 1_000 : goal * 12 / 10, maxBar + 1_000))
            .chartXAxis {
                AxisMarks(values: axisLabels) { _ in
                    AxisValueLabel().foregroundStyle(Color.white.opacity(0.7))
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel().foregroundStyle(Color.white.opacity(0.5))
                }
            }
            .frame(height: 230)
            .padding(16)
            .glassCard()

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                stat(L("المجموع"), Fmt.num(total), L("خطوة"), Palette.cyan)
                stat(L("معدلك باليوم"), Fmt.num(avg), mode == .week ? changeText(avg) : L("خطوة / يوم"), Palette.blue)
                stat(L("أفضل يوم"), Fmt.num(best?.steps ?? 0), best.map { Fmt.dayMonth($0.date) } ?? "-", Palette.violet)
                stat(L("أيام قفلت الهدف"), Fmt.num(goalDays), L("من %1$@ يوم", "\(Fmt.num(past.count))"), Palette.pink)
                stat(L("مستواك"), Fmt.num(health.progress.level.level), health.progress.level.rank.title, Palette.gold)
                stat(L("سلسلتك"), "🔥\(Fmt.num(StreakStore.shared.current))", Fmt.streakUnit(StreakStore.shared.current), Palette.orange)
            }
        }
    }

    /// الأيام والأعمدة حسب الفترة
    private func data() -> ([Bar], [DayStat]) {
        let cal = AppCalendar.local
        let t = health.today
        switch mode {
        case .week, .day:
            let week = health.week(offset: offset)
            return (week.enumerated().map { Bar(id: $0.offset, label: Fmt.weekday($0.element.date), steps: $0.element.steps, future: $0.element.isFuture) }, week)
        case .month:
            guard let ref = cal.date(byAdding: .month, value: offset, to: t),
                  let m = cal.dateInterval(of: .month, for: ref) else { return ([], []) }
            var days: [DayStat] = []
            var d = m.start
            while d < m.end {
                days.append(DayStat(date: d, steps: health.steps[d] ?? 0, isFuture: d > t))
                guard let n = cal.date(byAdding: .day, value: 1, to: d) else { break }
                d = n
            }
            let bars = days.enumerated().map { Bar(id: $0.offset, label: Fmt.num($0.offset + 1), steps: $0.element.steps, future: $0.element.isFuture) }
            return (bars, days)
        case .year:
            guard let ref = cal.date(byAdding: .year, value: offset, to: t),
                  let y = cal.dateInterval(of: .year, for: ref) else { return ([], []) }
            var days: [DayStat] = []
            var monthly = Array(repeating: 0, count: 12)
            var d = y.start
            while d < y.end {
                let s = health.steps[d] ?? 0
                days.append(DayStat(date: d, steps: s, isFuture: d > t))
                let mi = cal.component(.month, from: d) - 1
                if mi >= 0 && mi < 12 { monthly[mi] += s }
                guard let n = cal.date(byAdding: .day, value: 1, to: d) else { break }
                d = n
            }
            let names = Fmt.shortMonths
            let bars = (0..<12).map { Bar(id: $0, label: names[$0], steps: monthly[$0], future: false) }
            return (bars, days)
        }
    }

    private var periodTitle: String {
        let cal = AppCalendar.local
        let t = health.today
        switch mode {
        case .week, .day:
            if offset == 0 { return L("هذا الأسبوع") }
            if offset == -1 { return L("الأسبوع الماضي") }
            return L("قبل %1$@ أسابيع", "\(Fmt.num(-offset))")
        case .month:
            let d = cal.date(byAdding: .month, value: offset, to: t) ?? t
            return Fmt.monthYear(d)
        case .year:
            let d = cal.date(byAdding: .year, value: offset, to: t) ?? t
            return Fmt.num(cal.component(.year, from: d))
        }
    }

    private var periodSubtitle: String? {
        guard mode == .week else { return nil }
        let week = health.week(offset: offset)
        guard let first = week.first, let last = week.last else { return nil }
        return "\(Fmt.dayMonth(first.date)) – \(Fmt.dayMonth(last.date))"
    }

    private var switcher: some View {
        let canBack = plus.active
        return HStack {
            Button {
                if canBack { offset -= 1 } else { showPlus = true }
            } label: {
                Image(systemName: canBack ? "chevron.backward" : "lock.fill")
            }
            Spacer()
            VStack(spacing: 2) {
                Text(periodTitle)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if let sub = periodSubtitle {
                    Text(sub)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
            }
            Spacer()
            Button {
                offset += 1
            } label: {
                Image(systemName: "chevron.forward")
            }
            .disabled(offset >= 0)
            .opacity(offset >= 0 ? 0.3 : 1)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(Palette.cyan)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassCard()
    }

    private func barGradient(_ steps: Int) -> LinearGradient {
        let colors = BadgeTier.highest(for: steps)?.colors ?? [Palette.blue.opacity(0.7), Palette.blue.opacity(0.35)]
        return LinearGradient(colors: Array(colors.reversed()), startPoint: .bottom, endPoint: .top)
    }

    private func changeText(_ avg: Int) -> String {
        let prev = health.week(offset: offset - 1).reduce(0) { $0 + $1.steps } / 7
        guard prev > 0 else { return L("خطوة / يوم") }
        let pct = Int((Double(avg - prev) / Double(prev) * 100).rounded())
        let arrow = pct >= 0 ? "▲" : "▼"
        return L("%1$@ %2$@٪ عن الأسبوع اللي قبله", "\(arrow)", "\(Fmt.num(abs(pct)))")
    }

    private func stat(_ title: String, _ value: String, _ sub: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.text2)
            Text(value)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.6), radius: 8)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20, tint: color)
    }
}
