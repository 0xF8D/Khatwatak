// خطوتك — © 0xF8D
//
// الأيام المتتالية (الستريك): كل يوم توصل فيه هدفك يزيد العداد.
// لو فاتك يوم وعندك تجميد ❄️ ينصرف تلقائي وما تنقطع السلسلة.
// كل جمعة: المجاني ياخذ تجميد واحد (أقصى ٤)، وبلس ياخذ اثنين (أقصى ٨).
// كل شي ينحسب من سجل خطواتك، والتجميد ينحفظ في الجوال.

import SwiftUI

final class StreakStore: ObservableObject {
    static let shared = StreakStore()

    static let freeCap = 4
    static let plusCap = 8
    static let milestones = [3, 7, 14, 30, 60, 100, 365]
    /// السلسلة تنحسب فقط على ١٠٬٠٠٠ خطوة باليوم — ثابت مهما كان هدف المستخدم (عشان ما يصير تلاعب)
    static let target = 10_000

    @Published private(set) var current = 0
    /// تطلع بطاقة مشاركة السلسلة (عند ٣، ٧، ١٤، ٣٠، ٦٠، ١٠٠)
    @Published var shareDay: Int?
    /// السلسلة الحقيقية (current ممكن يكون رقم «وضع العرض» للتصوير)
    private(set) var real = 0
    /// التجميد اللي يطلع (رقم وضع العرض لو مفعّل)
    var shownFreezes: Int { DemoMode.on ? DemoMode.freezes : freezes }
    @Published private(set) var freezes: Int
    /// الأيام اللي انصرف فيها تجميد
    @Published private(set) var frozen: Set<String>

    private let d = UserDefaults.standard
    private var lastSent: Int

    var cap: Int { PlusStore.shared.paidActive ? Self.plusCap : Self.freeCap }
    var weekly: Int { PlusStore.shared.paidActive ? 2 : 1 }

    init() {
        freezes = d.object(forKey: "streakFreezes") as? Int ?? 1
        frozen = Set(d.stringArray(forKey: "streakFrozen") ?? [])
        lastSent = d.object(forKey: "streakSent") as? Int ?? -1
        current = d.integer(forKey: "streakCurrent")
        Self.ensureInstallDay(current: current)
    }

