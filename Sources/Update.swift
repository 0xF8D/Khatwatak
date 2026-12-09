// خطوتك — © 0xF8D
//
// الروابط، ورقم النسخة، والإعدادات اللي تجي من لوحة الأدمن (تحديث إجباري، رسالة للكل، صيانة).
// التحديثات نفسها من الآب ستور.

import SwiftUI

enum AppLinks {
    static let privacy = URL(string: "https://0xf8d.com/khatwatak/privacy")!
    static let support = URL(string: "https://0xf8d.com/khatwatak/support")!
    /// رابط دعوة القروب (يفتح صفحة فيها الكود وزر «افتح خطوتك»)
    static func join(_ code: String) -> URL { URL(string: "https://0xf8d.com/khatwatak/join/\(code)")! }
    static let terms = URL(string: "https://0xf8d.com/khatwatak/terms")!
    /// رابط دعوة صديق (كود الدعوة = أول ٨ خانات من رقم حسابك)
    static func invite(_ code: String) -> URL { URL(string: "https://0xf8d.com/khatwatak/i/\(code)")! }
    static let appStore = URL(string: "https://apps.apple.com/app/id6843094908")!

    /// يفتح صفحة التطبيق في تطبيق الآب ستور مباشرة (مو البحث ولا سفاري)
    static let appStoreDirect = URL(string: "itms-apps://apps.apple.com/app/id6843094908")!

    /// زر «حمّل التحديث» يفتح صفحة التطبيق في الآب ستور على طول.
    /// رابط الأدمن ينقبل بس لو فيه رقم التطبيق، ويتحول لـ itms-apps عشان يفتح المتجر نفسه.
    static var updatePage: URL {
        if let u = RemoteConfig.shared.storeURL?.absoluteString,
           let r = u.range(of: #"id\d{6,}"#, options: .regularExpression) {
            return URL(string: "itms-apps://apps.apple.com/app/" + u[r]) ?? appStoreDirect
        }
        return appStoreDirect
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

/// رقم نسختك (للتحديث الإجباري ولوحة الأدمن)
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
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

            Label(L("حدّثه من الآب ستور، وبياناتك ما تروح"), systemImage: "checkmark.shield.fill")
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
