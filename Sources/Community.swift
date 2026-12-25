// خطوتك — © 0xF8D
//
// المجتمع: لوحة الصدارة العامة، دعوة الأخويا (ثيم هدية)، البلاغات والحظر، وفلتر الكلمات.
// السيرفر: supabase/v5.sql

import SwiftUI
import UIKit

// MARK: - فلتر الكلمات (نفس اللي في السيرفر)

// l10n:off
enum ContentFilter {
    private static let anywhere = ["شرموط", "قحب", "منيوك", "منيك", "نياك", "عاهر", "لوطي", "سكس", "زبي", "كسمك", "كس امك",
                                   "fuck", "shit", "bitch", "porn", "pussy", "dick", "nigg", "whore", "slut", "cunt"]
    private static let words: Set<String> = ["كلب", "حمار", "زق", "خرا", "كس", "زب", "طيز", "نيك", "حيوان", "تفو", "خول", "sex", "ass"]

    static func isBad(_ text: String) -> Bool {
        var s = text.lowercased()
        s.unicodeScalars.removeAll { (0x064B...0x0652).contains($0.value) || $0.value == 0x0640 || $0.value == 0x0670 }
        if anywhere.contains(where: { s.contains($0) }) { return true }
        let parts = s.components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols))
        return parts.contains { words.contains($0) }
    }
}

// l10n:on

// MARK: - البيانات

struct BoardRow: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let emoji: String
    let level: Int
    let plus: Bool
    let steps: Int
    let rank: Int
    var streak: Int? = nil
}

struct Leaderboard: Decodable, Equatable {
    struct Me: Decodable, Equatable {
        let rank: Int
        let steps: Int
    }
    let rows: [BoardRow]
    let me: Me?
    let total: Int
    let on: Bool?
}

enum BoardPeriod: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return L("اليوم")
        case .week: return L("الأسبوع")
        case .month: return L("الشهر")
        }
    }
}

enum ReportReason: String, CaseIterable, Identifiable {
    case name = "اسم مسيء"
    case spam = "إزعاج"
    case cheat = "غش في الخطوات"
    case other = "شي ثاني"
    var id: String { rawValue }
}

// MARK: - المتجر

final class CommunityStore: ObservableObject {
    static let shared = CommunityStore()

    private let d = UserDefaults.standard

    @Published private(set) var board: Bool
    @Published private(set) var invited: Int
    @Published private(set) var pendingInvites = 0
    /// اللي استعملوا كودك (الاسم + هل وصل هدفه)
    @Published private(set) var invitees: [Invitee] = []
    /// كم واحد لازم يوصل هدفه عشان تاخذ الهدية
    static let giftNeeded = 3

    struct Invitee: Equatable {
        let name: String
        let goal: Bool
    }
    @Published private(set) var canClaim = false
    @Published private(set) var invitedBy = false
    @Published private(set) var blocked: Set<String>
    /// الثيم اللي اختاره هدية الدعوة
    /// الثيمات اللي أخذها هدية (ثيم لكل شخص مشى بكودك)
    @Published private(set) var bonusThemes: Set<String>
    /// تطلع شاشة «جاك ثيم هدية»
    @Published var showGift = false
    /// تطلع بطاقة الرواد (أول مرة تاخذ الرقم)
    @Published var showPioneer = false
    /// رقمك في «أول ٥٠» (الرواد) لو عندك
    @Published private(set) var pioneer: Int? = UserDefaults.standard.object(forKey: "pioneerNo") as? Int
    @Published private(set) var pioneerAt: Date? = (UserDefaults.standard.object(forKey: "pioneerAt") as? Double).map { Date(timeIntervalSince1970: $0) }
    @Published var cache: [BoardPeriod: Leaderboard] = [:]
    /// صدارة «فئتي» (ناس في نفس رتبتك) — كاش منفصل عشان ما نلمس العام
    @Published var tierCache: [BoardPeriod: Leaderboard] = [:]
    /// يزيد لما تسحب لتحت في صفحة الصدارة (عشان تتحدث)
    @Published var reloadTick = 0
    /// كود دعوة وصل من رابط وينتظر لين يصير عندك حساب
    private var pendingInvite: String?

