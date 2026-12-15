// خطوتك — © 0xF8D
//
// القروب: مجموعات بكود من ٨ خانات.
// - المشترك في «خطوتك بلس» ينشئ لين ٣ قروبات (كل قروب لين ٥٠ شخص)، والدخول مجاني للكل.
// - القروب العام: تدخل بالكود على طول. الخاص: يوصل طلب للمالك ويقبلك أو يرفضك.
// - المالك يعطي إشراف، وينقل الملكية، ويطلع أحد، ويسوي تحديات.
// - اسمك وخطواتك يتحدثون كل دقيقة والتطبيق مفتوح (وبالخلفية لما iOS يسمح).
// السيرفر: Supabase (الدوال في supabase/schema.sql و groups.sql).

import SwiftUI
import UIKit

// MARK: - الاتصال بالسيرفر

enum Cloud {
    struct Failure: Error {
        let code: String
    }

    static var isConfigured: Bool {
        !CloudSecrets.url.isEmpty && !CloudSecrets.anonKey.isEmpty
    }

    /// السيرفر يقبل رقم النسخة؟ (لو ما انضاف admin.sql يرجع false ونكمل بدونه)
    static var versionSupported = true

    static func call(_ fn: String, _ params: [String: Any]) async throws -> Data {
        try await call(fn, body: try JSONSerialization.data(withJSONObject: params))
    }

    static func call(_ fn: String, body: Data) async throws -> Data {
        var base = CloudSecrets.url
        while base.hasSuffix("/") { base.removeLast() }
        guard isConfigured, let url = URL(string: base + "/rest/v1/rpc/" + fn) else {
            throw Failure(code: "not_configured")
        }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(CloudSecrets.anonKey, forHTTPHeaderField: "apikey")
        if CloudSecrets.anonKey.hasPrefix("eyJ") {
            req.setValue("Bearer \(CloudSecrets.anonKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body

        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: req)
        } catch {
            throw Failure(code: "offline")
        }
        let (data, response) = result
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw Failure(code: (obj?["message"] as? String) ?? "http_\(status)")
        }
        return data
    }

    static func message(for error: Error) -> String {
        switch (error as? Failure)?.code ?? "" {
        case "offline": return L("ما فيه اتصال بالإنترنت")
        case "not_found": return L("الكود غلط، تأكد منه")
        case "banned": return L("المالك طلعك من القروب")
        case "full": return L("القروب مليان (٥٠ شخص)")
        case "too_many": return L("وصلت الحد: ٣ قروبات")
        case "name_required": return L("اكتب اسمك أول")
        case "group_name_required": return L("اكتب اسم القروب")
        case "plus_required": return L("إنشاء القروبات لمشتركين خطوتك بلس")
        case "not_owner": return L("هذي للمالك أو المشرف")
        case "not_configured": return L("القروبات مو مفعلة في هذي النسخة")
        case "server_old": return L("السيرفر يحتاج تحديث (شغّل ملفات supabase الجديدة)")
        case "nudge_wait": return L("تقدر تنكز نفس الشخص مرة كل ٦ ساعات")
        case "not_self": return L("ما تقدر تشيل الأدمن عن نفسك")
        case "not_admin": return L("هذي للأدمن بس")
        case "consent_required": return L("لازم توافق على المشاركة أول")
        case "bad_name": return L("الاسم فيه كلمة غير مناسبة")
        default: return L("صار خطأ، جرب مرة ثانية")
        }
    }
}

// MARK: - البيانات

struct GroupMember: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let emoji: String
    let level: Int
    let week: String?
    let days: [Int]
    let updated: Double
    var plus: Bool? = nil
    var role: String? = nil
    var streak: Int? = nil
    /// رقمه في «أول ٥٠»
    var pioneer: Int? = nil
    /// مفعّل «إخفاء ظهوري»
    var hidden: Bool? = nil

    var updatedAt: Date { Date(timeIntervalSince1970: updated) }
    var isPlus: Bool { plus ?? false }
    var isOwner: Bool { role == "owner" }
    var isAdmin: Bool { role == "admin" }
}

/// طلب دخول لقروب خاص (يشوفه المالك والمشرفين)
struct JoinRequest: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let level: Int
    var plus: Bool? = nil
}

