// خطوتك — © 0xF8D
// ملف مشترك بين التطبيق والويدجت

import SwiftUI
import ActivityKit
import WidgetKit

// MARK: - الألوان

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// ثيمات التطبيق (نيون للكل، والباقي لمشتركين بلس)
enum AppTheme: String, CaseIterable, Identifiable {
    case neon, night, gold, ruby, emerald

    var id: String { rawValue }

    /// الثيم الحالي (التطبيق والويدجت يقرونه من App Group)
    static var active: AppTheme = AppTheme(rawValue: SharedStore.defaults.string(forKey: "appTheme") ?? "") ?? .neon

    var title: String {
        switch self {
        case .neon: return L("نيون")
        case .gold: return L("ذهبي")
        case .ruby: return L("ياقوتي")
        case .emerald: return L("زمردي")
        case .night: return L("ليلي")
        }
    }

    /// خلفية فوق، خلفية تحت، كرت، كرت غامق
    var surfaces: [UInt32] {
        switch self {
        case .neon: return [0x030820, 0x081335, 0x0E1C45, 0x09142F]
        case .night: return [0x08031A, 0x140A30, 0x1E1440, 0x130B2A]
        case .gold: return [0x0F0A03, 0x1E1508, 0x2A2010, 0x1A1309]
        case .ruby: return [0x12030A, 0x24060F, 0x33101C, 0x200912]
        case .emerald: return [0x02120D, 0x062019, 0x0D2A20, 0x081C15]
        }
    }

    /// ألوان الدروع (٧، ٨، ٩، ١٠ آلاف) لكل ثيم
    func tierColors(_ i: Int) -> [UInt32] {
        let t: [[UInt32]]
        switch self {
        case .neon: t = [[0x22E1FF, 0x1E8BFF], [0x4D8BFF, 0x6A4DFF], [0xA66BFF, 0xD04DFF], [0xFF4FD8, 0xFF7A45]]
        case .night: t = [[0x7FE8FF, 0x4DA6FF], [0x8F8BFF, 0x6A4DFF], [0xA66BFF, 0xC24DFF], [0xE04DFF, 0xFF6BB5]]
        case .gold: t = [[0xFFF1B0, 0xFFD066], [0xFFE08A, 0xFFC233], [0xFFC233, 0xE0901A], [0xFFB347, 0xD9691A]]
        case .ruby: t = [[0xFFB0BC, 0xFF7A8A], [0xFF8A9B, 0xFF4F6E], [0xFF4F6E, 0xE0213F], [0xFF9A3D, 0xE0213F]]
        case .emerald: t = [[0xB6FF5C, 0x5CE68A], [0x7DFFC9, 0x3DFFB0], [0x3DFFB0, 0x14C38E], [0x2EE6D6, 0x0FA0A0]]
        }
        return t[min(max(i, 0), 3)]
    }

    /// ألوان الحلقة والأزرار (الأول هو اللون الأساسي)
    var accents: [UInt32] {
        switch self {
        case .neon: return [0x22E1FF, 0x3D7BFF, 0x9B5CFF, 0xFF4FD8]
        case .night: return [0x7FE8FF, 0xA66BFF, 0x6A4DFF, 0xE04DFF]
        case .gold: return [0xFFE08A, 0xFFC233, 0xE0901A, 0xFFF1B0]
        case .ruby: return [0xFF8A9B, 0xFF4F6E, 0xE0213F, 0xFF9A3D]
        case .emerald: return [0x3DFFB0, 0x14C38E, 0x0FA0A0, 0xB6FF5C]
        }
    }
}

/// الألوان (تتغير مع الثيم)
enum Palette {
    static var bgTop: Color { Color(hex: AppTheme.active.surfaces[0]) }
    static var bgBottom: Color { Color(hex: AppTheme.active.surfaces[1]) }
    static var card: Color { Color(hex: AppTheme.active.surfaces[2]) }
    static var cardDeep: Color { Color(hex: AppTheme.active.surfaces[3]) }

    static var cyan: Color { Color(hex: AppTheme.active.accents[0]) }
    static var blue: Color { Color(hex: AppTheme.active.accents[1]) }
    static var violet: Color { Color(hex: AppTheme.active.accents[2]) }
    static var pink: Color { Color(hex: AppTheme.active.accents[3]) }
    static let orange = Color(hex: 0xFF8A3D)
    static let green = Color(hex: 0x3DFFB0)

    static let goldLight = Color(hex: 0xFFF1B0)
    static let gold = Color(hex: 0xFFD066)
    static let goldDeep = Color(hex: 0xD99117)