    init() {
        // الظهور في الصدارة العامة مفعّل افتراضيًا للجديد (يقدر يطفيه من الإعدادات)
        if let v = d.object(forKey: "boardOn") as? Bool { board = v } else { board = true }
        invited = d.integer(forKey: "invitedCount")
        blocked = Set(d.stringArray(forKey: "blockedUsers") ?? [])
        var set = Set(d.stringArray(forKey: "bonusThemes") ?? [])
        if let old = d.string(forKey: "bonusTheme") { set.insert(old) }
        bonusThemes = set
        pendingInvite = d.string(forKey: "pendingInvite")
    }

    /// كود دعوتك: أول ٨ خانات من رقم حسابك
    var myCode: String { String(FriendStore.shared.myID.prefix(8)).uppercased() }

    var inviteText: String {
        L("حمّل «خطوتك» وتحدّاني في الخطوات 👟\nكود الدعوة حقي: %1$@\n\n%2$@", "\(myCode)", "\(AppLinks.invite(myCode).absoluteString)")
    }

    /// عنده هدية ما اختارها للحين
    /// كم هدية باقي ما اختارها
    var giftsLeft: Int { invited >= Self.giftNeeded && bonusThemes.isEmpty ? 1 : 0 }

    /// وصل ٣ من أخوياه هدفهم، وما اختار هديته، وفيه ثيم مقفل
    var canPickBonus: Bool {
        giftsLeft > 0 && AppTheme.allCases.contains { !ThemeStore.allowed($0) }
    }

    // MARK: الحالة من السيرفر

