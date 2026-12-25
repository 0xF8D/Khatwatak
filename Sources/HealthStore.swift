// خطوتك — © 0xF8D
//
// مصادر الخطوات:
// 1) HealthKit: السجل الكامل (الجوال + الساعة) — يتحدث على دفعات
// 2) CoreMotion (عداد الجوال): تحديث مباشر كل ثانيتين وأنت تمشي
// الأيام الماضية: رقم الصحة هو المعتمد (نفس اللي يطلع في تطبيق صحتي، يدمج الجوال والساعة
// بدون تكرار). عداد الجوال بس احتياط لو الصحة ما عندها شي لذاك اليوم.
// اليوم: ناخذ الأكبر بين الصحة والعداد المباشر عشان الرقم ما يتأخر.
//
// السجل يتقرا من جديد كل ما تفتح التطبيق، وكل ما الصحة تقول فيه بيانات جديدة
// (مثلا الساعة زامنت متأخر)، وأول ما ينفتح قفل الجوال لو القراية فشلت وهو مقفول.

import Foundation
import HealthKit
import CoreMotion
import WidgetKit
import Combine
import UIKit
import SwiftUI

struct DayStat: Identifiable {
    let date: Date
    let steps: Int
    let isFuture: Bool
    var id: Date { date }
}

/// حالة وصول التطبيق لبيانات الصحة
enum HealthAccess {
    case checking
    case ok
    case unavailable   // الجهاز ما فيه الصحة (مثل بعض الآيبادات)
    case blocked       // برنامج التثبيت شال صلاحية الصحة من التطبيق
    case noHistory     // الصحة ما رجعت أي شي (غالبا الإذن مقفل) والجوال عنده خطوات
}

struct DayExtras {
    var distanceKm: Double
    var kcal: Int
    var floors: Int
}

/// احتفال يطلع فوق التطبيق: درع جديد، مستوى جديد، أو تحدي خلص
struct CelebrationEvent: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let subtitle: String
    let colors: [Color]
    let label: String
    var symbol: String? = nil
    /// احتفال مستوى: نرسم حجر الرتبة
    var gemLevel: Int? = nil

    static func badge(_ tier: BadgeTier) -> CelebrationEvent {
        CelebrationEvent(title: L("كفو! جاك درع جديد"), subtitle: L("وصلت %1$@ خطوة يا وحش 🔥", "\(Fmt.num(tier.steps))"),
                         colors: tier.colors, label: tier.label)
    }

    static func level(_ level: Int) -> CelebrationEvent {
        let rank = Rank.of(level: level)
        return CelebrationEvent(title: L("مبروك! المستوى الجديد"), subtitle: L("صرت مستوى %1$@ · %2$@", "\(Fmt.num(level))", "\(rank.title)"),
                                colors: rank.colors, label: Fmt.num(level), gemLevel: level)
    }

    static func streak(_ days: Int) -> CelebrationEvent {
        CelebrationEvent(title: Fmt.streakDays(days) + "! 🔥", subtitle: L("سلسلتك مولعة، كمّل ولا توقف"),
                         colors: [Palette.orange, Palette.pink], label: "", symbol: "flame.fill")
    }

    static func challenge(_ c: Challenge) -> CelebrationEvent {
        CelebrationEvent(title: L("خلصت تحدي!"), subtitle: "\(c.title) · +\(Fmt.num(c.xp)) XP",
                         colors: [Palette.green, Palette.cyan], label: "", symbol: "flag.checkered")
    }
}

final class HealthStore: ObservableObject {
    static let shared = HealthStore()

    @Published private(set) var steps: [Date: Int] = [:]
    @Published private(set) var now = Date()
    @Published private(set) var isLoading = true
    @Published private(set) var errorMessage: String?
    /// رد iOS على طلب إذن الصحة (لو فيه خطأ): يوضح السبب بالضبط
    @Published private(set) var authError: String?
    @Published private(set) var access: HealthAccess = .checking
    @Published private(set) var progress = ProgressState.empty
    @Published private(set) var liveDistanceM = 0.0
    @Published private(set) var liveFloors = 0
    @Published private(set) var hkDistanceKm = 0.0
    @Published private(set) var hkKcal = 0.0
    @Published private(set) var hkFloors = 0
    @Published private(set) var celebration: CelebrationEvent?

