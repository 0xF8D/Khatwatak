// خطوتك — © 0xF8D
//
// تسجيل الدخول بأبل (اختياري): يحفظ حسابك عشان ترجع له لو غيرت جوالك أو حذفت التطبيق.
// أبل تعطينا «توكن»، نبدله عند Supabase بجلسة، وبعدها السيرفر يربط حسابك (supabase/v8.sql).

import SwiftUI
import AuthenticationServices
import CryptoKit

final class AppleAccount: ObservableObject {
    static let shared = AppleAccount()

    @Published private(set) var linked: Bool
    @Published private(set) var busy = false
    @Published var message: String?
    /// فيه حساب ثاني محفوظ بأبل: نسأل الشخص يرجع له
    @Published var offerRestore = false

    private let d = UserDefaults.standard
    private var currentNonce = ""
    private var accessToken: String?
    /// سبب آخر خطأ (يطلع للمستخدم عشان نعرف وين المشكلة)
    private var lastError = ""

    init() {
        linked = d.bool(forKey: "appleLinked")
    }

    // MARK: الطلب

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let raw = Self.randomNonce()
        currentNonce = raw
        request.requestedScopes = [.fullName]
        request.nonce = Self.sha256(raw)
    }

    /// أبل رجعت النتيجة
    func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            let code = (error as NSError).code
            message = L("ما قدرنا نسجل دخول بأبل، جرب مرة ثانية") + " (Apple \(code))"
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                message = L("ما قدرنا نسجل دخول بأبل، جرب مرة ثانية")
                return
            }
            let given = cred.fullName?.givenName ?? ""
            Task { await connect(idToken: token, givenName: given) }
        }
    }

    // MARK: السيرفر

    private func connect(idToken: String, givenName: String) async {
        await MainActor.run { busy = true; message = nil }
        defer { Task { @MainActor in self.busy = false } }
        guard let session = await exchange(idToken: idToken) else {
            let why = lastError
            await MainActor.run { message = L("ما قدرنا نسجل دخول بأبل، جرب مرة ثانية") + " (\(why))" }
            return
        }
        accessToken = session
        let f = FriendStore.shared
        let name = f.hasName ? f.trimmedName : givenName
        if !f.hasName && !givenName.isEmpty {
            await MainActor.run { f.name = String(givenName.prefix(24)) }
        }
        do {
            let data = try await call("darbak_apple_connect",
                                      ["p_id": f.myID, "p_secret": f.deviceSecret, "p_name": name])
            let result = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? String ?? ""
            await MainActor.run {
                if result == "restore" {
                    self.offerRestore = true
                } else {
                    self.setLinked(true)
                    self.message = L("انحفظ حسابك بأبل ✓")
                }
                Task { await AccountBackup.uploadIfNeeded(force: true) }
            }
        } catch {
            let why = (error as? Cloud.Failure)?.code ?? error.localizedDescription
            await MainActor.run { self.message = L("ما قدرنا نربط حسابك، تأكد من النت وجرب مرة ثانية") + " (\(why))" }
        }
    }

    /// يرجّع حسابك المحفوظ (اللي على جوال ثاني أو قبل ما تحذف التطبيق)
    func restore() async {
        await MainActor.run { busy = true; offerRestore = false }
        defer { Task { @MainActor in self.busy = false } }
        do {
            let data = try await call("darbak_apple_restore", [:])
            guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let id = obj["id"] as? String, let secret = obj["secret"] as? String else { throw Cloud.Failure(code: "bad") }
            await MainActor.run {
                AccountBackup.markPending()
                FriendStore.shared.adopt(id: id, secret: secret,
                                         name: obj["name"] as? String ?? "", emoji: obj["emoji"] as? String)
                self.setLinked(true)
                self.message = L("رجع لك حسابك ✓")
            }
            await AccountBackup.restore()
            await CommunityStore.shared.refreshStatus()
        } catch {
            await MainActor.run { self.message = L("ما قدرنا نرجّع حسابك، جرب مرة ثانية") }
        }
    }

    func refreshStatus() async {
        let f = FriendStore.shared
        guard Cloud.isConfigured, f.consented || linked else { return }
        guard let data = try? await Cloud.call("darbak_apple_status", f.auth()),
              let v = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Bool else { return }
        await MainActor.run { self.setLinked(v) }
    }

    private func setLinked(_ v: Bool) {
        linked = v
        d.set(v, forKey: "appleLinked")
    }

    /// توكن أبل ← جلسة Supabase
    private func exchange(idToken: String) async -> String? {
        var base = CloudSecrets.url
        while base.hasSuffix("/") { base.removeLast() }
        guard Cloud.isConfigured, let url = URL(string: base + "/auth/v1/token?grant_type=id_token") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(CloudSecrets.anonKey, forHTTPHeaderField: "apikey")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["provider": "apple", "id_token": idToken, "nonce": currentNonce])
        guard let result = try? await URLSession.shared.data(for: req) else {
            lastError = "offline"
            return nil
        }
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: result.0)) as? [String: Any]
        guard (200..<300).contains(status), let token = obj?["access_token"] as? String else {
            let msg = (obj?["msg"] as? String) ?? (obj?["error_description"] as? String) ?? (obj?["message"] as? String) ?? ""
            lastError = "\(status) \(msg)".trimmingCharacters(in: .whitespaces)
            return nil
        }
        return token
    }

    /// استدعاء دالة بجلسة أبل
    private func call(_ fn: String, _ params: [String: Any]) async throws -> Data {
        var base = CloudSecrets.url
        while base.hasSuffix("/") { base.removeLast() }
        guard let token = accessToken, let url = URL(string: base + "/rest/v1/rpc/" + fn) else {
            throw Cloud.Failure(code: "apple_required")
        }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(CloudSecrets.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: params)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw Cloud.Failure(code: (obj?["message"] as? String) ?? "http_\(status)")
        }
        return data
    }

    // MARK: أدوات

    private static func randomNonce(length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var out = ""
        var gen = SystemRandomNumberGenerator()
        for _ in 0..<length { out.append(chars[Int.random(in: 0..<chars.count, using: &gen)]) }
        return out
    }

    private static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - زر تسجيل الدخول بأبل

