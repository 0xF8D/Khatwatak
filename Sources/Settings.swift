// خطوتك — © 0xF8D

import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    static let goals = [7_000, 8_000, 9_000, 10_000]

    private let d = UserDefaults.standard

    @Published var goal: Int { didSet { d.set(goal, forKey: "goal") } }
    @Published var milestoneHaptics: Bool { didSet { d.set(milestoneHaptics, forKey: "milestoneHaptics") } }

    init() {
        let g = d.integer(forKey: "goal")
        goal = Self.goals.contains(g) ? g : 8_000
        milestoneHaptics = d.object(forKey: "milestoneHaptics") as? Bool ?? true
    }

    /// بعد استرجاع النسخة الاحتياطية
    func reload() {
        let g = d.integer(forKey: "goal")
        if Self.goals.contains(g), g != goal { goal = g }
        milestoneHaptics = d.object(forKey: "milestoneHaptics") as? Bool ?? true
    }

}

struct SettingsView: View {
    @ObservedObject private var push = PushManager.shared
    @ObservedObject private var apple = AppleAccount.shared
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var walk: WalkMode
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var friends: FriendStore
    @Environment(\.openURL) private var openURL
    @State private var showAdmin = false
    @State private var showPlus = false
    @ObservedObject private var plus = PlusStore.shared
    @State private var confirmDelete = false
    @State private var showImporter = false
    @State private var importing = false
    @State private var importMessage: String?
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        plusCard
                        PioneerSettingsCard()
                        if Cloud.isConfigured {
                            nameCard
                            AppleAccountCard()
                        }
                        ThemePicker(openPlus: { showPlus = true })
                        if Cloud.isConfigured && friends.consented && friends.hasName {
                            InviteCard()
                        }
                        goalCard
                        WaterGoalCard()
                        if health.access != .ok && health.access != .checking {
                            healthCard
                        }
                        toggles
                        LanguageCard()
                        walkCard
                        BlockedCard()
                        if friends.isAdmin {
                            adminCard
                        }
                        if Cloud.isConfigured {
                            accountCard
                        }
                        about
                    }
                    .padding(.horizontal, 18)
                    .screenWidth()
                    .padding(.vertical, 12)
                }
            }
            .task { await friends.checkAdmin() }
            .sheet(isPresented: $showPlus) { PlusView().appEnvironment() }
            .navigationTitle(L("الإعدادات"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("تم")) { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }

    /// خطوتك بلس
    private var plusCard: some View {
        Button {
            showPlus = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color(hex: 0x3A2600))
                    .frame(width: 42, height: 42)
                    .background(LinearGradient(colors: [Palette.goldLight, Palette.goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("خطوتك بلس"))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.gold)
                    Text(plus.active ? L("مفعّل ✓ تقدر تنشئ قروبات وتحديات") : L("أنشئ قروبات وتحديات، وإطار ذهبي"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text3)
            }
            .padding(14)
            .glassCard(tint: Palette.gold)
        }
        .buttonStyle(.plain)
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("هدفك اليومي"), systemImage: "target")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            HStack(spacing: 10) {
                ForEach(AppSettings.goals, id: \.self) { g in
                    let tier = BadgeTier.tier(g)
                    let on = settings.goal == g
                    Button {
                        settings.goal = g
                        Haptics.tap()
                    } label: {
                        VStack(spacing: 2) {
                            Text(Fmt.num(g / 1000))
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                            Text(L("آلاف"))
                                .font(.system(size: 11, design: .rounded))
                        }
                        .foregroundStyle(on ? Color.white : Palette.text2)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(on ? AnyShapeStyle(tier?.gradient ?? LinearGradient(colors: [Palette.blue], startPoint: .top, endPoint: .bottom))
                                         : AnyShapeStyle(Color.white.opacity(0.05)))
                        )
                        .shadow(color: on ? (tier?.primary ?? Palette.blue).opacity(0.6) : .clear, radius: 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(L("أقل هدف ٧ آلاف، والإشعارات تمشي على هدفك."))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
        .padding(16)
        .glassCard()
    }

    private var toggles: some View {
        VStack(spacing: 14) {
            Toggle(isOn: $settings.milestoneHaptics) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("📳 اهتزاز كل ١٠٠٠ خطوة"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("يهتز الجوال خفيف كل ما تزيد ألف خطوة"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
            }
        }
        .tint(Palette.cyan)
        .padding(16)
        .glassCard()
    }

    /// اسمك اللي يطلع في القروبات والصدارة
    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("اسمك"), systemImage: "person.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            NameEditor()
            Toggle(isOn: Binding(get: { friends.hideSeen }, set: { friends.setHideSeen($0) })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("👻 إخفاء ظهوري"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("اللي معك في القروب ما يشوفون «آخر تحديث» ولا إنك متصل الحين"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Palette.cyan)
            .padding(.top, 4)
            Toggle(isOn: Binding(get: { push.news }, set: { push.setNews($0) })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("📣 أخبار وتحديات خطوتك"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("إشعارات بالتحديات الخاصة والمزايا الجديدة (قليلة، وتقدر تطفيها أي وقت)"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Palette.cyan)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var walkCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { walk.isOn }, set: { _ in walk.toggle() })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("🚶 وضع المشي"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("تطلع خطواتك مباشرة على شاشة القفل وأنت تمشي."))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
            }
            .tint(Palette.cyan)
            if let msg = walk.message {
                Text(msg)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
        }
        .padding(16)
        .glassCard()
    }

    /// حالة الربط مع «صحتي»: لو مو مربوط يقرأ آخر ٧ أيام بس من عداد الجوال
    private var healthCard: some View {
        let s = healthStatus
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: s.icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(s.color)
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(s.detail)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let err = health.authError, health.access != .ok {
                Text(L("رد الجوال: %1$@", "\(err)"))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.text3)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if health.access == .noHistory || health.access == .blocked || health.access == .unavailable {
                importSection
            }
            if health.access == .noHistory || health.access == .blocked {
                HStack(spacing: 8) {
                    if health.access == .noHistory {
                        Button {
                            if let url = URL(string: "x-apple-health://") { openURL(url) }
                        } label: {
                            Label(L("افتح الصحة"), systemImage: "heart.fill")
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.pink))
                    }
                    Button {
                        Haptics.tap()
                        health.retryHealth()
                    } label: {
                        Label(L("جرب مرة ثانية"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: s.color)
        // أي ملف (بعض الجوالات تربط ‎.xml بتطبيق ثاني فيرفضه المختار). نتأكد من المحتوى بنفسنا
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.xml, .item]) { result in
            handleImport(result)
        }
    }

    /// استيراد سجل الصحة (للي الصحة مقفلة عنده)
    private var importSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().overlay(Color.white.opacity(0.1))
            Text(L("استورد سجلك القديم من الصحة"))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(L("١. افتح تطبيق الصحة ← صورتك فوق ← «تصدير كل البيانات الصحية».\n٢. احفظ الملف في «الملفات».\n٣. افتح الملف المضغوط في «الملفات» عشان ينفك.\n٤. ارجع هنا واضغط الزر، واختار ملف export.xml"))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                importMessage = nil
                showImporter = true
            } label: {
                Label(importing ? L("يقرأ الملف… (ممكن ياخذ دقيقة)") : L("اختار ملف export.xml"),
                      systemImage: importing ? "hourglass" : "square.and.arrow.down")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.green))
            .disabled(importing)
            if let importMessage {
                Text(importMessage)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.green)
            }
            Text(L("بعدها كل يوم جديد ينحفظ في جوالك، فما تضيع أيامك."))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        importing = true
        Task {
            let days: [Date: Int]? = await Task.detached(priority: .userInitiated) {
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                return HealthExportParser().parse(url: url)
            }.value
            importing = false
            guard let days, !days.isEmpty else {
                importMessage = L("ما لقيت خطوات في الملف. تأكد إنك اخترت export.xml")
                return
            }
            let added = health.importHistory(days)
            Haptics.success()
            importMessage = L("قريت %1$@ يوم، وانضاف %2$@ يوم لسجلك ✓", "\(Fmt.num(days.count))", "\(Fmt.num(added))")
        }
    }

    private var healthStatus: (icon: String, color: Color, title: String, detail: String) {
        switch health.access {
        case .ok:
            return ("heart.text.square.fill", Palette.green, L("مربوط بالصحة ✓"),
                    L("يقرأ كل سجلك من الجوال والساعة."))
        case .checking:
            return ("hourglass", Palette.text2, L("يتحقق من الصحة…"), L("لحظات."))
        case .noHistory:
            return ("exclamationmark.triangle.fill", Palette.orange, L("الصحة مو مربوطة"),
                    L("يقرأ آخر ٧ أيام بس من عداد الجوال، فمستواك ودروعك القديمة ما تنحسب.\nالحل: افتح تطبيق الصحة ← صورتك فوق ← التطبيقات ← خطوتك ← شغل «الكل»."))
        case .blocked:
            return ("xmark.shield.fill", Palette.pink, L("الصحة مقفلة على التطبيق"),
                    L("البرنامج اللي ثبت فيه خطوتك شال صلاحية الصحة، فيقرأ آخر ٧ أيام بس.\nالحل: ثبته ببرنامج أو شهادة تدعم الصحة (HealthKit)."))
        case .unavailable:
            return ("iphone.slash", Palette.text2, L("الجهاز ما يدعم الصحة"),
                    L("يقرأ من عداد الجوال بس."))
        }
    }

    /// حذف الحساب والبيانات من سيرفر القروبات (مطلوب من أبل)
    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("حسابك"), systemImage: "person.crop.circle")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            if apple.linked {
                Label(L("محفوظ بأبل ✓ لو حذفت التطبيق أو غيرت جوالك، سجل دخول بأبل ويرجع لك كل شي."), systemImage: "apple.logo")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(L("تقدر تحذف حسابك وكل بياناته من السيرفر، وتطلع من كل القروبات."))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label(L("احذف حسابي وبياناتي"), systemImage: "trash")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.pink))
                .disabled(friends.busy)
                Link(destination: AppLinks.privacy) {
                    Text(L("سياسة الخصوصية"))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                        .underline()
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .confirmationDialog(L("تحذف حسابك وبياناتك؟"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("احذف كل شي"), role: .destructive) {
                Task { await friends.deleteAccount() }
            }
            Button(L("إلغاء"), role: .cancel) {}
        } message: {
            Text(L("تطلع من كل القروبات، والقروبات اللي أنت مالكها تنحذف. خطواتك في جوالك ما تتأثر."))
        }
    }

    private var adminCard: some View {
        Button {
            Haptics.tap()
            showAdmin = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.gold)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("لوحة الأدمن"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("الإحصائيات، التحديث الإجباري، رسالة للكل، الناس والمجموعات"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .foregroundStyle(Palette.text3)
            }
            .padding(16)
            .glassCard(tint: Palette.gold)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showAdmin) {
            AdminView()
                .appEnvironment()
        }
    }

    /// رقم حسابك (مو سر). تحتاجه عشان تخلي نفسك أدمن في Supabase
    private var accountRow: some View {
        VStack(spacing: 4) {
            Text(L("رقم حسابك"))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
            Button {
                UIPasteboard.general.string = friends.myID
                Haptics.tap()
            } label: {
                HStack(spacing: 6) {
                    Text(friends.myID)
                        .font(.system(size: 10, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                }
                .foregroundStyle(Palette.text3)
                .environment(\.layoutDirection, .leftToRight)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    private func credit(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 14, weight: .heavy, design: .rounded))
            .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.violet], startPoint: .leading, endPoint: .trailing))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.06), in: Capsule())
    }

    private var about: some View {
        VStack(spacing: 8) {
            Image(systemName: "hexagon.fill")
                .font(.system(size: 30))
                .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.violet, Palette.pink],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Palette.violet.opacity(0.7), radius: 10)
            Text(L("خطوتك"))
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L("عداد خطوات: مستويات وتحديات وتنافس مع أخوياك في القروب"))
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.text2)
                .multilineTextAlignment(.center)
            Text(L("الإصدار %1$@", "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.1")"))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            Text(L("تطوير"))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
            HStack(spacing: 8) {
                credit("0xF8D")
                Text("·").foregroundStyle(Palette.text3)
                credit("Voidenns")
            }
            .environment(\.layoutDirection, .leftToRight)
            SaudiMadeBadge()
                .padding(.vertical, 6)
            HStack(spacing: 16) {
                Link(L("شروط الاستخدام"), destination: AppLinks.terms)
                Link(L("سياسة الخصوصية"), destination: AppLinks.privacy)
                Link(L("الدعم"), destination: AppLinks.support)
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.cyan)
            accountRow
            Text(L("© 2026 0xF8D · Voidenns — جميع الحقوق محفوظة"))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .glassCard()
    }
}


