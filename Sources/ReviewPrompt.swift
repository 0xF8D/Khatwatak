// خطوتك — © 0xF8D
//
// طلب تقييم التطبيق: بعد ما يوصل هدفه ٣ أيام مختلفة (مرة وحدة بس).
// أبل نفسها تحدد هل يطلع أو لا (بالكثير ٣ مرات بالسنة).

import StoreKit
import UIKit

enum ReviewPrompt {
    private static let d = UserDefaults.standard

    static func goalReached(day: Date) {
        guard !d.bool(forKey: "reviewAsked") else { return }
        let key = String(Int(day.timeIntervalSince1970))
        var days = Set(d.stringArray(forKey: "reviewGoalDays") ?? [])
        guard !days.contains(key) else { return }
        days.insert(key)
        d.set(Array(days), forKey: "reviewGoalDays")
        guard days.count >= 3 else { return }
        d.set(true, forKey: "reviewAsked")
        // بعد احتفال الدرع
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard let scene = UIApplication.shared.connectedScenes
                .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
            SKStoreReviewController.requestReview(in: scene)
        }
    }
}
