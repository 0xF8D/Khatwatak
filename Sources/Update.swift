// خطوتك — © 0xF8D
//
// يشيك على apps.json في GitHub (كل ٣ ساعات بالكثير)، ولو فيه نسخة أجدد
// يطلع شريط في الصفحة الرئيسية: «فيه تحديث جديد».

import SwiftUI

enum AppLinks {
    static let privacy = URL(string: "https://0xf8d.com/khatwatak/privacy")!
    static let support = URL(string: "https://0xf8d.com/khatwatak/support")!
    /// رابط دعوة القروب (يفتح صفحة فيها الكود وزر «افتح خطوتك»)
    static func join(_ code: String) -> URL { URL(string: "https://0xf8d.com/khatwatak/join/\(code)")! }
    static let terms = URL(string: "https://0xf8d.com/khatwatak/terms")!
    /// رابط دعوة صديق (كود الدعوة = أول ٨ خانات من رقم حسابك)
    static func invite(_ code: String) -> URL { URL(string: "https://0xf8d.com/khatwatak/i/\(code)")! }
    static let appStoreSearch = URL(string: "itms-apps://search.itunes.apple.com/WebObjects/MZSearch.woa/wa/search?media=software&term=Khatwatak")!

    /// وين يروح زر «حمّل التحديث»: نسخة الآب ستور ← الآب ستور، والنسخة اللي من GitHub ← GitHub
    static var updatePage: URL {
        if Distribution.isAppStore {
            return RemoteConfig.shared.storeURL ?? appStoreSearch
        }
        return UpdateChecker.pageURL
    }
}

enum Distribution {
    /// منزّل من الآب ستور أو TestFlight (فيه إيصال)، مو مثبت من ملف IPA
    static let isAppStore: Bool = {
        #if targetEnvironment(simulator)
        return false
        #else
        guard let url = Bundle.main.appStoreReceiptURL else { return false }
        return url.lastPathComponent == "sandboxReceipt" || FileManager.default.fileExists(atPath: url.path)
        #endif
    }()
}

final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    static let sourceURL = URL(string: "https://raw.githubusercontent.com/0xF8D/Khatwatak/main/apps.json")!
    static let pageURL = URL(string: "https://github.com/0xF8D/Khatwatak/releases/latest")!

    @Published private(set) var latest: String?
    @Published var dismissed: String? {
        didSet { UserDefaults.standard.set(dismissed, forKey: "update.dismissed") }
    }

    private var lastCheck = Date.distantPast

    init() {
        dismissed = UserDefaults.standard.string(forKey: "update.dismissed")
    }

    var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// رقم النسخة الجديدة لو فيه (وما قفلت الشريط حقها)
    var available: String? {
        guard let latest, Self.isNewer(latest, than: current), latest != dismissed else { return nil }
        return latest
    }

    func check() {
        // نسخة الآب ستور: الآب ستور نفسه يحدّث التطبيق، فما نشيك على GitHub
        guard !Distribution.isAppStore else { return }
        guard Date().timeIntervalSince(lastCheck) > 3 * 3600 else { return }
        lastCheck = Date()
        let req = URLRequest(url: Self.sourceURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let apps = obj["apps"] as? [[String: Any]],
                  let versions = apps.first?["versions"] as? [[String: Any]],
                  let v = versions.first?["version"] as? String else { return }
            DispatchQueue.main.async { self.latest = v }
        }.resume()
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0
            let q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }
}