    static let text2 = Color.white.opacity(0.62)
    static let text3 = Color.white.opacity(0.4)

    static var ring: [Color] { [cyan, blue, violet, pink] }
}

// MARK: - الوقت (حسب توقيت جوال الشخص، اليوم يبدأ ١٢ الليل)

enum AppCalendar {
    static let local: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        c.firstWeekday = 1
        c.locale = AppLang.locale
        return c
    }()

    static func startOfToday() -> Date { local.startOfDay(for: Date()) }
}

// MARK: - اللغة (عربي أو إنجليزي حسب الجوال، أو حسب اختيارك في الإعدادات)

enum AppLang {
    static let isArabic: Bool = (Bundle.main.preferredLocalizations.first ?? "ar").hasPrefix("ar")
    static let locale = Locale(identifier: isArabic ? "ar_SA" : "en_US")
    static var direction: LayoutDirection { isArabic ? .rightToLeft : .leftToRight }
}

/// نص مترجم
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// نص مترجم فيه أرقام أو أسماء (%1$@ %2$@ ...)
func L(_ key: String, _ args: String...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: args.map { $0 as CVarArg })
}

// MARK: - تنسيق الأرقام والتواريخ

enum Fmt {
    static var locale: Locale { AppLang.locale }

    private static func numberFormatter(maxFraction: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = locale
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxFraction
        return f
    }

    private static let int0 = numberFormatter(maxFraction: 0)
    private static let dec1 = numberFormatter(maxFraction: 1)

    static func num(_ n: Int) -> String {
        int0.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /// «يوم واحد» / «يومين ورا بعض» / «٣ أيام ورا بعض» / «١١ يوم ورا بعض»
    static func streakDays(_ n: Int) -> String {
        if !AppLang.isArabic { return n == 1 ? "1 day" : "\(num(n)) days in a row" }
        switch n {
        case 1: return "يوم واحد"
        case 2: return "يومين ورا بعض"
        default:
            let r = n % 100
            return (n >= 3 && r >= 3 && r <= 10) ? "\(num(n)) أيام ورا بعض" : "\(num(n)) يوم ورا بعض"
        }
    }

    /// الكلمة بدون الرقم (للبطاقات اللي الرقم فيها منفصل)
    static func streakUnit(_ n: Int) -> String {
        if !AppLang.isArabic { return n == 1 ? "day" : "days in a row" }
        switch n {
        case 1: return "يوم"
        case 2: return "يومين"
        default:
            let r = n % 100
            return (n >= 3 && r >= 3 && r <= 10) ? "أيام ورا بعض" : "يوم ورا بعض"
        }
    }

    static func num(_ x: Double) -> String {
        int0.string(from: NSNumber(value: x.rounded())) ?? "\(Int(x.rounded()))"
    }

    static func dec(_ x: Double) -> String {
        dec1.string(from: NSNumber(value: x)) ?? String(format: "%.1f", x)
    }

    /// 7,960 → "٧٫٩" (بالآلاف، مقصوصة لتحت عشان ما توحي إنك وصلت 8)
    static func thousands(_ n: Int) -> String {
        if n < 1000 { return num(n) }
        return dec(Double(n / 100) / 10)
    }

    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = AppCalendar.local
        f.timeZone = .autoupdatingCurrent
        f.locale = locale
        f.dateFormat = format
        return f
    }

    private static let longDay = make(AppLang.isArabic ? "EEEE، d MMMM yyyy" : "EEEE, d MMMM yyyy")
    private static let shortDay = make("EEE")
    private static let dayMonthF = make("d MMMM")
    private static let timeF = make("h:mm a")

    static func longDate(_ d: Date) -> String { longDay.string(from: d) }
    static func weekday(_ d: Date) -> String { shortDay.string(from: d) }
    private static let monthYearF = make("MMMM yyyy")
    static func monthYear(_ d: Date) -> String { monthYearF.string(from: d) }
    /// أسماء الشهور مختصرة (للرسم السنوي)
    static var shortMonths: [String] {
        if AppLang.isArabic { return (1...12).map { num($0) } }
        let f = make("MMM")
        let cal = AppCalendar.local
        return (1...12).map { m in
            let d = cal.date(from: DateComponents(year: 2026, month: m, day: 1)) ?? Date()
            return f.string(from: d)
        }
    }
    static func dayMonth(_ d: Date) -> String { dayMonthF.string(from: d) }
    private static let dayMonthYearF = make("d MMMM yyyy")
    static func dayMonthYear(_ d: Date) -> String { dayMonthYearF.string(from: d) }
    static func time(_ d: Date) -> String { timeF.string(from: d) }
}