    func refreshStatus() async {
        let f = FriendStore.shared
        guard Cloud.isConfigured, f.consented, f.hasName else { return }
        guard let data = try? await Cloud.call("darbak_my_status", f.auth()),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        await MainActor.run {
            PlusStore.shared.setGranted(obj["plusGranted"] as? Bool ?? false)
            self.board = obj["board"] as? Bool ?? false
            let pNo = obj["pioneer"] as? Int
            if pNo != self.pioneer {
                // أول مرة تاخذ الرقم: نفتح لك البطاقة
                if self.pioneer == nil, pNo != nil { self.showPioneer = true }
                self.pioneer = pNo
                self.d.set(pNo, forKey: "pioneerNo")
            }
            if let at = obj["pioneerAt"] as? Double, at > 0 {
                self.pioneerAt = Date(timeIntervalSince1970: at)
                self.d.set(at, forKey: "pioneerAt")
            }
            self.invited = obj["invited"] as? Int ?? 0
            self.pendingInvites = obj["pendingInvites"] as? Int ?? 0
            self.invitees = ((obj["invitees"] as? [[String: Any]]) ?? []).map {
                Invitee(name: $0["name"] as? String ?? "", goal: $0["goal"] as? Bool ?? false)
            }
            self.canClaim = obj["canClaim"] as? Bool ?? false
            self.invitedBy = obj["invitedBy"] as? Bool ?? false
            self.d.set(self.board, forKey: "boardOn")
            self.d.set(self.invited, forKey: "invitedCount")
            // أحد استعمل كودك: إشعار (أول مرة نحفظ العدد بدون إشعار)
            if let seen = self.d.object(forKey: "seenPendingInvites") as? Int {
                if self.pendingInvites > seen && !PushManager.shared.serverActive {
                    let who = (obj["lastInvite"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    FriendStore.notify(who.map { L("🎁 %1$@ استعمل كودك!", "\($0)") } ?? L("🎁 أحد استعمل كودك!"),
                                       L("لما يوصل ٣ من أخوياك هدفهم، تاخذ ثيم من اختيارك هدية"),
                                       id: "invite-\(self.pendingInvites)")
                }
            }
            self.d.set(self.pendingInvites, forKey: "seenPendingInvites")
            // ٣ من أخوياك وصلوا هدفهم: تطلع شاشة الهدية (مرة وحدة)
            if self.canPickBonus && !self.d.bool(forKey: "giftShown") {
                self.d.set(true, forKey: "giftShown")
                self.showGift = true
            }
        }
        if let code = pendingInvite, canClaim {
            _ = await claim(code)
        }
    }

    // MARK: الصدارة

    func load(_ period: BoardPeriod) async throws {
        let f = FriendStore.shared
        let data = try await Cloud.call("darbak_leaderboard", f.auth().merging(["p_period": period.rawValue]) { _, n in n })
        let b = try JSONDecoder().decode(Leaderboard.self, from: data)
        await MainActor.run {
            self.cache[period] = b
            if let on = b.on { self.board = on }
        }
    }

    /// صدارة «فئتي»: نفس الفترة بس محصورة بناس في رتبتك
    func loadTier(_ period: BoardPeriod) async throws {
        let f = FriendStore.shared
        let data = try await Cloud.call("darbak_leaderboard_tier", f.auth().merging(["p_period": period.rawValue]) { _, n in n })
        let b = try JSONDecoder().decode(Leaderboard.self, from: data)
        await MainActor.run {
            self.tierCache[period] = b
            if let on = b.on { self.board = on }
        }
    }

    /// ترحيل مرة وحدة: نفعّل ظهور المستخدم في الصدارة العامة (بعد ما يوافق على المشاركة).
    /// ينتظر لين تصير الموافقة والاسم جاهزين، وبعدها يشغّله مرة وحدة بس.
    func migrateBoardDefaultOn() async {
        // مفتاح جديد (v2): نعيد التشغيل مرة وحدة للكل عشان يظهر الجميع في الصدارة تلقائيًا
        guard !d.bool(forKey: "boardMigrated_v2") else { return }
        let f = FriendStore.shared
        guard Cloud.isConfigured, f.consented, f.hasName else { return }
        d.set(true, forKey: "boardMigrated_v2")
        await setBoard(true)
    }

    func setBoard(_ on: Bool) async {
        let f = FriendStore.shared
        await MainActor.run { self.board = on }
        do {
            _ = try await Cloud.call("darbak_set_board", f.auth().merging(["p_on": on]) { _, n in n })
            await MainActor.run { self.d.set(on, forKey: "boardOn") }
        } catch {
            await MainActor.run { self.board = !on }
            await f.show(Cloud.message(for: error))
        }
    }

    // MARK: الدعوة

    /// فتحت رابط دعوة: darbak://invite/CODE أو 0xf8d.com/khatwatak/i/CODE
    func receive(_ code: String) {
        let c = code.uppercased().filter { $0.isHexDigit }
        guard c.count == 8, c != myCode else { return }
        pendingInvite = c
        d.set(c, forKey: "pendingInvite")
        Task { await refreshStatus() }
    }

    /// يسجل إن فلان دعاك. يرجع رسالة للعرض
    @discardableResult
    func claim(_ raw: String) async -> String {
        let f = FriendStore.shared
        let code = raw.uppercased().filter { $0.isHexDigit }
        guard code.count == 8 else { return L("الكود ٨ خانات") }
        guard code != myCode else { return L("هذا كودك أنت 😄") }
        do {
            let data = try await Cloud.call("darbak_claim_invite", f.auth().merging(["p_code": code]) { _, n in n })
            let name = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? String ?? ""
            await MainActor.run {
                self.pendingInvite = nil
                self.d.removeObject(forKey: "pendingInvite")
                self.canClaim = false
                self.invitedBy = true
            }
            return name.isEmpty ? L("تم ✓") : L("تم ✓ «%1$@» دعاك", "\(name)")
        } catch {
            let c = (error as? Cloud.Failure)?.code ?? ""
            if c == "already_invited" || c == "invite_too_late" {
                await MainActor.run {
                    self.pendingInvite = nil
                    self.d.removeObject(forKey: "pendingInvite")
                    self.canClaim = false
                }
            }
            switch c {
            case "already_invited": return L("مسجل إن أحد دعاك من قبل")
            case "invite_too_late": return L("كود الدعوة ينحط أول ٧ أيام بس")
            case "not_found": return L("الكود غلط، تأكد منه")
            default: return Cloud.message(for: error)
            }
        }
    }

    func pickBonus(_ t: AppTheme) {
        guard canPickBonus, bonusThemes.isEmpty else { return }
        bonusThemes.insert(t.rawValue)
        d.set(Array(bonusThemes), forKey: "bonusThemes")
        ThemeStore.shared.set(t)
    }

    // MARK: البلاغات والحظر

    func report(_ id: String, group: String?, reason: ReportReason, note: String? = nil) async {
        let f = FriendStore.shared
        var params: [String: Any] = ["p_target": id, "p_reason": reason.rawValue]
        if let group { params["p_group"] = group } else { params["p_group"] = NSNull() }
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        params["p_note"] = trimmed.isEmpty ? NSNull() : String(trimmed.prefix(200))
        do {
            _ = try await Cloud.call("darbak_report", f.auth().merging(params) { _, n in n })
            await f.show(L("وصل بلاغك ✓ بنراجعه"))
        } catch {
            await f.show(Cloud.message(for: error))
        }
    }

    func isBlocked(_ id: String) -> Bool { blocked.contains(id.lowercased()) }

    func block(_ id: String) {
        blocked.insert(id.lowercased())
        d.set(Array(blocked), forKey: "blockedUsers")
        Haptics.tap()
    }

    func unblock(_ id: String) {
        blocked.remove(id.lowercased())
        d.set(Array(blocked), forKey: "blockedUsers")
    }
}

// MARK: - أزرار الإبلاغ والحظر (في صفحة الشخص)

struct ReportBlockBar: View {
    let id: String
    let name: String
    var group: String? = nil
    @ObservedObject private var community = CommunityStore.shared
    @State private var askReport = false
    @State private var askBlock = false
    @State private var askNote = false
    @State private var noteText = ""

    var body: some View {
        HStack(spacing: 10) {
            Button {
                askReport = true
            } label: {
                Label(L("إبلاغ"), systemImage: "exclamationmark.bubble.fill")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.orange))

            if community.isBlocked(id) {
                Button {
                    community.unblock(id)
                } label: {
                    Label(L("فك الحظر"), systemImage: "hand.raised.slash.fill")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.text2))
            } else {
                Button {
                    askBlock = true
                } label: {
                    Label(L("حظر"), systemImage: "hand.raised.fill")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.pink))
            }
        }
        .confirmationDialog(L("وش المشكلة في «%1$@»؟", "\(name)"), isPresented: $askReport, titleVisibility: .visible) {
            ForEach(ReportReason.allCases) { r in
                Button(L(r.rawValue)) {
                    if r == .other {
                        noteText = ""
                        askNote = true   // نطلب منه يكتب السبب
                    } else {
                        Task { await community.report(id, group: group, reason: r) }
                    }
                }
            }
            Button(L("إلغاء"), role: .cancel) {}
        }
        .alert(L("وش السبب؟"), isPresented: $askNote) {
            TextField(L("اكتب سبب البلاغ…"), text: $noteText)
            Button(L("إرسال")) {
                Task { await community.report(id, group: group, reason: .other, note: noteText) }
            }
            Button(L("إلغاء"), role: .cancel) {}
        } message: {
            Text(L("اكتب تفاصيل المشكلة ويوصل البلاغ للإدارة."))
        }
        .confirmationDialog(L("تحظر «%1$@»؟", "\(name)"), isPresented: $askBlock, titleVisibility: .visible) {
            Button(L("حظر"), role: .destructive) {
                community.block(id)
            }
            Button(L("إلغاء"), role: .cancel) {}
        } message: {
            Text(L("ما بيطلع لك اسمه في الصدارة والقروبات، وتقدر تفك الحظر من الإعدادات."))
        }
    }
}