// MARK: - اللغة

enum LanguageChoice: String, CaseIterable, Identifiable {
    case auto, ar, en
    var id: String { rawValue }

    static var current: LanguageChoice {
        LanguageChoice(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "auto") ?? .auto
    }

    func apply() {
        let d = UserDefaults.standard
        d.set(rawValue, forKey: "appLanguage")
        switch self {
        case .auto: d.removeObject(forKey: "AppleLanguages")
        case .ar: d.set(["ar"], forKey: "AppleLanguages")
        case .en: d.set(["en"], forKey: "AppleLanguages")
        }
    }
}

struct LanguageCard: View {
    @State private var choice = LanguageChoice.current
    @State private var applied = LanguageChoice.current
    @State private var pending: LanguageChoice?
    @State private var askRestart = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("اللغة"), systemImage: "globe")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Picker("", selection: $choice) {
                Text(L("تلقائي")).tag(LanguageChoice.auto)
                Text("العربية").tag(LanguageChoice.ar)
                Text("English").tag(LanguageChoice.en)
            }
            .pickerStyle(.segmented)
            .onChange(of: choice) { c in
                guard c != applied else { return }
                pending = c
                askRestart = true
            }
            Text(L("«تلقائي» يمشي على لغة جوالك"))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .alert(L("تغيير اللغة"), isPresented: $askRestart) {
            Button(L("أعد التشغيل")) {
                guard let c = pending else { return }
                c.apply()
                applied = c
                AppRestart.now()
            }
            Button(L("إلغاء"), role: .cancel) {
                choice = applied
            }
        } message: {
            Text(L("التطبيق بيتسكّر عشان تتغير اللغة. افتحه مرة ثانية وبتلقاه باللغة الجديدة."))
        }
    }
}