    private let settings = AppSettings.shared
    private let store = HKHealthStore()
    private let stepType = HKQuantityType(.stepCount)
    /// نستثني الخطوات المُدخلة يدويًا في تطبيق «الصحة» (ضد الغش) — نحسب بس خطوات الجوال/الساعة الحقيقية
    private static let notUserEntered = NSCompoundPredicate(notPredicateWithSubpredicate:
        HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyWasUserEntered,
                                    operatorType: .equalTo, value: NSNumber(value: true)))
    private let livePedometer = CMPedometer()
    private let historyPedometer = CMPedometer()
    /// سؤال إذن الحركة ما يطلع إلا من صفحة اللياقة في التهيئة. غير كذا ما نشغّل العدّاد لو الإذن ما تحدّد.
    private var motionPromptAllowed = false

    private var hkSteps: [Date: Int] = [:]
    private var pedSteps: [Date: Int] = [:]
    /// أيام محفوظة في الجوال (من العداد أو من ملف الصحة اللي استوردته)
    private var archive: [Date: Int] = StepArchive.load()
    private var liveDay = Date.distantPast
    private var liveSteps = 0
    /// أعلى رقم طلع لك اليوم (الرقم ما ينزل وأنت تمشي)
    private var shownToday = 0
    private var shownDay = Date.distantPast
    private var activeDay = Date.distantPast
    private var collectionQuery: HKStatisticsCollectionQuery?
    private var queryGeneration = 0
    private var queryFailed = false
    private var lastRecentRefresh = Date.distantPast
    private var healthReady = false
    private var hkAnswered = false
    private var authFailed = false
    /// صار فيه مرة قراءة ناجحة من الصحة. أبل ما تشيل إذن القراءة بصمت، فبعدها أي
    /// قراءة فاضية (جوال مقفول/إقلاع بارد) مؤقتة — ما نشيل الربط ولا نطلع البطاقة.
    private var healthWasOk = UserDefaults.standard.bool(forKey: "healthWasOk")
    private var observerStarted = false
    private var started = false
    private var lastExtras = Date.distantPast
    private var lastWidgetPush = Date.distantPast
    private var lastWidgetSteps = -1
    private var baselineUntil = Date.distantFuture
    private var lastThousand = 0
    private var milestoneDay = Date.distantPast
    private let engine = ProgressEngine()
    private var celebrationQueue: [CelebrationEvent] = []
    private var bag = Set<AnyCancellable>()

    private var readTypes: Set<HKObjectType> {
        [HKQuantityType(.stepCount),
         HKQuantityType(.distanceWalkingRunning),
         HKQuantityType(.activeEnergyBurned),
         HKQuantityType(.flightsClimbed),
         // لتعبئة صفحة «تجهيز» تلقائيًا (الوزن/الطول/الجنس/العمر)
         HKQuantityType(.bodyMass),
         HKQuantityType(.height),
         HKCharacteristicType(.biologicalSex),
         HKCharacteristicType(.dateOfBirth)]
    }

    init() {
        settings.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.settingsChanged() }
            }
            .store(in: &bag)

        // الصحة مشفرة والجوال مقفول: لو القراية فشلت نعيدها أول ما ينفتح القفل
        NotificationCenter.default
            .publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.reloadHealth() }
            }
            .store(in: &bag)
    }

    /// يعيد قراءة الصحة: السجل كامل لو آخر قراية فشلت، وإلا آخر أسبوعين بس (أخف)
    func reloadHealth(full: Bool = false) {
        guard healthReady else { return }
        if full || queryFailed || hkSteps.isEmpty {
            startQuery()
        } else {
            refreshRecent()
        }
        refreshExtras()
    }

    // MARK: - Start

    func start() {
        guard !started else { return }
        started = true
        activeDay = today
        baselineUntil = Date().addingTimeInterval(4)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
            self?.checkMilestones()
        }

        // إذن الحركة ينطلب فقط في التهيئة (صفحة اللياقة). خارجها: لو ما تحدّد الإذن بعد،
        // ما نسأل المستخدم كل ما يفتح التطبيق — نعتمد على «صحتي». لو سبق سمح/رفض نكمّل عادي.
        if CMPedometer.authorizationStatus() != .notDetermined {
            startPedometer()
            loadPedometerHistory()
        }

        guard HKHealthStore.isHealthDataAvailable() else {
            isLoading = false
            access = .unavailable
            recompute()
            return
        }
        requestHealth()
    }

    /// صفحة اللياقة في التهيئة: يطلب إذن الحركة فقط (سؤال «الحركة واللياقة»)
    /// ويرجّع done بعد ما يرد المستخدم (أو بعد ٣ ثواني كحد أقصى).
    func requestMotionForOnboarding(_ done: @escaping () -> Void) {
        guard CMPedometer.isStepCountingAvailable() else { done(); return }
        let status = CMPedometer.authorizationStatus()
        motionPromptAllowed = true   // الآن فقط مسموح يطلع سؤال الحركة
        startPedometer()          // يشغّل العدّاد المباشر = يطلع سؤال الحركة (لو ما سبق)
        loadPedometerHistory()
        // سبق وأجاب (مسموح/مرفوض) → ما فيه سؤال، نكمّل بسرعة
        if status != .notDetermined {
            DispatchQueue.main.async { done() }
            return
        }
        // فيه سؤال → ننتظر رد المستخدم (أول رد من العدّاد = رد على السؤال)
        var called = false
        let finish = {
            if called { return }
            called = true
            DispatchQueue.main.async { done() }
        }
        historyPedometer.queryPedometerData(from: today, to: Date()) { _, _ in finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { finish() }  // احتياط طويل
    }

    /// صفحة الصحة في التهيئة: يطلب إذن «صحتي» فقط (بدون سؤال الحركة — انطلب قبله).
    /// `shown` = هل انعرضت شاشة «صحتي» فعليًا.
    func requestHealthOnly(_ done: @escaping (_ shown: Bool) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else {
            started = true
            isLoading = false
            access = .unavailable
            recompute()
            done(false)
            return
        }
        started = true            // عشان start() ما يطلب الإذن مرة ثانية
        activeDay = today
        store.getRequestStatusForAuthorization(toShare: [], read: readTypes) { [weak self] status, _ in
            let willShow = (status == .shouldRequest)
            DispatchQueue.main.async {
                guard let self else { done(willShow); return }
                self.store.requestAuthorization(toShare: [], read: self.readTypes) { [weak self] _, error in
                    DispatchQueue.main.async {
                        guard let self else { done(willShow); return }
                        if let error {
                            self.errorMessage = error.localizedDescription
                            self.authError = error.localizedDescription
                            self.authFailed = true
                            self.isLoading = false
                        } else {
                            self.authFailed = false
                            self.authError = nil
                        }
                        self.healthReady = true
                        self.startQuery()
                        self.startObserver()
                        self.refreshExtras()
                        self.updateAccess()
                        done(willShow)
                    }
                }
            }
        }
    }

    /// يقرأ بيانات جسمك من «صحتي» لتعبئة صفحة «تجهيز» تلقائيًا.
    /// يرجّع ما لقيه (أي شي ما حصله = nil) على الخيط الرئيسي.
    func fetchBodyMetrics(_ done: @escaping (_ male: Bool?, _ age: Int?, _ kg: Double?, _ cm: Double?) -> Void) {
        var male: Bool? = nil
        var age: Int? = nil
        if let sex = try? store.biologicalSex().biologicalSex {
            if sex == .male { male = true } else if sex == .female { male = false }
        }
        if let dob = try? store.dateOfBirthComponents(), let y = dob.year {
            let cur = AppCalendar.local.component(.year, from: Date())
            let a = cur - y
            if a > 0 && a < 120 { age = a }
        }
        let group = DispatchGroup()
        var kg: Double? = nil
        var cm: Double? = nil
        group.enter()
        latestQuantity(.bodyMass, unit: .gramUnit(with: .kilo)) { v in kg = v; group.leave() }
        group.enter()
        latestQuantity(.height, unit: .meterUnit(with: .centi)) { v in cm = v; group.leave() }
        group.notify(queue: .main) { done(male, age, kg, cm) }
    }

    private func latestQuantity(_ id: HKQuantityTypeIdentifier, unit: HKUnit, _ done: @escaping (Double?) -> Void) {
        let type = HKQuantityType(id)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let q = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
            let v = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
            done(v)
        }
        store.execute(q)
    }

    private func requestHealth() {
        store.requestAuthorization(toShare: [], read: readTypes) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.errorMessage = error.localizedDescription
                    self.authError = error.localizedDescription
                    self.authFailed = true
                    self.isLoading = false
                } else {
                    self.authFailed = false
                    self.authError = nil
                }
                self.healthReady = true
                self.startQuery()
                self.startObserver()
                self.refreshExtras()
                self.updateAccess()
            }
        }
    }

    /// زر «جرب مرة ثانية»: يطلب الإذن من جديد ويعيد قراءة السجل كامل
    func retryHealth() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        hkAnswered = false
        access = .checking
        requestHealth()
    }

    private func updateAccess() {
        let new: HealthAccess
        if !HKHealthStore.isHealthDataAvailable() {
            new = .unavailable
        } else if authFailed {
            new = .blocked
        } else if !hkAnswered {
            new = .checking
        } else if hkSteps.isEmpty && !healthWasOk && (pedSteps.values.contains { $0 > 0 } || liveSteps > 0) {
            new = .noHistory
        } else {
            new = .ok
        }
        if new != access { access = new }
    }

    /// يستدعى كل ٥ ثواني وعند فتح التطبيق
    func tick(force: Bool = false) {
        guard started else {
            now = Date()
            return
        }
        let t = today
        if t != activeDay {
            // دخل يوم جديد (١٢ الليل حسب ساعة الجوال): كل شي يتصفر ويبدأ من جديد
            now = Date()
            activeDay = t
            hkDistanceKm = 0
            hkKcal = 0
            hkFloors = 0
            startPedometer()
            loadPedometerHistory()
            if healthReady { startQuery() }
            recompute()
            pushWidget(force: true)
        }
        if force || Date().timeIntervalSince(lastExtras) > 30 {
            refreshExtras()
        }
        // رجع للتطبيق (يمكن فعل الإذن من الصحة): نعيد قراءة السجل
        if force && healthReady && (access == .noHistory || access == .blocked) {
            retryHealth()
        } else if force {
            // كل ما تفتح التطبيق نقرا الأيام الأخيرة من الصحة من جديد،
            // عشان أي خطوات وصلت متأخر (الساعة مثلا) تنحسب
            reloadHealth()
        } else if Date().timeIntervalSince(lastRecentRefresh) > 120 {
            reloadHealth()
        }
        if force { recompute() }
        pushWidget(force: force)
    }

    private func settingsChanged() {
        recompute()
        pushWidget(force: true)
    }

    // MARK: - HealthKit

    private func startQuery() {
        if let collectionQuery { store.stop(collectionQuery) }
        queryGeneration += 1
        let gen = queryGeneration
        lastRecentRefresh = Date()

        let cal = AppCalendar.local
        let todayStart = cal.startOfDay(for: Date())
        let from = cal.date(byAdding: .year, value: -5, to: todayStart) ?? todayStart

        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: from, end: nil, options: []), Self.notUserEntered])
        let q = HKStatisticsCollectionQuery(
            quantityType: stepType,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum,
            anchorDate: todayStart,
            intervalComponents: DateComponents(day: 1)
        )
        q.initialResultsHandler = { [weak self] _, results, error in
            self?.handle(results, error, gen: gen)
        }
        q.statisticsUpdateHandler = { [weak self] _, _, results, error in
            self?.handle(results, error, gen: gen)
        }
        store.execute(q)
        collectionQuery = q
    }

    private static func dailyMap(_ results: HKStatisticsCollection) -> [Date: Int] {
        var map: [Date: Int] = [:]
        let cal = AppCalendar.local
        for s in results.statistics() {
            let v = s.sumQuantity()?.doubleValue(for: .count()) ?? 0
            if v > 0 { map[cal.startOfDay(for: s.startDate)] = Int(v.rounded()) }
        }
        return map
    }

    private func handle(_ results: HKStatisticsCollection?, _ error: Error?, gen: Int) {
        let map = results.map(Self.dailyMap)
        let message = error?.localizedDescription
        DispatchQueue.main.async { [weak self] in
            guard let self, gen == self.queryGeneration else { return }
            if let map {
                if map.isEmpty && (self.healthWasOk || !self.hkSteps.isEmpty) {
                    // قراءة ناجحة بس رجعت فاضية بعد ما كان فيه سجل (جوال مقفول/إقلاع بارد):
                    // نحتفظ بآخر أرقام ونعيد المحاولة، وما نشيل الربط
                    self.queryFailed = true
                } else {
                    self.hkSteps = map
                    self.errorMessage = nil
                    self.queryFailed = false
                    if !map.isEmpty && !self.healthWasOk {
                        self.healthWasOk = true
                        UserDefaults.standard.set(true, forKey: "healthWasOk")
                    }
                }
            } else {
                // غالبا الجوال مقفول (الصحة مشفرة). نخلي آخر أرقام صحيحة ونعيد المحاولة لاحقا
                if let message { self.errorMessage = message }
                self.queryFailed = true
            }
            self.hkAnswered = true
            self.isLoading = false
            self.recompute()
        }
    }

    /// قراية سريعة لآخر ١٤ يوم من الصحة، تستبدل أرقام هذي الأيام بالأرقام الجديدة
    private func refreshRecent() {
        guard healthReady else { return }
        lastRecentRefresh = Date()
        let cal = AppCalendar.local
        let todayStart = cal.startOfDay(for: Date())
        guard let from = cal.date(byAdding: .day, value: -13, to: todayStart) else { return }
        let gen = queryGeneration
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: from, end: nil, options: []), Self.notUserEntered])
        let q = HKStatisticsCollectionQuery(
            quantityType: stepType,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum,
            anchorDate: todayStart,
            intervalComponents: DateComponents(day: 1)
        )
        q.initialResultsHandler = { [weak self] _, results, _ in
            guard let results else { return }   // فشل (الجوال مقفول): نخلي القديم
            let map = Self.dailyMap(results)
            DispatchQueue.main.async {
                guard let self, gen == self.queryGeneration else { return }
                var merged = self.hkSteps.filter { $0.key < from }
                merged.merge(map) { _, new in new }
                if merged != self.hkSteps {
                    self.hkSteps = merged
                    self.recompute()
                }
            }
        }
        store.execute(q)
    }

    /// نسجل مراقبة «صحتي» أول ما يشتغل التطبيق (حتى لو iOS شغله بالخلفية عشان خطوات جديدة)
    func startBackgroundObserver() {
        startObserver()
    }

    private func startObserver() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        guard !observerStarted else { return }
        observerStarted = true
        let q = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, completion, error in
            guard error == nil, let self else {
                completion()
                return
            }
            // فيه خطوات جديدة انحفظت بالصحة (ممكن لأيام سابقة لو الساعة زامنت متأخر)
            DispatchQueue.main.async { self.reloadHealth() }
            Task {
                await self.backgroundRefresh()
                completion()
            }
        }
        store.execute(q)
        store.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
    }

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, from: Date, to: Date) async -> Double {
        guard HKHealthStore.isHealthDataAvailable() else { return 0 }
        return await withCheckedContinuation { cont in
            let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate), Self.notUserEntered])
            let q = HKStatisticsQuery(quantityType: HKQuantityType(id),
                                      quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { _, stats, _ in
                cont.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            store.execute(q)
        }
    }

    /// المسافة والسعرات والطوابق لليوم من الصحة
    private func refreshExtras() {
        lastExtras = Date()
        guard healthReady else { return }
        let start = today
        Task { [weak self] in
            guard let self else { return }
            let end = Date()
            let d = await self.sum(.distanceWalkingRunning, .meterUnit(with: .kilo), from: start, to: end)
            let k = await self.sum(.activeEnergyBurned, .kilocalorie(), from: start, to: end)
            let f = await self.sum(.flightsClimbed, .count(), from: start, to: end)
            await MainActor.run {
                guard start == self.today else { return }
                self.hkDistanceKm = d
                self.hkKcal = k
                self.hkFloors = Int(f.rounded())
            }
        }
    }

    /// تفاصيل يوم سابق (لما تضغط على دائرة)
    func dayExtras(for day: Date, steps s: Int) async -> DayExtras {
        guard let end = AppCalendar.local.date(byAdding: .day, value: 1, to: day) else {
            return DayExtras(distanceKm: Double(s) * 0.00075, kcal: Int(Double(s) * 0.04), floors: 0)
        }
        let d = await sum(.distanceWalkingRunning, .meterUnit(with: .kilo), from: day, to: end)
        let k = await sum(.activeEnergyBurned, .kilocalorie(), from: day, to: end)
        let f = await sum(.flightsClimbed, .count(), from: day, to: end)
        return DayExtras(distanceKm: d > 0 ? d : Double(s) * 0.00075,
                         kcal: max(Int(k.rounded()), Int(Double(s) * 0.04)),
                         floors: Int(f.rounded()))
    }

    // MARK: - CoreMotion (التحديث المباشر)

    private func startPedometer() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        // ما نشغّل العدّاد المباشر لو الإذن ما تحدّد إلا من صفحة اللياقة (عشان ما يطلع السؤال فجأة)
        guard CMPedometer.authorizationStatus() != .notDetermined || motionPromptAllowed else { return }
        let day = today
        livePedometer.stopUpdates()
        liveDay = day
        liveSteps = 0
        liveDistanceM = 0
        liveFloors = 0
        livePedometer.startUpdates(from: day) { [weak self] data, _ in
            guard let data else { return }
            let s = data.numberOfSteps.intValue
            let dist = data.distance?.doubleValue ?? 0
            let fl = data.floorsAscended?.intValue ?? 0
            DispatchQueue.main.async {
                self?.applyLive(day: day, steps: s, distance: dist, floors: fl)
            }
        }
    }

    private func applyLive(day: Date, steps s: Int, distance: Double, floors: Int) {
        guard day == liveDay else { return }
        liveSteps = max(liveSteps, s)
        if distance > liveDistanceM { liveDistanceM = distance }
        if floors > liveFloors { liveFloors = floors }
        recompute()
    }

    /// الجوال يحفظ آخر ٧ أيام، نستخدمها لو الصحة متأخرة أو مقفلة
    private func loadPedometerHistory() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        // نفس الحماية: ما نستعلم من العدّاد لو الإذن ما تحدّد إلا من صفحة اللياقة
        guard CMPedometer.authorizationStatus() != .notDetermined || motionPromptAllowed else { return }
        let cal = AppCalendar.local
        let t = today
        for i in 1...6 {
            guard let s = cal.date(byAdding: .day, value: -i, to: t),
                  let e = cal.date(byAdding: .day, value: 1, to: s) else { continue }
            historyPedometer.queryPedometerData(from: s, to: e) { [weak self] data, _ in
                guard let n = data?.numberOfSteps.intValue else { return }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pedSteps[s] = n
                    self.recompute()
                }
            }
        }
    }

    private func pedometerSteps(from start: Date) async -> Int {
        guard CMPedometer.isStepCountingAvailable() else { return 0 }
        return await withCheckedContinuation { cont in
            historyPedometer.queryPedometerData(from: start, to: Date()) { data, _ in
                cont.resume(returning: data?.numberOfSteps.intValue ?? 0)
            }
        }
    }

    // MARK: - تحديث بالخلفية (الصحة توقظ التطبيق + Background App Refresh)

    func backgroundRefresh() async {
        let start = AppCalendar.startOfToday()
        let hk = await sum(.stepCount, .count(), from: start, to: Date())
        let ped = await pedometerSteps(from: start)
        let s = max(Int(hk.rounded()), ped)
        await MainActor.run {
            if self.liveDay != start {
                self.liveDay = start
                self.liveSteps = 0
                self.liveDistanceM = 0
                self.liveFloors = 0
            }
            self.liveSteps = max(self.liveSteps, s)
            self.recompute()
            self.pushWidget(force: true)
        }
        // نرسل خطواتك للقروب حتى والتطبيق بالخلفية
        await FriendStore.shared.sync(force: true)
    }

    /// يضيف الأيام اللي جت من ملف الصحة. يرجع كم يوم انضاف أو زاد
    @discardableResult
    func importHistory(_ days: [Date: Int]) -> Int {
        let t = today
        var added = 0
        for (d, n) in days where d < t && n > (archive[d] ?? 0) {
            archive[d] = n
            added += 1
        }
        if added > 0 {
            StepArchive.save(archive)
            recompute()
            pushWidget(force: true)
        }
        return added
    }

    // MARK: - الدمج والحسابات

    private func recompute() {
        var m = hkSteps
        let t = today
        // الأيام الماضية: الصحة هي المرجع. العداد بس لو الصحة ما عندها رقم لذاك اليوم
        for (d, n) in pedSteps where (m[d] ?? 0) == 0 && n > 0 {
            m[d] = n
        }
        // الأرشيف: أيام قديمة محفوظة في الجوال (لو الصحة ما عندها رقم لها)
        for (d, n) in archive where d < t && (hkSteps[d] ?? 0) == 0 && n > (m[d] ?? 0) {
            m[d] = n
        }
        // اليوم: الأكبر بين الصحة والعدّاد المباشر — بدون جمع فوق بعض، عشان ما نكرّر
        // خطوات الساعة (الصحة أصلاً تجمع الجوال + الساعة). كذا الرقم يطابق «صحتي»،
        // ويظل يتحدث مباشرة وأنت تمشي عن طريق عدّاد الجوال.
        if let p = pedSteps[t], p > (m[t] ?? 0) { m[t] = p }
        if liveDay == t, liveSteps > (m[t] ?? 0) {
            m[t] = liveSteps
        }
        // الرقم يطلع بس لفوق خلال اليوم
        if shownDay != t { shownDay = t; shownToday = 0 }
        if let v = m[t] {
            if v < shownToday { m[t] = shownToday } else { shownToday = v }
        }
        // وضع العرض (للتصوير): خطوات اليوم من لوحة الأدمن، وما ينحفظ ولا ينرسل
        let real = m
        if DemoMode.on && DemoMode.steps > 0 { m[t] = DemoMode.steps }
        if m != steps { steps = m }
        updateAccess()

        // نحفظ الأيام اللي خلصت عشان ما تضيع (عداد الجوال يحفظ ٧ أيام بس)
        var archiveChanged = false
        for (d, n) in real where d < t && n > (archive[d] ?? 0) {
            archive[d] = n
            archiveChanged = true
        }
        if archiveChanged { StepArchive.save(archive) }

        let p = engine.compute(steps: m, today: t)
        if p != progress { progress = p }
        checkMilestones()
        checkProgress()
        notifyProgress()
        if hkAnswered || access == .unavailable {
            // موثوقة = عندنا سجل صحة فعلي كامل، أو الصحة مطفية (نعتمد العدّاد + الأرشيف).
            // غير كذا (القراءة ما رجعت بعد أو رجعت ناقصة) ما نصرف تجميد ولا ننقص السلسلة.
            let trusted = (!hkSteps.isEmpty && !queryFailed) || access == .unavailable
            StreakStore.shared.update(steps: m, goal: settings.goal, today: t, trusted: trusted)
        }
        pushWidget()
        WalkMode.shared.update(steps: todaySteps, goal: settings.goal, distanceKm: todayDistanceKm)
    }

    // MARK: - الاهتزاز والاحتفال بالدروع

    private func celebratedKey(_ day: Date) -> String { "celebrated-\(Int(day.timeIntervalSince1970))" }

    private func checkMilestones() {
        guard !DemoMode.on else { return }
        let t = today
        let s = steps[t] ?? 0
        let k = s / 1000

        if milestoneDay != t || Date() < baselineUntil {
            milestoneDay = t
            lastThousand = k
            return
        }

        let active = UIApplication.shared.applicationState == .active

        if k > lastThousand {
            lastThousand = k
            if settings.milestoneHaptics { Haptics.light() }
        }

        if active && s >= settings.goal { ReviewPrompt.goalReached(day: t) }

        if let tier = BadgeTier.highest(for: s), active {
            let done = UserDefaults.standard.integer(forKey: celebratedKey(t))
            if tier.steps > done {
                UserDefaults.standard.set(tier.steps, forKey: celebratedKey(t))
                celebrate(.badge(tier))
            }
        }
    }

    // MARK: - المستوى والتحديات

    private let seenLevelKey = "seenLevel"
    private let seenChallengesKey = "seenChallenges"

    /// يحتفل لما تطلع مستوى أو تخلص تحدي. أول مرة (بعد التحديث) نحفظ وين أنت بدون احتفال.
    private func checkProgress() {
        guard !DemoMode.on else { return }
        // ننتظر لين تجي أرقام الصحة، عشان ما نحتفل على أرقام ناقصة
        guard hkAnswered || access == .unavailable else { return }
        let d = UserDefaults.standard
        let level = progress.level.level
        let done = (progress.week + progress.month).filter(\.done)
        var seen = Set(d.stringArray(forKey: seenChallengesKey) ?? [])

        guard d.object(forKey: seenLevelKey) != nil else {
            d.set(level, forKey: seenLevelKey)
            seen.formUnion(done.map(\.id))
            d.set(Array(seen), forKey: seenChallengesKey)
            return
        }
        guard Date() >= baselineUntil,
              UIApplication.shared.applicationState == .active else { return }

        var changed = false
        for c in done where !seen.contains(c.id) {
            seen.insert(c.id)
            changed = true
            celebrate(.challenge(c))
        }
        if changed {
            // نخلي آخر ١٠٠ بس
            d.set(Array(seen.sorted().suffix(100)), forKey: seenChallengesKey)
        }

        let seenLevel = d.integer(forKey: seenLevelKey)
        if level > seenLevel {
            d.set(level, forKey: seenLevelKey)
            celebrate(.level(level))
        }
    }

    // MARK: - إشعارات: وصلت هدفك، ومستوى جديد

    private let goalNotifiedKey = "goalNotifiedDay"
    private let levelNotifiedKey = "levelNotified"

    /// لو التطبيق بالخلفية (صحتي صحّته) نرسل إشعار. لو مفتوح، الاحتفال يطلع داخل التطبيق.
    private func notifyProgress() {
        guard !DemoMode.on else { return }
        let d = UserDefaults.standard
        let active = UIApplication.shared.applicationState == .active
        let t = today
        let dayID = Int(t.timeIntervalSince1970)
        let s = steps[t] ?? 0
        let goal = settings.goal

        // وصلت هدفك (مرة باليوم)
        if s >= goal && d.integer(forKey: goalNotifiedKey) != dayID {
            d.set(dayID, forKey: goalNotifiedKey)
            if !active {
                FriendStore.notify(L("🎉 وصلت هدفك!"),
                                   L("مشيت %1$@ خطوة اليوم. كفو عليك 💪", "\(Fmt.num(s))"),
                                   id: "goal-\(dayID)")
            }
        }

        // مستوى جديد (لازم السجل كامل يكون انقرا، عشان ما نحسب على أرقام ناقصة)
        guard hkAnswered || access == .unavailable else { return }
        let level = progress.level.level
        guard d.object(forKey: levelNotifiedKey) != nil else {
            d.set(level, forKey: levelNotifiedKey)
            return
        }
        let last = d.integer(forKey: levelNotifiedKey)
        if level > last {
            d.set(level, forKey: levelNotifiedKey)
            if !active {
                let rank = Rank.of(level: level)
                if rank.title != Rank.of(level: last).title {
                    FriendStore.notify(L("💎 صرت %1$@!", "\(rank.title)"),
                                       L("وصلت مستوى %1$@ وفتحت رتبة جديدة. شوفها في إنجازاتي ✨", "\(Fmt.num(level))"),
                                       id: "level-\(level)")
                } else {
                    FriendStore.notify(L("⭐ مستوى جديد: %1$@", "\(Fmt.num(level))"),
                                       L("كمّل كذا، باقي لك شوي على اللي بعده 🔥"),
                                       id: "level-\(level)")
                }
            }
        }
    }

    func celebrateStreak(_ days: Int) {
        celebrate(.streak(days))
    }

    private func celebrate(_ e: CelebrationEvent) {
        if celebration == nil {
            celebration = e
            Haptics.success()
        } else {
            celebrationQueue.append(e)
        }
    }

    /// يقفل الاحتفال الحالي ويطلع اللي بعده (لو فيه)
    func dismissCelebration(_ id: UUID) {
        guard celebration?.id == id else { return }
        celebration = nil
        guard !celebrationQueue.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, self.celebration == nil, !self.celebrationQueue.isEmpty else { return }
            self.celebration = self.celebrationQueue.removeFirst()
            Haptics.success()
        }
    }

    // MARK: - الويدجت والتذكير

    func pushWidget(force: Bool = false) {
        let s = todaySteps
        let changed = s != lastWidgetSteps
        let crossed = s / 1000 != max(lastWidgetSteps, 0) / 1000
        guard force || (changed && (crossed || Date().timeIntervalSince(lastWidgetPush) > 90)) else { return }
        lastWidgetPush = Date()
        lastWidgetSteps = s
        snapshot().save()
        WidgetCenter.shared.reloadAllTimelines()
        Reminder.reschedule(steps: s, goal: settings.goal)
        WatchSync.shared.push()
    }

    func snapshot() -> StepsSnapshot {
        StepsSnapshot(day: today, steps: todaySteps, goal: settings.goal, distanceKm: todayDistanceKm,
                      kcal: todayKcal, floors: todayFloors, level: progress.level.level, updated: Date())
    }

    // MARK: - Derived data

    var today: Date { AppCalendar.startOfToday() }
    var todaySteps: Int { steps[today] ?? 0 }
    var hasAnyData: Bool { steps.values.contains { $0 > 0 } }

    var todayDistanceKm: Double {
        let live = liveDay == today ? liveDistanceM / 1000 : 0
        let v = max(hkDistanceKm, live)
        return v > 0 ? v : Double(todaySteps) * 0.00075
    }

    var todayKcal: Int { max(Int(hkKcal.rounded()), Int(Double(todaySteps) * 0.04)) }

    var todayFloors: Int { max(hkFloors, liveDay == today ? liveFloors : 0) }

    /// آخر ٦ أيام قبل اليوم (من الأقدم لأمس). اليوم نفسه بالحلقة فوق.
    func lastDays(_ n: Int = 6) -> [DayStat] {
        let cal = AppCalendar.local
        let t = today
        return (1...n).reversed().compactMap { i in
            guard let d = cal.date(byAdding: .day, value: -i, to: t) else { return nil }
            return DayStat(date: d, steps: steps[d] ?? 0, isFuture: false)
        }
    }

    var bestDay: DayStat? {
        guard let best = steps.max(by: { $0.value < $1.value }), best.value > 0 else { return nil }
        return DayStat(date: best.key, steps: best.value, isFuture: false)
    }

    func count(for tier: BadgeTier) -> Int {
        steps.values.filter { $0 >= tier.steps }.count
    }

    func days(for tier: BadgeTier) -> [DayStat] {
        steps
            .filter { $0.value >= tier.steps }
            .map { DayStat(date: $0.key, steps: $0.value, isFuture: false) }
            .sorted { $0.date > $1.date }
    }

    /// أسبوع كامل (الأحد إلى السبت). offset = 0 هذا الأسبوع، -1 الأسبوع الماضي
    func week(offset: Int) -> [DayStat] {
        let cal = AppCalendar.local
        guard let interval = cal.dateInterval(of: .weekOfYear, for: Date()),
              let start = cal.date(byAdding: .weekOfYear, value: offset, to: interval.start)
        else { return [] }
        let t = today
        return (0..<7).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { return nil }
            return DayStat(date: d, steps: steps[d] ?? 0, isFuture: d > t)
        }
    }
}