// MARK: - تحديث حي للصدارة والقروب (صامت، وأنت فاتح الشاشة فقط)

/// كل ١٥ ثانية وأنت فاتح الشاشة: نزامن ونحدّث الصدارة والقروب بصمت (بدون سحب ولا نصوص).
/// الأرقام تتغيّر لحالها قدامك. يوقف أول ما تطلع من الشاشة أو يروح التطبيق بالخلفية.
private struct LiveBoardRefresh: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var timer: Timer?

    func body(content: Content) -> some View {
        content
            .onAppear { start() }
            .onDisappear { stop() }
            .onChange(of: phase) { p in p == .active ? start() : stop() }
    }

    private func start() {
        guard timer == nil, phase == .active else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in
            Task {
                await FriendStore.shared.sync()                       // يحدّث القروبات
                await MainActor.run { CommunityStore.shared.reloadTick += 1 }  // يحدّث الصدارة العامة
            }
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }
}

extension View {
    func liveBoardRefresh() -> some View { modifier(LiveBoardRefresh()) }
}

// MARK: - صفحة الصدارة (تبويب لحالها)

struct LeaderboardTab: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject private var community = CommunityStore.shared
    /// سجل الأبطال (من زر 🏆 في الرئيسية): الصدارة العامة + أبطال اللي فات بنفس الفترة
    var champions = false
    /// فترة واحدة تتحكم في الصدارة وأبطال اللي فات معاً (اليوم/الأسبوع/الشهر)
    @State private var period: BoardPeriod = .day
    /// العام (كل الناس) ولا فئتي (نفس رتبتك) — في سجل الأبطال فقط
    @State private var tierScope = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if champions {
                        ScreenTitle(title: L("سجل الأبطال 🏆"), subtitle: L("أكثر الناس مشياً في خطوتك"))
                            .padding(.top, 14)
                    } else {
                        ScreenTitle(title: L("الصدارة"), subtitle: L("أكثر الناس مشياً في خطوتك"))
                    }

                    if !Cloud.isConfigured {
                        Text(L("القروبات مو مفعلة في هذي النسخة."))
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    } else if !friends.consented {
                        consentCard
                    } else if !friends.hasName {
                        nameCard
                    } else {
                        if champions {
                            Picker("", selection: $tierScope) {
                                Text(L("العام")).tag(false)
                                Text(L("فئتي")).tag(true)
                            }
                            .pickerStyle(.segmented)
                            if tierScope {
                                Text(L("ناس في نفس رتبتك — منافسة عادلة"))
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundStyle(Palette.text3)
                            }
                        }
                        LeaderboardSection(period: $period, tier: champions && tierScope)
                        if champions { ChampionsHistory(period: period, tier: tierScope) }
                    }
                }
                .padding(.horizontal, 18)
                .screenWidth()
                .padding(.bottom, 30)
            }
            .refreshable {
                await friends.sync(force: true)
                await MainActor.run { community.reloadTick += 1 }
            }
        }
        .liveBoardRefresh()
    }

    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("قبل ما تشوف الصدارة"), systemImage: "hand.raised.fill")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(L("عشان تنافس، خطوتك يرسل للسيرفر اسمك ومستواك ومجموع خطواتك اليومي بس. وما يطلع اسمك للناس إلا لو شغلت «اظهر في الصدارة» بنفسك."))
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    friends.consented = true
                    Task { await friends.sync(force: true) }
                } label: {
                    Label(L("أوافق"), systemImage: "checkmark")
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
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
        .glassCard(tint: Palette.cyan)
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("عرّف بنفسك"))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            NameEditor()
        }
        .padding(16)
        .glassCard()
    }
}

