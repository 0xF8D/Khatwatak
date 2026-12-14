// خطوتك — © 0xF8D
//
// الإشعارات بأوقات ثابتة (بتوقيت جوال الشخص):
//   ٨:٣٠ الصبح  — صباح الخير وهدف اليوم
//   ١:٠٠ الظهر  — لو أقل من نص الهدف
//   ٨:٠٠ الليل  — لو ما وصل الهدف
//   ١٠:٣٠ الليل — لو قريب من الهدف (باقي أقل من ٢٠٠٠)
// تتجهز مسبقًا، ونحدث أرقامها كل ما تتغير الخطوات (والتطبيق مفتوح أو بالخلفية).
// وصلت هدفك؟ ما يجيك تذكير خطوات باقي اليوم.

import Foundation
import UserNotifications

enum Reminder {
    private struct Slot {
        let id: String
        let hour: Int
        let minute: Int
    }

    private static let morning = Slot(id: "darbak.morning", hour: 8, minute: 30)
    private static let noon = Slot(id: "darbak.noon", hour: 13, minute: 0)
    private static let evening = Slot(id: "darbak.evening", hour: 20, minute: 0)
    private static let lastCall = Slot(id: "darbak.lastcall", hour: 22, minute: 30)
    private static let streakSlot = Slot(id: "darbak.streak", hour: 21, minute: 0)
    private static let slots = [morning, noon, evening, lastCall, streakSlot]

    /// الإشعارات القديمة (قبل v2.7) نشيلها
    private static let legacyIDs = ["darbak.reminder.today", "darbak.reminder.tomorrow"]

    static func requestAuthorization(_ done: ((Bool) -> Void)? = nil) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { done?(granted) }
        }
    }

    /// حالة إذن الإشعارات (عشان صفحة التهيئة تعرف هل سبق وسأل)
    static func authStatus(_ done: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            DispatchQueue.main.async { done(s.authorizationStatus) }
        }
    }

    static func reschedule(steps: Int, goal: Int) {
        let center = UNUserNotificationCenter.current()
        var ids = legacyIDs
        for s in slots {
            ids.append(s.id + ".today")
            ids.append(s.id + ".tomorrow")
        }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        let cal = AppCalendar.local
        let now = Date()
        let today = cal.startOfDay(for: now)
        let remaining = max(goal - steps, 0)
        let goalText = Progression.k(goal)

        // اليوم: بالأرقام الحالية
        add(morning, on: today, tag: "today",
            body: L("صباح الخير! هدفك اليوم %1$@ خطوة، لا تنساه 🔥", "\(goalText)"))
        if steps < goal / 2 {
            add(noon, on: today, tag: "today",
                body: L("نص اليوم راح وأنت على %1$@ خطوة، قم تمشى شوي 🚶", "\(Fmt.num(steps))"))
        }
        if remaining > 0 {
            add(evening, on: today, tag: "today",
                body: L("باقيلك %1$@ خطوة على هدفك يا وحش 💪", "\(Fmt.num(remaining))"))
        }
        if remaining > 0 && remaining < 2_000 {
            add(lastCall, on: today, tag: "today",
                body: L("آخر فرصة! باقيلك %1$@ خطوة وينقفل اليوم ⏳", "\(Fmt.num(remaining))"))
        }

        // السلسلة: تنحسب على ١٠٬٠٠٠ خطوة مهما كان الهدف
        let streak = StreakStore.shared.current
        let streakRemaining = max(StreakStore.target - steps, 0)
        if streak > 0 && streakRemaining > 0 {
            add(streakSlot, on: today, tag: "today",
                body: L("🔥 سلسلتك %1$@ يوم! باقيلك %2$@ خطوة لـ١٠٬٠٠٠ عشان ما تنقطع", "\(Fmt.num(streak))", "\(Fmt.num(streakRemaining))"))
        }

        // بكرة: احتياط لو ما انفتح التطبيق (بدون أرقام)
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: today) {
            add(morning, on: tomorrow, tag: "tomorrow",
                body: L("صباح الخير! هدفك اليوم %1$@ خطوة، لا تنساه 🔥", "\(goalText)"))
            add(evening, on: tomorrow, tag: "tomorrow",
                body: L("لا تنسى هدفك اليوم %1$@ خطوة يا وحش 💪 افتح خطوتك وشوف كم باقي لك", "\(goalText)"))
        }
    }

    private static func add(_ slot: Slot, on day: Date, tag: String, body: String) {
        guard let fire = AppCalendar.local.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: day) else { return }
        let interval = fire.timeIntervalSinceNow
        guard interval > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = L("خطوتك")
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: slot.id + "." + tag, content: content, trigger: trigger))
    }
}
