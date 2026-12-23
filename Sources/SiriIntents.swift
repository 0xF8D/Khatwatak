// خطوتك — © 0xF8D
//
// سيري والاختصارات: «كم مشيت اليوم في خطوتك» و«كم سلسلتي في خطوتك».
// يقرأ آخر أرقام حفظها التطبيق (نفس اللي يقراها الويدجت).

import AppIntents

struct TodayStepsIntent: AppIntent {
    static var title: LocalizedStringResource = "كم مشيت اليوم"
    static var description = IntentDescription("خطواتك اليوم وكم باقي على هدفك")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let today = AppCalendar.local.startOfDay(for: Date())
        guard let s = StepsSnapshot.load(), s.day == today else {
            return .result(dialog: IntentDialog(stringLiteral: L("افتح خطوتك عشان أحدّث خطواتك")))
        }
        let left = max(s.goal - s.steps, 0)
        let text = left == 0
            ? L("مشيت %1$@ خطوة اليوم ووصلت هدفك 🔥", "\(Fmt.num(s.steps))")
            : L("مشيت %1$@ خطوة اليوم، باقي لك %2$@ على هدفك", "\(Fmt.num(s.steps))", "\(Fmt.num(left))")
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct StreakIntent: AppIntent {
    static var title: LocalizedStringResource = "كم سلسلتي"
    static var description = IntentDescription("كم يوم ورا بعض وصلت هدفك")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let days = StreakSnapshot.load()?.days(at: Date()) ?? 0
        return .result(dialog: IntentDialog(stringLiteral: "🔥 " + Fmt.streakDays(days)))
    }
}

struct KhatwatakShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TodayStepsIntent(), phrases: [
            "كم مشيت اليوم في \(.applicationName)",
            "كم خطوة مشيت في \(.applicationName)",
            "خطواتي في \(.applicationName)",
            "كم باقي على هدفي في \(.applicationName)",
            "كم باقي لي على هدفي في \(.applicationName)",
            "وش خطواتي في \(.applicationName)",
            "How many steps today in \(.applicationName)",
            "How far am I from my goal in \(.applicationName)"
        ])
        AppShortcut(intent: StreakIntent(), phrases: [
            "كم سلسلتي في \(.applicationName)",
            "My streak in \(.applicationName)"
        ])
    }
}