// MARK: - لوحة الصدارة

struct LeaderboardSection: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject private var community = CommunityStore.shared
    @ObservedObject private var plus = PlusStore.shared
    @Binding var period: BoardPeriod
    /// فئتي: صدارة ناس في نفس رتبتك بدل العامة
    var tier: Bool = false
    @State private var loading = false
    @State private var failed = false
    @State private var selected: BoardRow?

    private var cached: Leaderboard? { tier ? community.tierCache[period] : community.cache[period] }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !community.board {
                joinCard
            }

            Picker("", selection: $period) {
                ForEach(BoardPeriod.allCases) { p in
                    Text(p.title).tag(p)
                }
            }
            .pickerStyle(.segmented)

            if let b = cached {
                if let me = b.me {
                    myRank(me, total: b.total)
                }
                listCard(b)
            } else if loading {
                ProgressView().tint(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else if failed {
                Text(L("ما قدرنا نجيب الصدارة. اسحب لتحت وجرب مرة ثانية."))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(radius: 18, tint: Palette.orange)
            }
        }
        .task(id: "\(tier ? "t" : "a")-\(period.rawValue)-\(community.reloadTick)") { await load() }
        .sheet(item: $selected) { r in
            BoardPersonSheet(row: r)
                .appEnvironment()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    func load() async {
        loading = true
        do {
            if tier { try await community.loadTier(period) } else { try await community.load(period) }
            failed = false
        } catch {
            failed = cached == nil
        }
        loading = false
    }

    private var joinCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("اسمك مو ظاهر في الصدارة"), systemImage: "trophy.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(L("لو شغلتها يطلع اسمك ومستواك ومجموع خطواتك لكل مستخدمين خطوتك. تقدر تطفيها أي وقت."))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Haptics.tap()
                Task {
                    await community.setBoard(true)
                    await load()
                }
            } label: {
                Label(L("اظهر في الصدارة"), systemImage: "checkmark")
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.gold, Palette.orange]))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: Palette.gold)
    }

    private func myRank(_ me: Leaderboard.Me, total: Int) -> some View {
        HStack(spacing: 12) {
            Text("#\(Fmt.num(me.rank))")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("مركزك %1$@", "\(period.title)"))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("من %1$@ شخص", "\(Fmt.num(total))"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            Spacer()
            Text(Fmt.num(me.steps))
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.cyan)
        }
        .padding(16)
        .glassCard(tint: Palette.gold)
    }

    private func listCard(_ b: Leaderboard) -> some View {
        let rows = b.rows.filter { !community.isBlocked($0.id) }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L("الصدارة · %1$@", "\(period.title)"))
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(L("أول ١٠٠"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
            .padding(.bottom, 4)
            if rows.isEmpty {
                Text(L("باقي ما فيه أحد. كن أول واحد 🔥"))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .padding(.vertical, 8)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                row(r)
                if i < rows.count - 1 {
                    Divider().overlay(Color.white.opacity(0.06))
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private func row(_ r: BoardRow) -> some View {
        let me = friends.isMe(id: r.id)
        return HStack(spacing: 12) {
            Group {
                if r.rank <= 3 {
                    Text(["🥇", "🥈", "🥉"][r.rank - 1]).font(.system(size: 20))
                } else {
                    Text(Fmt.num(r.rank))
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
            }
            .frame(width: 28)
            MemberAvatar(name: me ? friends.trimmedName : r.name, level: r.level, plus: me ? plus.paidActive : r.plus, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(me ? L("%1$@ (أنت)", "\(friends.trimmedName)") : r.name)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(me ? Palette.cyan : .white)
                        .lineLimit(1)
                    StreakBadge(days: me ? StreakStore.shared.current : (r.streak ?? 0))
                }
                Text(L("%1$@ · مستوى %2$@", "\(Rank.of(level: r.level).title)", "\(Fmt.num(r.level))"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
            Spacer(minLength: 4)
            Text(Fmt.num(r.steps))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(me ? Palette.cyan : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !me else { return }
            Haptics.tap()
            selected = r
        }
    }
}

/// لما تضغط على أحد في الصدارة
struct BoardPersonSheet: View {
    let row: BoardRow

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 12) {
                MemberAvatar(name: row.name, level: row.level, plus: row.plus, size: 64)
                    .padding(.top, 30)
                Text(row.name)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("%1$@ · مستوى %2$@", "\(Rank.of(level: row.level).title)", "\(Fmt.num(row.level))"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                Text(L("المركز %1$@ · %2$@ خطوة", "\(Fmt.num(row.rank))", "\(Fmt.num(row.steps))"))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.gold)
                ReportBlockBar(id: row.id, name: row.name)
                    .padding(.top, 10)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .screenWidth()
        }
    }
}

// MARK: - بطاقة الدعوة (في الإعدادات)

struct InviteCard: View {
    @ObservedObject private var community = CommunityStore.shared
    @State private var code = ""
    @State private var result: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("ادعُ أخوياك 🎁"), systemImage: "gift.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(community.bonusThemes.isEmpty
                 ? L("لو ٣ من أخوياك حمّلوا التطبيق بكودك ووصل كل واحد منهم هدفه، تاخذ ثيم من اختيارك هدية.")
                 : L("شكراً إنك جبت أخوياك 💛 الهدية مرة وحدة بس، بس تقدر تكمل تدعوهم عشان تتنافسون."))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("كودك"))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text3)
                    Text(community.myCode)
                        .font(.system(size: 20, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Palette.gold)
                        .environment(\.layoutDirection, .leftToRight)
                }
                Spacer()
                ShareLink(item: community.inviteText) {
                    Label(L("أرسله"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.gold))
            }

            if community.bonusThemes.isEmpty && !community.invitees.isEmpty {
                progress
            }

            Text(status)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(community.canPickBonus || !community.bonusThemes.isEmpty ? Palette.green : Palette.gold)

            if community.canClaim && !community.invitedBy {
                Divider().overlay(Color.white.opacity(0.08))
                Text(L("أحد دعاك؟ حط كوده"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                HStack(alignment: .bottom, spacing: 8) {
                    InputField(title: L("كود الدعوة"), text: $code, placeholder: L("مثلا A1B2C3D4"))
                    Button(L("تم")) {
                        hideKeyboard()
                        busy = true
                        Task {
                            result = await community.claim(code)
                            busy = false
                            await community.refreshStatus()
                        }
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                    .disabled(busy || code.filter(\.isHexDigit).count != 8)
                    .padding(.bottom, 6)
                }
            }
            if let result {
                Text(result)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.cyan)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: Palette.gold)
        .task { await community.refreshStatus() }
    }

    private var status: String {
        if let t = community.bonusThemes.first, let theme = AppTheme(rawValue: t) {
            return L("هديتك: ثيم %1$@ ✓", "\(theme.title)")
        }
        if community.canPickBonus {
            return L("عندك هدية! 🎉 اختار ثيمك من فوق")
        }
        if community.pendingInvites > 0 {
            return L("%1$@ من %2$@ وصلوا هدفهم", "\(Fmt.num(min(community.invited, CommunityStore.giftNeeded)))", "\(Fmt.num(CommunityStore.giftNeeded))")
        }
        return L("ما دعيت أحد للحين")
    }

    /// شريط التقدم وقائمة اللي استعملوا كودك
    private var progress: some View {
        let done = min(community.invited, CommunityStore.giftNeeded)
        let need = CommunityStore.giftNeeded
        let shown = Array(community.invitees.prefix(need))
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: [Palette.gold, Palette.orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(g.size.width * CGFloat(done) / CGFloat(need), done > 0 ? 8 : 0))
                }
            }
            .frame(height: 8)
            ForEach(Array(shown.enumerated()), id: \.offset) { _, p in
                HStack(spacing: 10) {
                    Image(systemName: p.goal ? "checkmark" : "hourglass")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(p.goal ? Palette.green : Palette.orange)
                        .frame(width: 24, height: 24)
                        .background((p.goal ? Palette.green : Palette.orange).opacity(0.15), in: Circle())
                    Text(p.goal ? L("%1$@ · وصل هدفه", p.name) : L("%1$@ · حمّل، باقي يوصل هدفه", p.name))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            if shown.count < need {
                ForEach(shown.count..<need, id: \.self) { i in
                    HStack(spacing: 10) {
                        Text(Fmt.num(i + 1))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text3)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.07), in: Circle())
                        Text(L("باقي واحد"))
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                }
            }
        }
    }
}

