// خطوتك — © 0xF8D
//
// الإشعارات الفورية: التطبيق يسجل رمز الجهاز عند أبل ويرسله للسيرفر.
// السيرفر يرسل: «قم امشِ»، «تعداك»، طلبات الدخول، أحد استعمل كودك، وإشعارات الأدمن (أخبار وتحديات).

import UIKit
import UserNotifications

final class PushManager: ObservableObject {
    static let shared = PushManager()
    private let d = UserDefaults.standard

    /// السيرفر يرسل الإشعارات بنفسه (فما نكررها محلياً)
    @Published private(set) var serverActive: Bool
    /// يبي أخبار وتحديات خطوتك من الأدمن
    @Published private(set) var news: Bool

    private var token: String? { d.string(forKey: "pushToken") }
    private var sentThisLaunch = false

    /// مرة وحدة كل تشغيل (بعد ما يصير عنده اسم وموافقة)
    func sendIfNeeded() {
        if !sentThisLaunch { send() }
    }

    init() {
        serverActive = d.bool(forKey: "pushServerActive")
        news = d.object(forKey: "pushNews") as? Bool ?? true
    }

    func register() {
        DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
    }

    func didRegister(_ data: Data) {
        let t = data.map { String(format: "%02x", $0) }.joined()
        d.set(t, forKey: "pushToken")
        send()
    }

    func setNews(_ on: Bool) {
        news = on
        d.set(on, forKey: "pushNews")
        send()
    }

    /// يرسل الرمز للسيرفر (مع كل فتح للتطبيق، عشان لو تغير)
    func send() {
        let f = FriendStore.shared
        guard let token, Cloud.isConfigured, f.consented, f.hasName else { return }
        let params: [String: Any] = ["p_token": token, "p_lang": AppLang.isArabic ? "ar" : "en", "p_news": news]
        Task {
            guard let data = try? await Cloud.call("darbak_set_push", f.auth().merging(params) { _, n in n }) else { return }
            let on = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Bool ?? false
            await MainActor.run {
                self.sentThisLaunch = true
                self.serverActive = on
                self.d.set(on, forKey: "pushServerActive")
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        PushManager.shared.register()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushManager.shared.didRegister(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}

    /// والتطبيق مفتوح: يطلع الإشعار فوق عادي
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

/// يرسل إيصال بلس (موقّع من أبل) للسيرفر عشان يتأكد منه (verify-plus)
enum PlusVerifier {
    static func send(jws: String, tx: String) {
        let d = UserDefaults.standard
        let key = "plusVerified-\(tx)"
        // مرة كل يوم بالكثير لكل عملية
        if let last = d.object(forKey: key) as? Double, Date().timeIntervalSince1970 - last < 86_400 { return }
        let f = FriendStore.shared
        guard Cloud.isConfigured, f.consented, f.hasName else { return }
        var base = CloudSecrets.url
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/functions/v1/verify-plus") else { return }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(CloudSecrets.anonKey, forHTTPHeaderField: "apikey")
        if CloudSecrets.anonKey.hasPrefix("eyJ") {
            req.setValue("Bearer \(CloudSecrets.anonKey)", forHTTPHeaderField: "Authorization")
        }
        var body = f.auth()
        body["jws"] = jws
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        Task {
            guard let (_, res) = try? await URLSession.shared.data(for: req),
                  (res as? HTTPURLResponse)?.statusCode == 200 else { return }
            d.set(Date().timeIntervalSince1970, forKey: key)
        }
    }
}