/// قروب طلبت تدخله وتنتظر الموافقة
struct PendingGroup: Codable, Identifiable, Equatable {
    let code: String
    let name: String
    var id: String { code }
}

struct ChallengeStanding: Codable, Equatable {
    let id: String
    let total: Int
    let reached: Double?
}

/// تحدي القروب
struct GroupChallenge: Codable, Equatable, Identifiable {
    let id: Int
    let metric: String      // steps / floors / distance / goal_days
    let kind: String        // race / total
    let target: Int
    let start: String       // yyyy-MM-dd
    let end: String
    let standings: [ChallengeStanding]

    var isRace: Bool { kind == "race" }
    var startDate: Date? { FriendStore.dayKey(start) }
    var endDate: Date? { FriendStore.dayKey(end) }

    /// خلص؟ (حسب تاريخ جوالك)
    var ended: Bool {
        guard let e = endDate else { return false }
        return AppCalendar.startOfToday() > e
    }

    /// كم يوم باقي (اليوم محسوب)
    var daysLeft: Int {
        guard let e = endDate else { return 0 }
        let n = AppCalendar.local.dateComponents([.day], from: AppCalendar.startOfToday(), to: e).day ?? 0
        return max(n + 1, 0)
    }

    var totalDays: Int {
        guard let s = startDate, let e = endDate else { return 1 }
        return (AppCalendar.local.dateComponents([.day], from: s, to: e).day ?? 0) + 1
    }
}

struct CloudGroup: Codable, Identifiable, Equatable {
    let code: String
    let name: String
    let owner: String
    let members: [GroupMember]
    var isPrivate: Bool? = nil
    var requests: [JoinRequest]? = nil
    var challenge: GroupChallenge? = nil

    var id: String { code }
    var privateGroup: Bool { isPrivate ?? false }
    var pendingRequests: [JoinRequest] { requests ?? [] }

    enum CodingKeys: String, CodingKey {
        case code, name, owner, members, requests, challenge
        case isPrivate = "private"
    }
}

// MARK: - المخزن

final class FriendStore: ObservableObject {
    static let shared = FriendStore()

    private let d = UserDefaults.standard
    private let groupsKey = "cloudGroups"

    @Published var name: String {
        didSet {
            d.set(name, forKey: "profileName")
            profileChanged()
        }
    }
    @Published var emoji: String {
        didSet {
            d.set(emoji, forKey: "profileEmoji")
            profileChanged()
        }
    }
    @Published private(set) var groups: [CloudGroup] = []
    /// قروبات طلبت تدخلها (خاصة) وتنتظر الموافقة
    @Published private(set) var pending: [PendingGroup] = []
    /// القروب المفتوح في الصفحة
    @Published var selectedCode: String? {
        didSet { d.set(selectedCode, forKey: "selectedGroup") }
    }
    @Published private(set) var busy = false
    @Published private(set) var offline = false
    @Published private(set) var lastSync: Date?
    /// صلاحية الأدمن: السيرفر هو اللي يقرر (جدول darbak_admins)
    @Published private(set) var isAdmin = false
    private var adminChecked = false
    /// يزيد لما تفتح رابط قروب (عشان ننقلك لصفحة القروب)
    @Published private(set) var importTick = 0
    @Published var pendingCode = ""
    @Published var toast: String?

    private(set) var myID: String
    private var secret: String
    /// وافق على مشاركة اسمه وخطواته مع القروب (مطلوب قبل أي إرسال للسيرفر)
    @Published var consented: Bool {
        didSet { d.set(consented, forKey: "shareConsent") }
    }
    /// إخفاء ظهوري: اللي معك ما يشوفون «آخر تحديث» ولا «متصل»
    @Published private(set) var hideSeen: Bool = UserDefaults.standard.bool(forKey: "hideSeen")

    func setHideSeen(_ on: Bool) {
        hideSeen = on
        d.set(on, forKey: "hideSeen")
        d.set(true, forKey: "hideSeenDirty")
        pushHideSeen()
    }