// MARK: - المحظورين (في الإعدادات)

struct BlockedCard: View {
    @ObservedObject private var community = CommunityStore.shared

    var body: some View {
        if !community.blocked.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label(L("المحظورين"), systemImage: "hand.raised.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("عندك %1$@ محظور. ما تطلع لك أسماءهم في الصدارة والقروبات.", "\(Fmt.num(community.blocked.count))"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text2)
                Button(L("فك الحظر عن الكل")) {
                    for id in community.blocked { community.unblock(id) }
                }
                .buttonStyle(SoftButtonStyle(color: Palette.text2))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        }
    }
}


// MARK: - شاشة «جاك ثيم هدية»

struct GiftThemeSheet: View {
    @ObservedObject private var community = CommunityStore.shared
    @ObservedObject private var theme = ThemeStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                Text("🎁")
                    .font(.system(size: 64))
                    .padding(.top, 30)
                Text(L("جاك ثيم هدية!"))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("٣ من أخوياك حمّلوا خطوتك بكودك ووصلوا هدفهم. اختار ثيم واحد، ويصير لك للأبد."))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(AppTheme.allCases.filter { !ThemeStore.allowed($0) }) { t in
                        Button {
                            Haptics.success()
                            community.pickBonus(t)
                            dismiss()
                        } label: {
                            VStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(hex: t.surfaces[0]), Color(hex: t.surfaces[2])],
                                                         startPoint: .top, endPoint: .bottom))
                                    .overlay(
                                        Circle()
                                            .fill(LinearGradient(colors: t.accents.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(width: 30, height: 30)
                                    )
                                    .frame(height: 80)
                                Text(t.title)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                            .padding(10)
                            .glassCard(radius: 20)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                Button(L("بعدين")) { dismiss() }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text3)
                Spacer(minLength: 0)
            }
            .screenWidth()
        }
    }
}