struct UpdateBanner: View {
    @ObservedObject var updates = UpdateChecker.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let v = updates.available {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Palette.cyan)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("فيه تحديث جديد v%1$@", "\(v)"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(Distribution.isAppStore ? L("حدّثه من الآب ستور، وبياناتك ما تروح") : L("ثبته فوق القديم، وبياناتك ما تروح"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer(minLength: 4)
                Button(L("حمله")) {
                    openURL(AppLinks.updatePage)
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                Button {
                    updates.dismissed = v
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.text3)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .glassCard(radius: 18, tint: Palette.cyan)
        }
    }
}

// MARK: - إعدادات من الأدمن: تحديث إجباري ورسالة للكل

final class RemoteConfig: ObservableObject {
    static let shared = RemoteConfig()

    struct Announcement: Decodable, Equatable {
        let id: Int
        let title: String
        let body: String
    }

    private struct Payload: Decodable {
        let minVersion: String?
        let updateMessage: String?
        let announcement: Announcement?
        let plusOffer: Bool?
        let plusOfferText: String?
        let storeUrl: String?
        let challenges: [String: [String: Int]]?
        let maintenance: Bool?
        let maintenanceText: String?
        let special: Special?
    }

    /// التحدي الخاص من الأدمن (مثل «تحدي اليوم الوطني»)
    struct Special: Decodable, Equatable {
        let title: String?
        let target: Int
        let start: String
        let end: String
    }

    @Published private(set) var minVersion: String?
    @Published private(set) var updateMessage: String?
    @Published private(set) var announcement: Announcement?
    @Published private(set) var plusOffer = false
    @Published private(set) var plusOfferText: String?
    @Published private(set) var storeURL: URL?
    @Published private(set) var maintenance = false
    @Published private(set) var maintenanceText: String?
    @Published private(set) var special: Special?
    @Published var dismissedAnnouncement: Int {
        didSet { UserDefaults.standard.set(dismissedAnnouncement, forKey: "announcement.dismissed") }
    }

    private var lastFetch = Date.distantPast

    init() {
        dismissedAnnouncement = UserDefaults.standard.integer(forKey: "announcement.dismissed")
    }

    func refresh(force: Bool = false) {
        guard Cloud.isConfigured else { return }
        guard force || Date().timeIntervalSince(lastFetch) > 5 * 60 else { return }
        lastFetch = Date()
        Task {
            guard let data = try? await Cloud.call("darbak_config_public", [:]),
                  let p = try? JSONDecoder().decode(Payload.self, from: data) else { return }
            await MainActor.run {
                self.minVersion = p.minVersion
                self.updateMessage = p.updateMessage
                self.announcement = p.announcement
                self.plusOffer = p.plusOffer ?? false
                self.plusOfferText = p.plusOfferText
                self.storeURL = p.storeUrl.flatMap { URL(string: $0) }
                self.maintenance = p.maintenance ?? false
                self.maintenanceText = p.maintenanceText
                self.special = p.special
                if let c = p.challenges { ChallengeOverrides.merge(c) }
            }
        }
    }

    /// نسختك أقدم من المطلوب؟
    var mustUpdate: Bool {
        guard let m = minVersion, !m.isEmpty else { return false }
        return UpdateChecker.isNewer(m, than: UpdateChecker.shared.current)
    }

    var visibleAnnouncement: Announcement? {
        guard let a = announcement, a.id != dismissedAnnouncement else { return nil }
        return a
    }
}

/// شاشة «يرجى التحديث»: التطبيق يتغبش وراها (في RootView) وتطلع بطاقة بالنص.
/// الأدمن ما تقفل عليه عشان يقدر يلغيها.
struct ForceUpdateGate: View {
    @ObservedObject var config = RemoteConfig.shared
    @ObservedObject var friends = FriendStore.shared
    @Environment(\.openURL) private var openURL
    @State private var appear = false
    @State private var glow = false

    var body: some View {
        if config.mustUpdate && !friends.isAdmin {
            ZStack {
                // تعتيم خفيف فوق الغبش
                LinearGradient(colors: [Palette.bgTop.opacity(0.55), Color.black.opacity(0.7)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())

                card
                    .scaleEffect(appear ? 1 : 0.9)
                    .opacity(appear ? 1 : 0)
            }
            .transition(.opacity)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { appear = true }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
            }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Palette.cyan.opacity(0.45), .clear],
                                         center: .center, startRadius: 4, endRadius: 70))
                    .frame(width: 140, height: 140)
                    .scaleEffect(glow ? 1.08 : 0.92)
                Circle()
                    .fill(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 84, height: 84)
                    .shadow(color: Palette.cyan.opacity(0.6), radius: 18)
                Image(systemName: "arrow.down")
                    .font(.system(size: 36, weight: .black))
                    .foregroundStyle(.white)
                    .offset(y: glow ? 3 : -3)
            }
            .frame(height: 130)

            Text(L("يرجى التحديث"))
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.top, 6)

            Text(config.updateMessage.flatMap { $0.isEmpty ? nil : $0 }
                 ?? L("نزلت نسخة جديدة من خطوتك، حدّث عشان تكمل."))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            HStack(spacing: 10) {
                versionPill(L("نسختك"), UpdateChecker.shared.current, Palette.text3)
                Image(systemName: "arrow.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text3)
                versionPill(L("المطلوب"), config.minVersion ?? "", Palette.cyan)
            }
            .padding(.top, 18)

            Button {
                openURL(AppLinks.updatePage)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text(L("حمّل التحديث"))
                }
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.bgTop)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    Capsule().fill(LinearGradient(colors: [Palette.cyan, Palette.blue],
                                                  startPoint: .leading, endPoint: .trailing))
                )
                .shadow(color: Palette.cyan.opacity(0.45), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .padding(.top, 22)

            Label(Distribution.isAppStore ? L("حدّثه من الآب ستور، وبياناتك ما تروح") : L("ثبّته فوق القديم، وبياناتك ما تروح"), systemImage: "checkmark.shield.fill")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text3)
                .padding(.top, 14)
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 22)
        .frame(maxWidth: 360)
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
        )
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Palette.card.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .stroke(LinearGradient(colors: [Palette.cyan.opacity(0.7), Palette.blue.opacity(0.15)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .padding(.horizontal, 28)
    }

    private func versionPill(_ title: String, _ v: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text3)
            Text("v\(v)")
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
        }
        .frame(minWidth: 86)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

/// رسالة الأدمن للكل (تطلع في الصفحة الرئيسية لين تقفلها)
struct AnnouncementBanner: View {
    @ObservedObject var config = RemoteConfig.shared

    var body: some View {
        if let a = config.visibleAnnouncement {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.gold)
                VStack(alignment: .leading, spacing: 4) {
                    Text(a.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    if !a.body.isEmpty {
                        Text(a.body)
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                Button {
                    config.dismissedAnnouncement = a.id
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.text3)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 18, tint: Palette.gold)
        }
    }
}