    /// يرسل الإعداد للسيرفر (ويعيد المحاولة مع المزامنة لو فشل)
    func pushHideSeen() {
        guard d.bool(forKey: "hideSeenDirty"), Cloud.isConfigured, consented, hasName else { return }
        let on = hideSeen
        Task {
            do {
                _ = try await Cloud.call("darbak_set_hidden", auth().merging(["p_on": on]) { _, n in n })
                await MainActor.run { if self.hideSeen == on { self.d.set(false, forKey: "hideSeenDirty") } }
            } catch {}
        }
    }
    private var timer: Timer?
    private var syncing = false
    private var dirty = true
    private var lastPush = Date.distantPast
    private var lastStatus = Date.distantPast
    private var nameWork: DispatchWorkItem?
    private var bgTask: UIBackgroundTaskIdentifier = .invalid
    /// السيرفر فيه groups.sql؟ (لو لا، نرسل البروفايل بالشكل القديم)
    private var serverV2 = true
    /// أرقام آخر ٣٥ يوم (للتحديات): "2026-11-28" → [s, f, m, g]
    private var dailyCache: [String: [String: Any]] = [:]
    private var lastDailyBuild = Date.distantPast
    private var lastDailyFull = Date.distantPast

    init() {
        let saved = (d.string(forKey: "profileName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if saved.isEmpty {
            // اسم تلقائي أول مرة (Walker1234)، ويقدر يغيره من الإعدادات
            let auto = Self.autoName()
            d.set(auto, forKey: "profileName")
            name = auto
        } else {
            name = saved
        }
        emoji = d.string(forKey: "profileEmoji") ?? "🦁"
        consented = d.bool(forKey: "shareConsent")
        selectedCode = d.string(forKey: "selectedGroup")
        if let id = d.string(forKey: "profileID"), UUID(uuidString: id) != nil {
            myID = id.lowercased()
        } else {
            let id = UUID().uuidString.lowercased()
            d.set(id, forKey: "profileID")
            myID = id
        }
        if let s = d.string(forKey: "profileSecret"), s.count >= 16 {
            secret = s
        } else {
            let s = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
            d.set(s, forKey: "profileSecret")
            secret = s
        }
        if let data = d.data(forKey: groupsKey),
           let list = try? JSONDecoder().decode([CloudGroup].self, from: data) {
            groups = list
        }
        // ترحيل مرة وحدة (بعد اكتمال التهيئة): من وافق على الشروط من قبل، نفعّل له المشاركة
        // تلقائيًا (مفصحٌ عنها بصفحة الموافقة، ويقدر يخفي ظهوره من الإعدادات)
        if !d.bool(forKey: "consentMigrated") {
            d.set(true, forKey: "consentMigrated")
            if UserDefaults.standard.integer(forKey: Onboarding.key) >= Onboarding.version && !consented {
                consented = true
            }
        }
    }

    var trimmedName: String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
    }

    var hasName: Bool { !trimmedName.isEmpty }

    static func autoName() -> String { "Walker" + String(Int.random(in: 1000...9999)) }

    /// تغيير الاسم من الإعدادات: السيرفر يتأكد إنه مو مأخوذ (وأقل شي ٣ حروف).
    /// يرجع رسالة الخطأ، أو nil لو انحفظ.
    func setName(_ raw: String) async -> String? {
        let n = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        guard n.count >= 3 else { return L("الاسم لازم ٣ حروف أو أكثر") }
        if n == trimmedName { return nil }
        guard Cloud.isConfigured, consented else {
            await MainActor.run { self.name = n }
            return nil
        }
        do {
            let data = try await Cloud.call("darbak_set_name", auth().merging(["p_name": n]) { _, new in new })
            let r = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? String ?? ""
            switch r {
            case "ok":
                await MainActor.run { self.name = n }
                return nil
            case "taken": return L("الاسم مأخوذ، جرب غيره")
            case "short": return L("الاسم لازم ٣ حروف أو أكثر")
            default: return L("ما قدرنا نحفظ الاسم، جرب مرة ثانية")
            }
        } catch {
            // السيرفر القديم (بدون v10) ما عنده الدالة: نحفظه عادي
            if let code = (error as? Cloud.Failure)?.code, code.contains("darbak_set_name") || code.hasPrefix("http_404") {
                await MainActor.run { self.name = n }
                return nil
            }
            return L("ما قدرنا نحفظ الاسم، تأكد من النت وجرب مرة ثانية")
        }
    }

    func isOwner(_ g: CloudGroup) -> Bool { g.owner.lowercased() == myID }

    func isMe(_ m: GroupMember) -> Bool { m.id.lowercased() == myID }