    /// بعد استرجاع النسخة الاحتياطية (السلسلة تنحسب من جديد مع أرقام الصحة)
    func reload() {
        freezes = d.object(forKey: "streakFreezes") as? Int ?? 1
        frozen = Set(d.stringArray(forKey: "streakFrozen") ?? [])
        lastSent = d.object(forKey: "streakSent") as? Int ?? -1
        current = d.integer(forKey: "streakCurrent")
        real = current
    }

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }

    /// يوم تحميل البرنامج: أرضية الستريك والرفع للصدارة.
    /// الستريك ما ينحسب لأيام قبله، وأيام قبله ترفع صفر (ما تطلع في أبطال الأيام).
    static var installDay: Date {
        let cal = AppCalendar.local
        if let s = UserDefaults.standard.string(forKey: "installDay"),
           let dt = keyFormatter.date(from: s) { return cal.startOfDay(for: dt) }
        return cal.startOfDay(for: Date())
    }

    /// يثبّت يوم التحميل أول تشغيل. المستخدم القديم (خلّص التهيئة) ما تنكسر سلسلته الحالية.
    static func ensureInstallDay(current: Int) {
        let ud = UserDefaults.standard
        guard ud.object(forKey: "installDay") == nil else { return }
        let cal = AppCalendar.local
        let today = cal.startOfDay(for: Date())
        let floor = Onboarding.accepted
            ? (cal.date(byAdding: .day, value: -(max(current, 0) + 1), to: today) ?? today)
            : today
        ud.set(key(floor), forKey: "installDay")
    }

    /// بعد استرجاع سلسلة من النسخة الاحتياطية: نرجّع يوم التحميل بقدرها عشان تُحتسب (ما تنكسر).
    static func honorRestoredStreak(_ n: Int) {
        guard n > 0 else { return }
        let cal = AppCalendar.local
        let today = cal.startOfDay(for: Date())
        guard let back = cal.date(byAdding: .day, value: -(n + 1), to: today) else { return }
        if back < installDay { UserDefaults.standard.set(key(back), forKey: "installDay") }
    }

    /// يحسب السلسلة. يستدعى بعد ما ينقرا سجل الصحة كامل (عشان ما نصرف تجميد على أرقام ناقصة)
    /// trusted: صح لما تكون قراءة الصحة كاملة وموثوقة (مو ناقصة لحظة الإقلاع)
    func update(steps: [Date: Int], goal: Int, today: Date, trusted: Bool = true) {
        let cal = AppCalendar.local
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: today) else { return }
        let floor = Self.installDay   // أرضية يوم التحميل: ما نعدّ ولا نصرف تجميد قبلها

        grantFridays(today: today)

        // الأيام اللي خلصت من آخر مرة: نصرف تجميد لو فاتك يوم والسلسلة شغالة.
        // نصرف ونتقدّم بس لو قراءة الصحة موثوقة (كاملة)، عشان ما نصرف تجميد على
        // يوم بياناته ما وصلت بعد (يطلع كأنه مفوّت وهو أصلاً موصول).
        var frozenSet = frozen
        var left = freezes
        if trusted, let doneKey = d.string(forKey: "streakProcessed"),
           let done = Self.keyFormatter.date(from: doneKey).map({ cal.startOfDay(for: $0) }),
           done < yesterday {
            var day = cal.date(byAdding: .day, value: 1, to: done) ?? yesterday
            if day < floor { day = floor }   // ما نصرف تجميد على أيام قبل التحميل
            var guardCount = 0
            while day <= yesterday && guardCount < 60 {
                guardCount += 1
                let k = Self.key(day)
                let reached = (steps[day] ?? 0) >= Self.target
                if !reached && !frozenSet.contains(k) && left > 0,
                   let prev = cal.date(byAdding: .day, value: -1, to: day),
                   prev >= floor,
                   counts(prev, steps: steps, goal: goal, frozen: frozenSet) {
                    frozenSet.insert(k)
                    left -= 1
                    FriendStore.notify(L("❄️ انصرف تجميد"),
                                       L("فاتك هدف أمس، بس سلسلتك ما انقطعت. باقي عندك %1$@ تجميد", "\(Fmt.num(left))"),
                                       id: "freeze-\(k)")
                }
                guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        if trusted { d.set(Self.key(yesterday), forKey: "streakProcessed") }
        if frozenSet != frozen {
            // نخلي آخر ٤٠٠ يوم بس
            let kept = frozenSet.sorted().suffix(400)
            frozen = Set(kept)
            d.set(Array(kept), forKey: "streakFrozen")
        }
        if left != freezes { setFreezes(left) }

        // العد من أمس لورا — نوقف عند يوم التحميل (الستريك خاص بالبرنامج، ما يحسب التاريخ القديم)
        var n = 0
        var day = yesterday
        while n < 5000 && day >= floor && counts(day, steps: steps, goal: goal, frozen: frozen) {
            n += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        if (steps[today] ?? 0) >= Self.target { n += 1 }

        // قراءة الصحة تجي على دفعات لحظة الإقلاع، والناقص منها يقلّل السلسلة بالغلط.
        // السلسلة الحقيقية ما تنقص لرقم بالنص: إما تكبر يوم بيوم، أو تنكسر فعلاً لصفر/واحد.
        // فنقبل أي زيادة دايم (البيانات الناقصة تقلّل بس ما تزيد)، ونقبل الانكسار لصفر/واحد
        // بس لو القراءة موثوقة، وأي نقص لرقم بين ٢ والحالي نتجاهله لأنه بيانات ناقصة.
        let raw = n
        let accepted: Int
        if raw >= current { accepted = raw }
        else if raw <= 1 && trusted { accepted = raw }
        else { accepted = current }

        real = accepted
        StreakSnapshot(days: DemoMode.on ? DemoMode.streak : accepted, reachedToday: (steps[today] ?? 0) >= Self.target, day: today).save()
        if DemoMode.on {
            if current != DemoMode.streak { current = DemoMode.streak }
            sendIfNeeded()
            return
        }
        if accepted != current {
            let old = current
            current = accepted
            d.set(accepted, forKey: "streakCurrent")
            if accepted > old { checkMilestone(accepted) }
            if accepted < old { d.set(0, forKey: "streakMilestone") }
        }
        sendIfNeeded()
    }

    private func counts(_ day: Date, steps: [Date: Int], goal: Int, frozen: Set<String>) -> Bool {
        // السلسلة ثابتة على ١٠٬٠٠٠ خطوة مهما كان الهدف
        (steps[day] ?? 0) >= Self.target || frozen.contains(Self.key(day))
    }

    /// كل جمعة: تجميد (أو اثنين لبلس)
    private func grantFridays(today: Date) {
        let cal = AppCalendar.local
        guard let lastKey = d.string(forKey: "streakGrant"),
              let last = Self.keyFormatter.date(from: lastKey).map({ cal.startOfDay(for: $0) }) else {
            d.set(Self.key(today), forKey: "streakGrant")
            if d.object(forKey: "streakFreezes") == nil { setFreezes(1) }
            return
        }
        guard last < today else { return }
        var add = 0
        var day = cal.date(byAdding: .day, value: 1, to: last) ?? today
        var guardCount = 0
        while day <= today && guardCount < 400 {
            guardCount += 1
            if cal.component(.weekday, from: day) == 6 { add += weekly }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        d.set(Self.key(today), forKey: "streakGrant")
        if add > 0 {
            let new = min(freezes + add, cap)
            if new > freezes {
                setFreezes(new)
                FriendStore.notify(L("❄️ جاك تجميد جديد"),
                                   L("صار عندك %1$@ تجميد. لو فاتك يوم، سلسلتك ما تنقطع", "\(Fmt.num(new))"),
                                   id: "grant-\(Self.key(today))")
            }
        }
    }

    private func setFreezes(_ n: Int) {
        freezes = max(0, min(n, Self.plusCap))
        d.set(freezes, forKey: "streakFreezes")
    }

    private func checkMilestone(_ n: Int) {
        let done = d.integer(forKey: "streakMilestone")
        guard let m = Self.milestones.last(where: { n >= $0 }), m > done else { return }
        d.set(m, forKey: "streakMilestone")
        // أثناء التهيئة (أول استيراد للسجل): نسجّل الوسام بس بدون احتفال ولا بطاقة مشاركة
        // عشان ما يطلع «شارك سلسلتك» فنص المقدمة.
        guard Onboarding.accepted else { return }
        if UIApplication.shared.applicationState == .active {
            HealthStore.shared.celebrateStreak(m)
            // بعد الاحتفال: بطاقة مشاركة
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { self.shareDay = m }
        } else {
            FriendStore.notify("🔥 " + Fmt.streakDays(m) + "!",
                               L("سلسلتك مولعة. كمّل ولا توقف 💪"),
                               id: "streak-\(m)-\(Self.key(Date()))")
        }
    }

    /// نرسل السلسلة للسيرفر (عشان تطلع جنب اسمك في القروب والصدارة)
    func sendIfNeeded() {
        let f = FriendStore.shared
        guard real != lastSent, Cloud.isConfigured, f.consented, f.hasName else { return }
        let value = real
        Task {
            do {
                _ = try await Cloud.call("darbak_set_streak", f.auth().merging(["p_streak": value]) { _, n in n })
                await MainActor.run {
                    self.lastSent = value
                    self.d.set(value, forKey: "streakSent")
                }
            } catch {}
        }
    }

    /// أطول سلسلة بين تاريخين (لملخص الشهر)
    func longest(from start: Date, to end: Date, steps: [Date: Int], goal: Int) -> Int {
        let cal = AppCalendar.local
        var best = 0, run = 0
        var day = start
        while day < end {
            if counts(day, steps: steps, goal: goal, frozen: frozen) {
                run += 1
                best = max(best, run)
            } else {
                run = 0
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return best
    }

    /// كم باقي على الجمعة الجاية
    var daysToFriday: Int {
        let w = AppCalendar.local.component(.weekday, from: Date())
        let n = (6 - w + 7) % 7
        return n == 0 ? 7 : n
    }
}

// MARK: - مستطيل الستريك (في الرئيسية)

struct StreakChip: View {
    @ObservedObject private var streak = StreakStore.shared
    @State private var open = false

    var body: some View {
        Button {
            Haptics.tap()
            open = true
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    Text("🔥").font(.system(size: 15))
                    Text(Fmt.num(streak.current))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text("❄️ \(Fmt.num(streak.shownFreezes))")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.cyan)
            }
            .frame(minWidth: 40)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Palette.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Palette.orange.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) {
            StreakSheet()
                .appEnvironment()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

struct StreakSheet: View {
    @ObservedObject private var streak = StreakStore.shared
    @ObservedObject private var plus = PlusStore.shared
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var settings: AppSettings
    @State private var showPlus = false
    @State private var showShare = false

    var body: some View {
        let reachedToday = health.todaySteps >= StreakStore.target
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 14) {
                    Text("🔥")
                        .font(.system(size: 64))
                        .padding(.top, 26)
                    Text(Fmt.streakDays(streak.current))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(reachedToday ? L("وصلت ١٠٬٠٠٠ خطوة اليوم ✓ السلسلة محسوبة") :
                            L("باقيلك %1$@ خطوة اليوم عشان تزيد السلسلة", "\(Fmt.num(max(StreakStore.target - health.todaySteps, 0)))"))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(reachedToday ? Palette.green : Palette.text2)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 12) {
                        Text("❄️").font(.system(size: 30))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L("عندك %1$@ من %2$@ تجميد", "\(Fmt.num(streak.shownFreezes))", "\(Fmt.num(streak.cap))"))
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(L("لو فاتك يوم، ينصرف تجميد تلقائي وما تنقطع سلسلتك. الجاي بعد %1$@ يوم (الجمعة)", "\(Fmt.num(streak.daysToFriday))"))
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .glassCard(tint: Palette.cyan)

                    if !plus.paidActive {
                        Button {
                            showPlus = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "crown.fill")
                                    .foregroundStyle(Palette.gold)
                                Text(L("مع بلس: تجميدين كل جمعة، ولين ٨ تجميدات"))
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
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

                    if streak.current >= 2 {
                        Button {
                            showShare = true
                        } label: {
                            Label(L("شارك سلسلتك"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.orange, Palette.pink]))
                    }

                    Text(L("السلسلة تنحسب على ١٠٬٠٠٠ خطوة باليوم (مهما كان هدفك)"))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 18)
                .screenWidth()
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusOffer(feature: L("تجميد السلسلة"), icon: "snowflake",
                      perk: L("تجميدين كل جمعة، ولين ٨ تجميدات تحمي سلسلتك")).appEnvironment()
        }
        .sheet(isPresented: $showShare) {
            StreakShareSheet(days: streak.current)
                .appEnvironment()
                .presentationDetents([.large])
        }
    }
}

/// 🔥١٢ صغيرة جنب الاسم
struct StreakBadge: View {
    let days: Int

    var body: some View {
        if days > 0 {
            Text("🔥\(Fmt.num(days))")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.orange)
                .lineLimit(1)
                .fixedSize()
        }
    }
}


// MARK: - وضع العرض (للأدمن: يغير أرقام الستريك مؤقت عشان التصوير)

enum DemoMode {
    private static let d = UserDefaults.standard
    /// مطفي في نسخ النشر (كان للتصوير بس)
    static var on: Bool {
        get { false }
        set { d.removeObject(forKey: "demoOn") }
    }
    static var streak: Int {
        get { d.object(forKey: "demoStreak") as? Int ?? 67 }
        set { d.set(newValue, forKey: "demoStreak") }
    }
    static var steps: Int {
        get { d.integer(forKey: "demoSteps") }
        set { d.set(newValue, forKey: "demoSteps") }
    }
    static var freezes: Int {
        get { d.object(forKey: "demoFreezes") as? Int ?? 4 }
        set { d.set(newValue, forKey: "demoFreezes") }
    }
}
