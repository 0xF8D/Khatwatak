// خطوتك — © 0xF8D
//
// جلسة المشي: تايمر يشغّله المستخدم. يسجّل كم خطوة ومسافة وسعرات
// مشاها خلال الوقت اللي شغّل فيه التايمر، وأول ما يوقفه يطلع له ملخّص.
// - يعتمد على خطوات اليوم من HealthStore ويحسب الفرق من لحظة التشغيل.
// - يتحدث مباشرة كل ثانية وأنت تمشي (العدّاد المباشر في HealthStore يحدّث الرقم).

import Foundation
import Combine

final class WalkSession: ObservableObject {
    static let shared = WalkSession()

    @Published private(set) var isRunning = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var steps = 0
    @Published private(set) var distanceKm = 0.0
    @Published private(set) var kcal = 0
    /// آخر ملخّص بعد الإيقاف — نعرضه في شاشة النتيجة
    @Published var summary: Summary?

    private var startDate = Date()
    private var startSteps = 0
    private var startDistance = 0.0
    private var timer: Timer?

    struct Summary: Identifiable, Equatable {
        let id = UUID()
        let duration: TimeInterval
        let steps: Int
        let distanceKm: Double
        let kcal: Int
    }

    private init() {}

    func toggle() { isRunning ? stop() : start() }

    func start() {
        let h = HealthStore.shared
        startDate = Date()
        startSteps = h.todaySteps
        startDistance = h.todayDistanceKm
        steps = 0; distanceKm = 0; kcal = 0; elapsed = 0
        isRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
        tick()
    }

    private func tick() {
        let h = HealthStore.shared
        elapsed = Date().timeIntervalSince(startDate)
        // لو تغيّر اليوم خلال الجلسة (منتصف الليل) نحمي الرقم من السالب
        let s = max(0, h.todaySteps - startSteps)
        steps = s
        let d = h.todayDistanceKm - startDistance
        distanceKm = max(0, d)
        kcal = Int((Double(s) * 0.04).rounded())
    }

    func stop() {
        guard isRunning else { return }
        tick()
        timer?.invalidate(); timer = nil
        isRunning = false
        summary = Summary(duration: elapsed, steps: steps, distanceKm: distanceKm, kcal: kcal)
    }

    func cancel() {
        timer?.invalidate(); timer = nil
        isRunning = false
    }

    /// يرجّع الشاشة لوضع البداية (قبل ما يبدأ جلسة جديدة)
    func reset() {
        guard !isRunning else { return }
        summary = nil
        elapsed = 0
        steps = 0
        distanceKm = 0
        kcal = 0
    }

    /// وقت على شكل س:دد:ثث أو دد:ثث
    static func clock(_ t: TimeInterval) -> String {
        let total = Int(t.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