/// يسكّر التطبيق بهدوء (يرجع للشاشة الرئيسية وبعدها يقفل) عشان تتطبق اللغة الجديدة
enum AppRestart {
    static func now() {
        UserDefaults.standard.synchronize()
        UIControl().sendAction(#selector(NSXPCConnection.suspend), to: UIApplication.shared, for: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { exit(0) }
    }
}

/// تعديل الاسم: تكتب وتضغط «احفظ»، والسيرفر يتأكد إن الاسم مو مأخوذ
struct NameEditor: View {
    @ObservedObject private var friends = FriendStore.shared
    @State private var text = ""
    @State private var error: String?
    @State private var saved = false
    @State private var busy = false

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var changed: Bool { trimmed != friends.trimmedName }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            InputField(title: L("يطلع لأخوياك في القروب والصدارة"), text: $text, placeholder: "Walker1234")
            if ContentFilter.isBad(text) {
                Text(L("الاسم فيه كلمة غير مناسبة، بيطلع للناس «مستخدم»"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
            if let error {
                Text(error)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.pink)
            } else if saved && !changed {
                Text(L("انحفظ اسمك ✓"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.green)
            }
            if changed {
                Button {
                    hideKeyboard()
                    busy = true
                    error = nil
                    Task {
                        let e = await friends.setName(trimmed)
                        await MainActor.run {
                            busy = false
                            error = e
                            saved = e == nil
                            if e == nil { Haptics.success() }
                        }
                    }
                } label: {
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Label(L("احفظ الاسم"), systemImage: "checkmark")
                    }
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                .disabled(busy || trimmed.count < 3)
            }
        }
        .onAppear { text = friends.name }
        .onChange(of: friends.name) { n in if !busy { text = n } }
        .onChange(of: text) { _ in error = nil }
    }
}
