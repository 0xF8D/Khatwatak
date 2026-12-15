// خطوتك — © 0xF8D
//
// نسخة احتياطية للحساب: ثيمك، هدفك، سعراتك، مويتك، وسلسلتك (مع التجميد).
// تنحفظ في السيرفر للي سجلوا دخول بأبل (supabase/v10.sql)، وترجع لهم لما يسجلون دخول
// بعد ما يحذفون التطبيق أو يغيرون جوالهم.

import Foundation
import CryptoKit

enum AccountBackup {
    /// المفاتيح اللي تنحفظ من UserDefaults
    private static let keys = [
        "goal", "milestoneHaptics",
        "water.goal", "water.log",
        "streakCurrent", "streakFreezes", "streakFrozen", "streakGrant",
        "streakProcessed", "streakSent", "streakMilestone",
        "bonusTheme", "bonusThemes",
        "pushNews", "hideSeen", "reviewAsked", "reviewGoalDays", "giftShown"
    ]
    /// من مخزن التطبيق المشترك مع الويدجت
    private static let sharedKeys = ["appTheme"]

    private static var d: UserDefaults { .standard }
    private static var foodURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("food.json")
    }

    // MARK: - حفظ

    private static func snapshot() -> [String: Any] {
        var out: [String: Any] = [:]
        func put(_ k: String, _ v: Any?) {
            guard let v else { return }
            if let data = v as? Data {
                out[k] = ["$data": data.base64EncodedString()]
            } else if JSONSerialization.isValidJSONObject([v]) {
                out[k] = v
            }
        }
        for k in keys { put(k, d.object(forKey: k)) }
        for k in sharedKeys { put("shared." + k, SharedStore.defaults.object(forKey: k)) }
        if let food = try? Data(contentsOf: foodURL), food.count < 250_000 {
            out["$food"] = food.base64EncodedString()
        }
        out["$v"] = 1
        return out
    }

    /// يرفع النسخة لو تغيرت (أو مر عليها يوم). بس للي حسابهم محفوظ بأبل.
    static func uploadIfNeeded(force: Bool = false) async {
        let f = FriendStore.shared
        guard Cloud.isConfigured, f.consented, AppleAccount.shared.linked, !DemoMode.on else { return }
        // رجع حسابه بأبل وللحين ما جبنا نسخته: نجيبها أول، عشان ما نكتب فوقها بجوال فاضي
        if d.bool(forKey: pendingKey) {
            guard await restore() else { return }
            return
        }
        let snap = snapshot()
        guard let body = try? JSONSerialization.data(withJSONObject: snap, options: [.sortedKeys]) else { return }
        let hash = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        let last = d.double(forKey: "backupAt")
        let fresh = Date().timeIntervalSince1970 - last < 24 * 3600
        if !force, hash == d.string(forKey: "backupHash"), fresh { return }
        // ما نرفع أكثر من مرة كل ٥ دقايق
        if !force, Date().timeIntervalSince1970 - last < 5 * 60 { return }
        var params = f.auth()
        params["p_data"] = snap
        guard (try? await Cloud.call("darbak_save_backup", params)) != nil else { return }
        d.set(hash, forKey: "backupHash")
        d.set(Date().timeIntervalSince1970, forKey: "backupAt")
    }

    // MARK: - استرجاع

    private static let pendingKey = "backupRestorePending"

    /// قبل ما نرجّع الحساب: ما نرفع شي لين نجيب النسخة اللي في السيرفر
    static func markPending() { d.set(true, forKey: pendingKey) }

    /// بعد ما يرجع حسابك بأبل: نجيب النسخة ونرجع كل شي مكانه
    @discardableResult
    static func restore() async -> Bool {
        guard let data = try? await Cloud.call("darbak_get_backup", FriendStore.shared.auth()) else { return false }
        if let obj = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? [String: Any] {
            await MainActor.run { apply(obj) }
        }
        d.set(false, forKey: pendingKey)
        return true
    }

    @MainActor
    private static func apply(_ obj: [String: Any]) {
        let localTheme = ThemeStore.shared.current   // ثيم الجهاز الحالي قبل ما نكتب فوقه
        func value(_ v: Any) -> Any {
            if let wrap = v as? [String: Any], let b64 = wrap["$data"] as? String, let data = Data(base64Encoded: b64) {
                return data
            }
            return v
        }
        for k in keys {
            if let v = obj[k] { d.set(value(v), forKey: k) }
        }
        for k in sharedKeys {
            if let v = obj["shared." + k] { SharedStore.defaults.set(value(v), forKey: k) }
        }
        if let b64 = obj["$food"] as? String, let food = Data(base64Encoded: b64) {
            try? food.write(to: foodURL, options: .atomic)
        }
        // نخلي الشاشات تقرا القيم الجديدة
        AppSettings.shared.reload()
        WaterStore.shared.reload()
        FoodStore.shared.reload()
        StreakStore.shared.reload()
        StreakStore.honorRestoredStreak(d.integer(forKey: "streakCurrent"))
        // الثيم:
        let backupThemeRaw = SharedStore.defaults.string(forKey: "appTheme")
        if !Onboarding.accepted {
            // أثناء التهيئة: نأجّل الثيم لين تخلص. الصفحات تبقى نيون، والثيم الجديد (والتنبيه)
            // يجي أول ما يدخل التطبيق (OnboardingView.finish). نخلي الظاهر نيون الآن.
            if let raw = backupThemeRaw, raw != AppTheme.neon.rawValue {
                SharedStore.defaults.set(raw, forKey: "pendingTheme")
            }
            SharedStore.defaults.set(localTheme.rawValue, forKey: "appTheme")
        } else if localTheme != .neon {
            // داخل التطبيق ومغيّر ثيمك: نحتفظ فيه — الاسترجاع ما يغيّر ثيمك.
            SharedStore.defaults.set(localTheme.rawValue, forKey: "appTheme")
        } else if let raw = backupThemeRaw, let t = AppTheme(rawValue: raw) {
            ThemeStore.shared.set(t, animated: false, icon: false)
        }
        // النسخة اللي رجعت هي نفسها اللي في السيرفر
        d.set(Date().timeIntervalSince1970, forKey: "backupAt")
    }
}