struct AppleSignInButton: View {
    @ObservedObject private var apple = AppleAccount.shared

    var body: some View {
        SignInWithAppleButton(.continue) { req in
            apple.prepare(req)
        } onCompletion: { result in
            apple.handle(result)
        }
        .signInWithAppleButtonStyle(.white)
        .frame(height: 50)
        .clipShape(Capsule())
        .disabled(apple.busy)
        .opacity(apple.busy ? 0.6 : 1)
        .alert(L("عندك حساب محفوظ"), isPresented: $apple.offerRestore) {
            Button(L("رجّع حسابي")) { Task { await apple.restore() } }
            Button(L("إلغاء"), role: .cancel) {}
        } message: {
            Text(L("لقينا حساب خطوتك محفوظ بأبل هذا (قروباتك ومركزك). تبي ترجع له على هذا الجوال؟"))
        }
    }
}

/// بطاقة «احفظ حسابك بأبل» في الإعدادات
struct AppleAccountCard: View {
    @ObservedObject private var apple = AppleAccount.shared

    var body: some View {
        Group {
            if !apple.linked { card }
        }
        .task { await apple.refreshStatus() }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("احفظ حسابك"), systemImage: "apple.logo")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(L("سجل دخول بأبل عشان ما يضيع حسابك لو غيرت جوالك أو حذفت التطبيق: قروباتك، وسلسلتك، وثيمك، وسعراتك، ومويتك."))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            AppleSignInButton()
            if let m = apple.message {
                Text(m)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.cyan)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}
