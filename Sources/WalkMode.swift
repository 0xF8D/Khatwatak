// خطوتك — © 0xF8D
//
// وضع المشي: زر تشغيل/إيقاف.
// - يعرض الخطوات على شاشة القفل والجزيرة (Live Activity)، وتتحدث كل ما وصلتنا خطوات جديدة

import Foundation
import ActivityKit

final class WalkMode: NSObject, ObservableObject {
    static let shared = WalkMode()

    @Published private(set) var isOn = false
    @Published private(set) var message: String?

    private var activity: Activity<WalkActivityAttributes>?
    private var lastPush = Date.distantPast
    private var lastState: WalkActivityAttributes.ContentState?

    override init() {
        super.init()
        // أي نشاط باقي من تشغيل سابق نقفله
        for a in Activity<WalkActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func toggle() {
        if isOn { stop() } else { start() }
    }

    func start() {
        isOn = true
        message = nil
        startActivity()
    }

    func stop() {
        isOn = false
        if let activity {
            let endState = lastState
            Task {
                if let endState {
                    await activity.end(ActivityContent(state: endState, staleDate: nil), dismissalPolicy: .immediate)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
        activity = nil
        lastState = nil
    }

    /// يستدعى من HealthStore كل ما تغيرت الخطوات
    func update(steps: Int, goal: Int, distanceKm: Double) {
        guard isOn, let activity else { return }
        let state = WalkActivityAttributes.ContentState(steps: steps, goal: goal, distanceKm: distanceKm)
        guard state != lastState else { return }
        guard Date().timeIntervalSince(lastPush) > 2 else { return }
        lastPush = Date()
        lastState = state
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    // MARK: - Live Activity

    private func startActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            message = L("فعل «الأنشطة المباشرة» من الإعدادات > خطوتك عشان تطلع خطواتك على شاشة القفل.")
            return
        }
        let h = HealthStore.shared
        let state = WalkActivityAttributes.ContentState(steps: h.todaySteps,
                                                         goal: AppSettings.shared.goal,
                                                         distanceKm: h.todayDistanceKm)
        do {
            activity = try Activity.request(attributes: WalkActivityAttributes(startedAt: Date()),
                                            content: ActivityContent(state: state, staleDate: nil),
                                            pushType: nil)
            lastState = state
            lastPush = Date()
        } catch {
            message = L("ما قدرت أشغل العرض على شاشة القفل: %1$@", "\(error.localizedDescription)")
        }
    }
}