// MARK: - الدروع

struct BadgeTier: Identifiable {
    let steps: Int
    /// ترتيب الدرع (٠ = ٧ آلاف … ٣ = ١٠ آلاف)
    let index: Int
    var id: Int { steps }
    var label: String { "\(steps / 1000)K" }
    /// ألوان الدرع تتبع الثيم
    var colors: [Color] { AppTheme.active.tierColors(index).map { Color(hex: $0) } }
    var primary: Color { colors[0] }
    var secondary: Color { colors[1] }
    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let all: [BadgeTier] = [
        BadgeTier(steps: 7_000, index: 0),
        BadgeTier(steps: 8_000, index: 1),
        BadgeTier(steps: 9_000, index: 2),
        BadgeTier(steps: 10_000, index: 3)
    ]

    static func tier(_ steps: Int) -> BadgeTier? { all.first { $0.steps == steps } }
    static func highest(for steps: Int) -> BadgeTier? { all.last { steps >= $0.steps } }
    static func next(after steps: Int) -> BadgeTier? { all.first { $0.steps > steps } }
}

// MARK: - بيانات الويدجت (تنحفظ في App Group)

enum SharedStore {
    static let appGroup = "group.com.f8d.steps"
    static let snapshotKey = "stepsSnapshot2"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
}

/// السلسلة للويدجت (شاشة القفل)
struct StreakSnapshot: Codable, Equatable {
    var days: Int
    var reachedToday: Bool
    var day: Date

    static let key = "streakSnapshot"

    static func load() -> StreakSnapshot? {
        guard let data = SharedStore.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(StreakSnapshot.self, from: data)
    }

    func save() {
        guard StreakSnapshot.load() != self, let data = try? JSONEncoder().encode(self) else { return }
        SharedStore.defaults.set(data, forKey: StreakSnapshot.key)
        WidgetCenter.shared.reloadTimelines(ofKind: "DarbakStreak")
    }

    /// السلسلة لليوم المطلوب: لو اليوم جديد ولسى ما وصلت، تبقى سلسلة أمس؛ لو فاتك يوم أكثر، صفر
    func days(at date: Date) -> Int {
        let cal = AppCalendar.local
        let today = cal.startOfDay(for: date)
        if today == day { return days }
        let gap = cal.dateComponents([.day], from: day, to: today).day ?? 99
        return gap == 1 && reachedToday ? days : 0
    }
}

struct StepsSnapshot: Codable {
    var day: Date
    var steps: Int
    var goal: Int
    var distanceKm: Double
    var kcal: Int
    var floors: Int
    var level: Int
    var updated: Date

    var progress: Double { min(Double(steps) / Double(max(goal, 1)), 1) }

    static let placeholder = StepsSnapshot(day: Date(), steps: 6_480, goal: 8_000, distanceKm: 4.8,
                                           kcal: 260, floors: 3, level: 7, updated: Date())

    static func load() -> StepsSnapshot? {
        guard let data = SharedStore.defaults.data(forKey: SharedStore.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(StepsSnapshot.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            SharedStore.defaults.set(data, forKey: SharedStore.snapshotKey)
        }
    }

    /// نسخة فاضية ليوم جديد (نحتفظ بالهدف والمستوى)
    func resetting(for day: Date) -> StepsSnapshot {
        StepsSnapshot(day: AppCalendar.local.startOfDay(for: day), steps: 0, goal: goal,
                      distanceKm: 0, kcal: 0, floors: 0, level: level, updated: day)
    }
}

// MARK: - ويدجت القروب (للمشترك)

struct GroupSnapshot: Codable {
    var plus: Bool
    var groupName: String
    var myRank: Int
    var count: Int
    var mySteps: Int
    var aheadName: String?
    var gap: Int
    var behindName: String?
    var behindGap: Int
    var updated: Date

    static let key = "groupSnapshot1"

    static let placeholder = GroupSnapshot(plus: true, groupName: L("قروب الاستراحة"), myRank: 2, count: 8, mySteps: 9_400,
                                           aheadName: L("فلان"), gap: 1_200, behindName: L("سعود"), behindGap: 800, updated: Date())

    static func load() -> GroupSnapshot? {
        guard let data = SharedStore.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(GroupSnapshot.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            SharedStore.defaults.set(data, forKey: Self.key)
        }
    }
}

// MARK: - وضع المشي (Live Activity)

struct WalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var steps: Int
        var goal: Int
        var distanceKm: Double
    }
    var startedAt: Date
}
