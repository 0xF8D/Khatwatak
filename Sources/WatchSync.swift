// خطوتك — © 0xF8D
//
// ربط الساعة: نرسل لها الهدف والثيم والسلسلة والموية وترتيب القروب،
// وهي ترسل لنا الموية اللي تنضاف منها (+٢٥٠ مل).

import Foundation
import WatchConnectivity

/// ترتيب القروب للساعة (نفس شكل WatchRank في تطبيق الساعة)
struct WatchRankItem: Codable {
    var name: String
    var steps: Int
    var me: Bool
    var rank: Int
}

final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()

    private var groupName = ""
    private var ranks: [WatchRankItem] = []
    private var pending: DispatchWorkItem?
    private let d = UserDefaults.standard

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// ترتيب القروب المختار (من نفس مكان ويدجت القروب)
    func setGroup(name: String, ranks: [WatchRankItem]) {
        groupName = name
        self.ranks = ranks
        push()
    }

    /// نرسل آخر الأرقام (نجمع التحديثات المتتالية في وحدة)
    func push() {
        DispatchQueue.main.async {
            self.pending?.cancel()
            let w = DispatchWorkItem { [weak self] in self?.send() }
            self.pending = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: w)
        }
    }

    private static func dayKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// كم مل وصلنا من الساعة اليوم (عشان الساعة تعرف وش وصل)
    private var watchWater: Int {
        get { d.string(forKey: "watch.waterDay") == Self.dayKey() ? d.integer(forKey: "watch.water") : 0 }
        set {
            d.set(Self.dayKey(), forKey: "watch.waterDay")
            d.set(newValue, forKey: "watch.water")
        }
    }

    private func send() {
        let s = WCSession.default
        guard WCSession.isSupported(), s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        let today = AppCalendar.startOfToday()
        let steps = StepsSnapshot.load()
        let streak = StreakSnapshot.load()
        let water = WaterStore.shared
        water.refreshDay()
        var c: [String: Any] = [
            "day": today.timeIntervalSince1970,
            "goal": AppSettings.shared.goal,
            "theme": AppTheme.active.rawValue,
            "streak": streak?.days(at: Date()) ?? 0,
            "streakReached": streak.map { AppCalendar.local.isDate($0.day, inSameDayAs: today) && $0.reachedToday } ?? false,
            "water": water.total,
            "waterGoal": water.goal,
            "watchWater": watchWater,
            "groupName": groupName
        ]
        if let st = steps, AppCalendar.local.isDate(st.day, inSameDayAs: today) {
            c["steps"] = st.steps
            c["km"] = st.distanceKm
            c["kcal"] = st.kcal
            c["floors"] = st.floors
        }
        if !ranks.isEmpty, let data = try? JSONEncoder().encode(Array(ranks.prefix(10))) {
            c["ranks"] = data
        }
        try? s.updateApplicationContext(c)
    }

    // MARK: من الساعة

    private func handle(_ m: [String: Any]) {
        guard let ml = m["water"] as? Int, ml > 0, ml <= 1_000,
              (m["day"] as? String) == Self.dayKey() else { return }
        DispatchQueue.main.async {
            WaterStore.shared.add(ml)
            self.watchWater += ml
            self.push()
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { handle(message) }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { handle(userInfo) }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if state == .activated { push() }
    }
    func sessionWatchStateDidChange(_ session: WCSession) { push() }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}