    func isMe(id: String) -> Bool { id.lowercased() == myID }

    /// تقدر تدير القروب؟ (المالك أو مشرف)
    func canManage(_ g: CloudGroup) -> Bool {
        isOwner(g) || g.members.contains { isMe($0) && $0.isAdmin }
    }

    /// كم قروب أنت مالكه
    var ownedCount: Int { groups.filter { isOwner($0) }.count }

    var selectedGroup: CloudGroup? {
        groups.first { $0.code == selectedCode } ?? groups.first
    }

    static func dayKey(_ s: String) -> Date? {
        keyFormatter.date(from: s).map { AppCalendar.local.startOfDay(for: $0) }
    }

    static func key(for date: Date) -> String {
        keyFormatter.string(from: date)
    }

    /// بداية الأسبوع (الأحد) بصيغة 2026-11-22
    static var weekKey: String {
        let start = AppCalendar.local.dateInterval(of: .weekOfYear, for: Date())?.start ?? AppCalendar.startOfToday()
        return keyFormatter.string(from: start)
    }

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    // MARK: التحديث كل دقيقة

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { await self?.sync() }
        }
        Task { await sync(force: true) }
    }

    /// يرسل خطواتك واسمك، ويجيب آخر أرقام القروبات
    func sync(force: Bool = false) async {
        guard Cloud.isConfigured else { return }
        await pullRename()
        let plan: (Bool, Data)? = await MainActor.run {
            guard self.hasName, self.consented, !self.syncing else { return nil }
            self.syncing = true
            // وضع العرض: ما نرسل أرقام وهمية للسيرفر
            let push = !DemoMode.on && (force || self.dirty || Date().timeIntervalSince(self.lastPush) > 50)
            return (push, self.profilePayload())
        }
        guard let plan else { return }
        do {
            if plan.0 {
                try await saveProfile(plan.1)
                await MainActor.run {
                    self.lastPush = Date()
                    self.dirty = false
                    self.pushHideSeen()
                    PushManager.shared.sendIfNeeded()
                }
                Task { await AccountBackup.uploadIfNeeded() }
            }
            try await refreshGroups()
            await checkNudges()
            if Date().timeIntervalSince(lastStatus) > 5 * 60 {
                lastStatus = Date()
                await CommunityStore.shared.refreshStatus()
            }
        } catch {
            let isOffline = (error as? Cloud.Failure)?.code == "offline"
            await MainActor.run { self.offline = isOffline }
        }
        await MainActor.run { self.syncing = false }
    }

    /// الأدمن غيّر اسمك؟ ناخذ الاسم الجديد قبل ما نرسل القديم (كل ٥ دقايق)
    private var lastNameCheck = Date.distantPast
    private func pullRename() async {
        guard consented, hasName, Date().timeIntervalSince(lastNameCheck) > 5 * 60 else { return }
        lastNameCheck = Date()
        guard let data = try? await Cloud.call("darbak_my_name", auth()),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let at = (obj["renamedAt"] as? NSNumber)?.doubleValue, at > d.double(forKey: "renamedSeen"),
              let newName = obj["name"] as? String, !newName.isEmpty else { return }
        await MainActor.run {
            self.d.set(at, forKey: "renamedSeen")
            if newName != self.trimmedName { self.name = newName }
        }
    }

    /// التطبيق انقفل: نرسل آخر خطواتك قبل ما iOS يوقفه (ياخذ ثواني)
    func syncOnClose() {
        guard Cloud.isConfigured, hasName, consented else { return }
        endBackgroundTask()
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "darbak.sync") { [weak self] in
            self?.endBackgroundTask()
        }
        Task {
            await self.sync(force: true)
            await MainActor.run { self.endBackgroundTask() }
        }
    }

    private func endBackgroundTask() {
        guard bgTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(bgTask)
        bgTask = .invalid
    }

    private func refreshGroups() async throws {
        let data = try await Cloud.call("darbak_my_groups", auth())
        let list = try JSONDecoder().decode([CloudGroup].self, from: data)
        var waiting: [PendingGroup]? = nil
        if serverV2, let p = try? await Cloud.call("darbak_my_requests", auth()) {
            waiting = try? JSONDecoder().decode([PendingGroup].self, from: p)
        }
        await MainActor.run {
            if let waiting, waiting != self.pending { self.pending = waiting }
            if let sel = self.selectedCode, !list.contains(where: { $0.code == sel }) {
                self.selectedCode = list.first?.code
            }
            self.afterRefresh(list)
            if list != self.groups {
                self.groups = list
                if let encoded = try? JSONEncoder().encode(list) {
                    self.d.set(encoded, forKey: self.groupsKey)
                }
            }
            self.offline = false
            self.lastSync = Date()
        }
    }

    /// يحفظ بروفايلك. لو السيرفر قديم (ما فيه groups.sql أو admin.sql) نعيد بالشكل القديم
    private func saveProfile(_ payload: Data) async throws {
        var body = payload
        if !serverV2 { body = Self.without(["p_plus", "p_daily"], body) }
        if !Cloud.versionSupported { body = Self.without(["p_version"], body) }
        do {
            _ = try await Cloud.call("darbak_save_profile", body: body)
        } catch let e as Cloud.Failure where e.code.contains("Could not find the function") {
            if serverV2 {
                serverV2 = false
                try await saveProfile(payload)
            } else if Cloud.versionSupported {
                Cloud.versionSupported = false
                try await saveProfile(payload)
            } else {
                throw e
            }
            return
        }
        if !adminChecked {
            adminChecked = true
            await checkAdmin()
        }
    }

    private static func without(_ keys: [String], _ data: Data) -> Data {
        guard var obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return data }
        for k in keys { obj.removeValue(forKey: k) }
        return (try? JSONSerialization.data(withJSONObject: obj)) ?? data
    }

    // MARK: الأدمن

    func checkAdmin() async {
        guard Cloud.isConfigured else { return }
        guard let data = try? await Cloud.call("darbak_is_admin", auth()) else { return }
        let value = ((try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Bool) ?? false
        await MainActor.run { self.isAdmin = value }
    }

    /// أوامر الأدمن (السيرفر يتأكد إنك أدمن قبل ما ينفذ)
    func adminCall(_ fn: String, _ extra: [String: Any] = [:]) async throws -> Data {
        try await Cloud.call(fn, auth().merging(extra) { _, new in new })
    }

    func auth() -> [String: Any] {
        ["p_id": myID, "p_secret": secret]
    }

    /// السر الحالي (لربط الحساب بأبل)
    var deviceSecret: String { secret }

    /// رجّعت حسابك المحفوظ بأبل: الجهاز ياخذ رقمه وسره الجديد
    func adopt(id: String, secret newSecret: String, name newName: String, emoji newEmoji: String?) {
        let lower = id.lowercased()
        d.set(lower, forKey: "profileID")
        d.set(newSecret, forKey: "profileSecret")
        myID = lower
        secret = newSecret
        consented = true
        name = newName
        if let newEmoji, !newEmoji.isEmpty { emoji = newEmoji }
        groups = []
        pending = []
        d.removeObject(forKey: groupsKey)
        Task { await sync(force: true) }
    }

    /// بياناتك جاهزة للإرسال (JSON)
    private func profilePayload() -> Data {
        let h = HealthStore.shared
        var params: [String: Any] = [
            "p_id": myID,
            "p_secret": secret,
            "p_name": trimmedName,
            "p_emoji": emoji,
            "p_level": h.progress.level.level,
            "p_week_start": Self.weekKey,
            "p_days": h.week(offset: 0).map {
                ($0.isFuture || AppCalendar.local.startOfDay(for: $0.date) < StreakStore.installDay) ? 0 : $0.steps
            }
        ]
        params["p_version"] = UpdateChecker.shared.current
        // بس الاشتراك الحقيقي أو هدية الأدمن — التجربة المجانية ما ترفع علم plus
        // في السيرفر (عشان ما تختلط مع المشتركين في لوحة الأدمن)
        params["p_plus"] = PlusStore.shared.purchased || PlusStore.shared.granted
        params["p_daily"] = dailyPayload()
        return (try? JSONSerialization.data(withJSONObject: params)) ?? Data()
    }

    // MARK: أرقام الأيام (للتحديات)

    /// اليوم وأمس كل مرة، وآخر ٣٥ يوم كل نص ساعة
    private func dailyPayload() -> [[String: Any]] {
        let h = HealthStore.shared
        let goal = AppSettings.shared.goal
        let cal = AppCalendar.local
        let today = h.today
        var map = dailyCache
        // اليوم: من القراءة المباشرة
        let s = h.todaySteps
        map[Self.key(for: today)] = ["d": Self.key(for: today), "s": s, "f": h.todayFloors,
                                     "m": Int(h.todayDistanceKm * 1000), "g": s >= goal]
        if Date().timeIntervalSince(lastDailyBuild) > 30 * 60 {
            lastDailyBuild = Date()
            Task { await self.buildDailyCache() }
        }
        let full = Date().timeIntervalSince(lastDailyFull) > 30 * 60 && dailyCache.count > 2
        if full { lastDailyFull = Date() }
        let keep: Set<String> = Set((0...(full ? 35 : 1)).compactMap { i in
            cal.date(byAdding: .day, value: -i, to: today).map { Self.key(for: $0) }
        })
        let floor = StreakStore.installDay
        return keep.compactMap { k -> [String: Any]? in
            guard let d = Self.dayKey(k) else { return nil }
            // قبل يوم تحميل البرنامج: صفر — ما يطلع في أبطال الأيام ويمسح أي أرقام قديمة في السيرفر
            if cal.startOfDay(for: d) < floor {
                return ["d": k, "s": 0, "f": 0, "m": 0, "g": false]
            }
            if let v = map[k] { return v }
            // يوم ما بنيناه للحين: خطوات بس
            let st = h.steps[d] ?? 0
            return ["d": k, "s": st, "f": 0, "m": Int(Double(st) * 0.75), "g": st >= goal]
        }
    }

    /// يقرأ الطوابق والمسافة لآخر ٣٥ يوم من «صحتي» (بالخلفية)
    private func buildDailyCache() async {
        let h = HealthStore.shared
        let goal = AppSettings.shared.goal
        let cal = AppCalendar.local
        let today = h.today
        var out: [String: [String: Any]] = [:]
        let floor = StreakStore.installDay
        for i in 1...35 {
            guard let d = cal.date(byAdding: .day, value: -i, to: today) else { continue }
            let k = Self.key(for: d)
            if cal.startOfDay(for: d) < floor {
                out[k] = ["d": k, "s": 0, "f": 0, "m": 0, "g": false]
                continue
            }
            let st = await MainActor.run { h.steps[d] ?? 0 }
            if st == 0 {
                out[k] = ["d": k, "s": 0, "f": 0, "m": 0, "g": false]
                continue
            }
            let ex = await h.dayExtras(for: d, steps: st)
            out[k] = ["d": k, "s": st, "f": ex.floors, "m": Int(ex.distanceKm * 1000), "g": st >= goal]
        }
        await MainActor.run {
            self.dailyCache = out
            self.lastDailyFull = .distantPast
            self.dirty = true
        }
    }

    /// فعّلت أو لغيت بلس
    func plusChanged() {
        profileChanged()
    }

    /// غيرت اسمك أو رمزك: نرسله بعد ثانية ونص (عشان ما نرسل مع كل حرف)
    private func profileChanged() {
        dirty = true
        nameWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { await self?.sync(force: true) }
        }
        nameWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    // MARK: إنشاء ودخول وخروج

    @discardableResult
    func createGroup(named groupName: String, isPrivate: Bool) async -> Bool {
        let n = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else {
            await show(Cloud.message(for: Cloud.Failure(code: "group_name_required")))
            return false
        }
        guard !ContentFilter.isBad(n) else {
            await show(Cloud.message(for: Cloud.Failure(code: "bad_name")))
            return false
        }
        return await run {
            let params = self.auth().merging(["p_name": n, "p_private": isPrivate]) { _, new in new }
            let data = try await self.callV2("darbak_create_group", params)
            let code = ((try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? String) ?? ""
            try await self.refreshGroups()
            await MainActor.run { self.selectedCode = code }
            return L("انشأت «%1$@» 🎉 الكود: %2$@", "\(n)", "\(code)")
        }
    }

    /// دالة جديدة (groups.sql). لو السيرفر قديم نقول للمستخدم
    func callV2(_ fn: String, _ params: [String: Any]) async throws -> Data {
        do {
            return try await Cloud.call(fn, params)
        } catch let e as Cloud.Failure where e.code.contains("Could not find the function") {
            throw Cloud.Failure(code: "server_old")
        }
    }

    @discardableResult
    func joinGroup(code raw: String) async -> Bool {
        let code = String(raw.uppercased().filter { $0.isLetter || $0.isNumber })
        guard code.count == 8 else {
            await show(L("الكود ٨ خانات (حروف وأرقام)"))
            return false
        }
        return await run {
            let params = self.auth().merging(["p_code": code]) { _, new in new }
            let data = try await Cloud.call("darbak_join_group", params)
            let reply = ((try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? String) ?? ""
            try await self.refreshGroups()
            await MainActor.run {
                self.pendingCode = ""
                if !reply.hasPrefix("pending|") { self.selectedCode = code }
            }
            if reply.hasPrefix("pending|") {
                return L("أرسلنا طلبك لـ«%1$@». انتظر لين المالك يقبلك ⏳", "\(reply.dropFirst(8))")
            }
            return L("دخلت «%1$@» 🎉", "\(reply)")
        }
    }

    func cancelRequest(_ p: PendingGroup) async {
        await run {
            _ = try await self.callV2("darbak_cancel_request", self.auth().merging(["p_code": p.code]) { _, n in n })
            try await self.refreshGroups()
            return L("لغيت طلبك")
        }
    }

    func respond(_ r: JoinRequest, in g: CloudGroup, accept: Bool) async {
        await run {
            let params = self.auth().merging(["p_code": g.code, "p_member": r.id, "p_accept": accept]) { _, n in n }
            _ = try await self.callV2("darbak_respond_request", params)
            try await self.refreshGroups()
            return accept ? L("دخل %1$@ القروب ✓", "\(r.name)") : L("رفضت طلب %1$@", "\(r.name)")
        }
    }

    func setRole(_ m: GroupMember, in g: CloudGroup, admin: Bool) async {
        await run {
            let params = self.auth().merging(["p_code": g.code, "p_member": m.id, "p_role": admin ? "admin" : "member"]) { _, n in n }
            _ = try await self.callV2("darbak_set_role", params)
            try await self.refreshGroups()
            return admin ? L("صار %1$@ مشرف", "\(m.name)") : L("شلت الإشراف من %1$@", "\(m.name)")
        }
    }

    func transfer(_ g: CloudGroup, to m: GroupMember) async {
        await run {
            let params = self.auth().merging(["p_code": g.code, "p_member": m.id]) { _, n in n }
            _ = try await self.callV2("darbak_transfer_owner", params)
            try await self.refreshGroups()
            return L("صار %1$@ المالك، وأنت مشرف", "\(m.name)")
        }
    }

    func updateGroup(_ g: CloudGroup, name: String, isPrivate: Bool) async {
        await run {
            let params = self.auth().merging(["p_code": g.code, "p_name": name, "p_private": isPrivate]) { _, n in n }
            _ = try await self.callV2("darbak_update_group", params)
            try await self.refreshGroups()
            return L("انحفظت إعدادات القروب ✓")
        }
    }

    @discardableResult
    func createChallenge(in g: CloudGroup, metric: String, kind: String, target: Int, days: Int) async -> Bool {
        await run {
            let params = self.auth().merging([
                "p_code": g.code, "p_metric": metric, "p_kind": kind, "p_target": target,
                "p_start": Self.key(for: AppCalendar.startOfToday()), "p_days": days
            ]) { _, n in n }
            _ = try await self.callV2("darbak_create_challenge", params)
            try await self.refreshGroups()
            return L("بدأ التحدي ⚡")
        }
    }

    func cancelChallenge(in g: CloudGroup) async {
        await run {
            _ = try await self.callV2("darbak_cancel_challenge", self.auth().merging(["p_code": g.code]) { _, n in n })
            try await self.refreshGroups()
            return L("انلغى التحدي")
        }
    }

    func leave(_ g: CloudGroup) async {
        let owner = isOwner(g)
        await run {
            let params = self.auth().merging(["p_code": g.code]) { _, new in new }
            _ = try await Cloud.call("darbak_leave_group", params)
            try await self.refreshGroups()
            return owner ? L("انحذف القروب") : L("طلعت من «%1$@»", "\(g.name)")
        }
    }

    func kick(_ member: GroupMember, from g: CloudGroup) async {
        await run {
            let params = self.auth().merging(["p_code": g.code, "p_member": member.id]) { _, new in new }
            _ = try await Cloud.call("darbak_kick", params)
            try await self.refreshGroups()
            return L("طلعت %1$@ من القروب", "\(member.name)")
        }
    }

    /// يرسل حسابك أول (لازم قبل أي مجموعة)، بعدين ينفذ الطلب
    @discardableResult
    func run(_ action: @escaping () async throws -> String) async -> Bool {
        let agreed = await MainActor.run { self.consented }
        guard agreed else {
            await show(Cloud.message(for: Cloud.Failure(code: "consent_required")))
            return false
        }
        let payload: Data? = await MainActor.run {
            guard self.hasName else { return nil }
            self.busy = true
            return self.profilePayload()
        }
        guard let payload else {
            await show(Cloud.message(for: Cloud.Failure(code: "name_required")))
            return false
        }
        var ok = false
        do {
            try await saveProfile(payload)
            await MainActor.run {
                self.lastPush = Date()
                self.dirty = false
            }
            let message = try await action()
            await show(message)
            ok = true
        } catch {
            await show(Cloud.message(for: error))
        }
        await MainActor.run { self.busy = false }
        if ok { await MainActor.run { Haptics.success() } }
        return ok
    }

    func show(_ message: String) async {
        await MainActor.run { self.toast = message }
    }

    // MARK: حذف الحساب (مطلوب من أبل)

    /// يحذف حسابك من السيرفر (ويطلعك من كل المجموعات)، ويبدأ من جديد في الجوال
    @discardableResult
    func deleteAccount() async -> Bool {
        guard Cloud.isConfigured else { return false }
        await MainActor.run { self.busy = true }
        do {
            _ = try await Cloud.call("darbak_delete_me", auth())
        } catch let e as Cloud.Failure where e.code == "forbidden" {
            // ما له حساب في السيرفر أصلا: نكمل ونمسح اللي في الجوال
        } catch {
            await MainActor.run { self.busy = false }
            await show(Cloud.message(for: error))
            return false
        }
        await MainActor.run {
            self.resetLocal()
            self.busy = false
            self.toast = L("انحذف حسابك وبياناتك ✓")
        }
        return true
    }

    private func resetLocal() {
        groups = []
        pending = []
        dailyCache = [:]
        d.removeObject(forKey: groupsKey)
        let id = UUID().uuidString.lowercased()
        d.set(id, forKey: "profileID")
        myID = id
        let s = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
        d.set(s, forKey: "profileSecret")
        secret = s
        consented = false
        isAdmin = false
        adminChecked = false
        dirty = true
        lastPush = .distantPast
        lastSync = nil
        name = ""
    }

    // MARK: روابط الدعوة: darbak://join/ABCD1234

    func handleURL(_ url: URL) {
        // دعوة صديق: darbak://invite/CODE أو https://0xf8d.com/khatwatak/i/CODE
        let isInviteApp = url.scheme == "darbak" && url.host == "invite"
        let isInviteWeb = (url.host ?? "").hasSuffix("0xf8d.com") && url.path.contains("/khatwatak/i/")
        if isInviteApp || isInviteWeb {
            CommunityStore.shared.receive(url.lastPathComponent)
            return
        }
        // darbak://join/CODE أو https://0xf8d.com/khatwatak/join/CODE (والرابط القديم /darbak/join/ يشتغل بعد)
        let isApp = url.scheme == "darbak" && url.host == "join"
        let isWeb = (url.host ?? "").hasSuffix("0xf8d.com") && (url.path.contains("/khatwatak/join/") || url.path.contains("/darbak/join/"))
        guard isApp || isWeb else { return }
        let code = url.lastPathComponent.uppercased().filter { $0.isLetter || $0.isNumber }
        guard code.count == 8 else { return }
        pendingCode = String(code)
        importTick += 1
        if hasName {
            Task { await joinGroup(code: String(code)) }
        }
    }

    static func inviteText(_ g: CloudGroup) -> String {
        L("يا شباب تحدوني في خطوتك 👑\nادخلوا قروبي «%1$@» بالكود: %2$@\n\n%3$@", "\(g.name)", "\(g.code)", "\(AppLinks.join(g.code).absoluteString)")
    }
}

