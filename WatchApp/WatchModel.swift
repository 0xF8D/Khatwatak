// خطوتك — © 0xF8D
// الساعة: تقرا خطواتك من الصحة، وتاخذ الهدف والثيم والقروب والموية من الجوال

import SwiftUI
import HealthKit
import WatchConnectivity
import WidgetKit
import WatchKit

final class WatchModel: NSObject, ObservableObject {
    static let shared = WatchModel()

    @Published private(set) var snap: WatchSnapshot = WatchSnapshot.load().current()
    @Published private(set) var phoneLinked = false

    private let health = HKHealthStore()
    private var observing = false
    /// أرقام الساعة نفسها (الصحة) وأرقام الجوال: ناخذ الأكبر
    private var watchNumbers = (steps: 0, km: 0.0, kcal: 0, floors: 0)
    private var phoneNumbers = (steps: 0, km: 0.0, kcal: 0, floors: 0, day: Date.distantPast)
    /// موية الجوال، وكم أرسلت الساعة اليوم، وكم وصل الجوال منها
    private var phoneWater = 0
    private var phoneAck = 0
    private var sentWater: Int {
        get { WatchSnapshot.defaults.string(forKey: "water.sentDay") == Self.dayKey() ? WatchSnapshot.defaults.integer(forKey: "water.sent") : 0 }
        set {
            WatchSnapshot.defaults.set(Self.dayKey(), forKey: "water.sentDay")
            WatchSnapshot.defaults.set(newValue, forKey: "water.sent")
        }
    }
    static func dayKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: الصحة

    private var types: Set<HKObjectType> {
        Set([HKQuantityTypeIdentifier.stepCount, .distanceWalkingRunning, .activeEnergyBurned, .flightsClimbed]
            .compactMap { HKObjectType.quantityType(forIdentifier: $0) })
    }

    func start() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        health.requestAuthorization(toShare: nil, read: types) { [weak self] _, _ in
            self?.observe()
            self?.refresh()
        }
    }

    private func observe() {
        guard !observing, let steps = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        observing = true
        let q = HKObserverQuery(sampleType: steps, predicate: nil) { [weak self] _, done, _ in
            self?.refresh { done() }
        }
        health.execute(q)
        health.enableBackgroundDelivery(for: steps, frequency: .immediate) { _, _ in }
    }

    func refresh(_ done: (() -> Void)? = nil) {
        let start = Calendar.current.startOfDay(for: Date())
        let group = DispatchGroup()
        var steps = 0, km = 0.0, kcal = 0, floors = 0
        func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ set: @escaping (Double) -> Void) {
            guard let t = HKQuantityType.quantityType(forIdentifier: id) else { return }
            group.enter()
            let p = HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)
            let q = HKStatisticsQuery(quantityType: t, quantitySamplePredicate: p, options: .cumulativeSum) { _, r, _ in
                set(r?.sumQuantity()?.doubleValue(for: unit) ?? 0)
                group.leave()
            }
            health.execute(q)
        }
        sum(.stepCount, .count()) { steps = Int($0) }
        sum(.distanceWalkingRunning, .meterUnit(with: .kilo)) { km = $0 }
        sum(.activeEnergyBurned, .kilocalorie()) { kcal = Int($0) }
        sum(.flightsClimbed, .count()) { floors = Int($0) }
        group.notify(queue: .main) { [weak self] in
            guard let self else { done?(); return }
            self.watchNumbers = (steps, km, kcal, floors)
            self.rebuild()
            done?()
        }
    }

    // MARK: الموية

    func addWater(_ ml: Int = 250) {
        sentWater += ml
        var s = snap.current()
        s.waterMl += ml
        publish(s)
        WKInterfaceDevice.current().play(s.waterMl >= s.waterGoal && s.waterMl - ml < s.waterGoal ? .success : .click)
        let msg: [String: Any] = ["water": ml, "day": Self.dayKey()]
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        if session.isReachable {
            session.sendMessage(msg, replyHandler: nil) { _ in session.transferUserInfo(msg) }
        } else {
            session.transferUserInfo(msg)
        }
    }

    // MARK: التجميع

    private func rebuild() {
        var s = snap.current()
        let sameDay = Calendar.current.isDate(phoneNumbers.day, inSameDayAs: Date())
        s.steps = max(watchNumbers.steps, sameDay ? phoneNumbers.steps : 0)
        s.distanceKm = max(watchNumbers.km, sameDay ? phoneNumbers.km : 0)
        s.kcal = max(watchNumbers.kcal, sameDay ? phoneNumbers.kcal : 0)
        s.floors = max(watchNumbers.floors, sameDay ? phoneNumbers.floors : 0)
        if let i = s.ranks.firstIndex(where: { $0.me }), s.steps > s.ranks[i].steps {
            s.ranks[i].steps = s.steps
            let sorted = s.ranks.sorted { $0.steps > $1.steps }
            s.ranks = sorted.enumerated().map { WatchRank(name: $1.name, steps: $1.steps, me: $1.me, rank: $0 + 1) }
        }
        publish(s)
    }

    private func publish(_ s: WatchSnapshot) {
        let old = snap
        var s = s
        s.updated = Date()
        snap = s
        s.save()
        if old.steps / 100 != s.steps / 100 || old.goal != s.goal || old.theme != s.theme
            || old.streak != s.streak || old.waterMl != s.waterMl || !Calendar.current.isDate(old.day, inSameDayAs: s.day) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func apply(context c: [String: Any]) {
        guard !c.isEmpty else { return }
        var s = snap.current()
        if let g = c["goal"] as? Int, g > 0 { s.goal = g }
        if let t = c["theme"] as? String { s.theme = t }
        if let n = c["streak"] as? Int { s.streak = n }
        if let r = c["streakReached"] as? Bool { s.streakReachedToday = r }
        if let wg = c["waterGoal"] as? Int, wg > 0 { s.waterGoal = wg }
        let day = (c["day"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? .distantPast
        if Calendar.current.isDate(day, inSameDayAs: Date()) {
            phoneWater = c["water"] as? Int ?? 0
            phoneAck = c["watchWater"] as? Int ?? 0
            s.waterMl = phoneWater + max(sentWater - phoneAck, 0)
            phoneNumbers = (c["steps"] as? Int ?? 0, c["km"] as? Double ?? 0, c["kcal"] as? Int ?? 0,
                            c["floors"] as? Int ?? 0, day)
        }
        s.groupName = c["groupName"] as? String ?? ""
        if let data = c["ranks"] as? Data, let r = try? JSONDecoder().decode([WatchRank].self, from: data) {
            s.ranks = r
        } else {
            s.ranks = []
        }
        snap = s
        rebuild()
    }
}

extension WatchModel: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let c = session.receivedApplicationContext
        DispatchQueue.main.async {
            self.phoneLinked = state == .activated
            self.apply(context: c)
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext c: [String: Any]) {
        DispatchQueue.main.async { self.apply(context: c) }
    }
}
