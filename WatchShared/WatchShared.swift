// خطوتك — © 0xF8D
// ملف مشترك بين تطبيق الساعة والكومبلكيشن

import SwiftUI

// MARK: - اللغة والأرقام

enum WLang {
    static let isArabic: Bool = (Bundle.main.preferredLocalizations.first ?? "ar").hasPrefix("ar")
    static let locale = Locale(identifier: isArabic ? "ar_SA" : "en_US")
    static var direction: LayoutDirection { isArabic ? .rightToLeft : .leftToRight }
}

func WL(_ key: String) -> String { NSLocalizedString(key, comment: "") }

func WL(_ key: String, _ args: String...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: args.map { $0 as CVarArg })
}

enum WFmt {
    private static func make(_ maxFraction: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = WLang.locale
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxFraction
        return f
    }
    private static let int0 = make(0)
    private static let dec1 = make(1)

    static func num(_ n: Int) -> String { int0.string(from: NSNumber(value: n)) ?? "\(n)" }
    static func dec(_ x: Double) -> String { dec1.string(from: NSNumber(value: x)) ?? String(format: "%.1f", x) }
    /// 7,960 → ٧٫٩ ألف (مقصوصة لتحت)
    static func thousands(_ n: Int) -> String {
        if n < 1000 { return num(n) }
        return dec(Double(n / 100) / 10) + (WLang.isArabic ? "K" : "K")
    }
    static func percent(_ p: Double) -> String { num(Int((min(max(p, 0), 9.99) * 100).rounded(.down))) + "%" }
}

// MARK: - الثيم (نفس ألوان الجوال)

extension Color {
    init(watchHex hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum WTheme {
    static func accents(_ name: String) -> [Color] {
        let hex: [UInt32]
        switch name {
        case "night": hex = [0x7FE8FF, 0xA66BFF, 0x6A4DFF, 0xE04DFF]
        case "gold": hex = [0xFFE08A, 0xFFC233, 0xE0901A, 0xFFF1B0]
        case "ruby": hex = [0xFF8A9B, 0xFF4F6E, 0xE0213F, 0xFF9A3D]
        case "emerald": hex = [0x3DFFB0, 0x14C38E, 0x0FA0A0, 0xB6FF5C]
        default: hex = [0x22E1FF, 0x3D7BFF, 0x9B5CFF, 0xFF4FD8]
        }
        return hex.map { Color(watchHex: $0) }
    }

    static func surfaces(_ name: String) -> [Color] {
        let hex: [UInt32]
        switch name {
        case "night": hex = [0x08031A, 0x140A30, 0x1E1440]
        case "gold": hex = [0x0F0A03, 0x1E1508, 0x2A2010]
        case "ruby": hex = [0x12030A, 0x24060F, 0x33101C]
        case "emerald": hex = [0x02120D, 0x062019, 0x0D2A20]
        default: hex = [0x030820, 0x081335, 0x0E1C45]
        }
        return hex.map { Color(watchHex: $0) }
    }

    static let water = Color(watchHex: 0x4FC3FF)
    static let flame = Color(watchHex: 0xFF8A3D)
    static let gold = Color(watchHex: 0xFFD066)
}

// MARK: - اللقطة (يكتبها تطبيق الساعة ويقراها الكومبلكيشن)

struct WatchRank: Codable, Hashable, Identifiable {
    var name: String
    var steps: Int
    var me: Bool
    var rank: Int
    var id: Int { rank }
}

struct WatchSnapshot: Codable, Equatable {
    var day: Date
    var steps: Int
    var goal: Int
    var distanceKm: Double
    var kcal: Int
    var floors: Int
    var streak: Int
    var streakReachedToday: Bool
    var theme: String
    var waterMl: Int
    var waterGoal: Int
    var groupName: String
    var ranks: [WatchRank]
    var updated: Date

    static let appGroup = "group.com.f8d.steps"
    static let key = "watchSnapshot1"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static var empty: WatchSnapshot {
        WatchSnapshot(day: Calendar.current.startOfDay(for: Date()), steps: 0, goal: 8_000, distanceKm: 0, kcal: 0,
                      floors: 0, streak: 0, streakReachedToday: false, theme: "neon", waterMl: 0, waterGoal: 2_500,
                      groupName: "", ranks: [], updated: Date())
    }

    static let placeholder = WatchSnapshot(day: Date(), steps: 6_480, goal: 8_000, distanceKm: 4.8, kcal: 260, floors: 3,
                                           streak: 12, streakReachedToday: false, theme: "neon", waterMl: 1_250,
                                           waterGoal: 2_500, groupName: "", ranks: [], updated: Date())

    var progress: Double { Double(steps) / Double(max(goal, 1)) }
    var waterProgress: Double { Double(waterMl) / Double(max(waterGoal, 1)) }
    var isToday: Bool { Calendar.current.isDateInToday(day) }

    /// لو اليوم تغير: نصفر الأرقام ونخلي الهدف والثيم والسلسلة
    func current(at date: Date = Date()) -> WatchSnapshot {
        let cal = Calendar.current
        if cal.isDate(day, inSameDayAs: date) { return self }
        var s = self
        s.day = cal.startOfDay(for: date)
        s.steps = 0; s.distanceKm = 0; s.kcal = 0; s.floors = 0; s.waterMl = 0
        s.ranks = ranks.map { WatchRank(name: $0.name, steps: 0, me: $0.me, rank: $0.rank) }
        let gap = cal.dateComponents([.day], from: cal.startOfDay(for: day), to: cal.startOfDay(for: date)).day ?? 99
        if !(gap == 1 && streakReachedToday) { s.streak = 0 }
        s.streakReachedToday = false
        return s
    }

    static func load() -> WatchSnapshot {
        guard let data = defaults.data(forKey: key),
              let s = try? JSONDecoder().decode(WatchSnapshot.self, from: data) else { return .empty }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { Self.defaults.set(data, forKey: Self.key) }
    }
}
