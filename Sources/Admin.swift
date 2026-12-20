// خطوتك — © 0xF8D
//
// لوحة الأدمن: تطلع بس للي رقمه في جدول darbak_admins في Supabase.
// السيرفر يتأكد من كل أمر (رقمك + سر جهازك)، فحتى لو أحد فتح الشاشة ما يقدر يسوي شي.

import SwiftUI
import UIKit

struct AdminStats: Decodable {
    struct Version: Decodable, Identifiable {
        let version: String
        let count: Int
        var id: String { version }
    }

    struct User: Decodable, Identifiable {
        let id: String
        let name: String
        let emoji: String
        let level: Int
        let version: String
        let updated: Double
        let groups: Int
        let weekSteps: Int
        let admin: Bool
        var plus: Bool? = nil        // مشترك (شراء أو هدية)
        var plusV: Bool? = nil       // تحقق من أبل
        var plusG: Bool? = nil       // بلس مجاني (هدية)
    }

    struct Group: Decodable, Identifiable {
        let code: String
        let name: String
        let owner: String
        let members: Int
        let created: Double
        var id: String { code }
    }

    struct Config: Decodable {
        let minVersion: String?
        let updateMessage: String?
        let title: String?
        let body: String?
        let active: Bool
        let announcementId: Int
    }

    let users: Int
    let activeDay: Int
    let activeWeek: Int
    let newWeek: Int
    let groups: Int
    let memberships: Int
    let weekSteps: Int
    let versions: [Version]
    let users_list: [User]
    let groups_list: [Group]
    let config: Config
}

/// فلتر صفحة الناس
enum PeopleFilter: String, CaseIterable, Identifiable {
    case all, subscribers, topSteps, topLevel, reported, newest, granted, inactive
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all:         return "الكل"
        case .subscribers: return "المشتركين ⭐️"
        case .topSteps:    return "الأعلى خطوات"
        case .topLevel:    return "الأعلى لفل"
        case .reported:    return "المبلَّغ عليهم"
        case .newest:      return "الجدد"
        case .granted:     return "بلس مجاني"
        case .inactive:    return "الخاملين"
        }
    }
    var icon: String {
        switch self {
        case .all:         return "person.2.fill"
        case .subscribers: return "crown.fill"
        case .topSteps:    return "flame.fill"
        case .topLevel:    return "star.fill"
        case .reported:    return "flag.fill"
        case .newest:      return "sparkles"
        case .granted:     return "gift.fill"
        case .inactive:    return "moon.zzz.fill"
        }
    }
}

struct AdminView: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject var updates = UpdateChecker.shared
    @Environment(\.dismiss) private var dismiss

    @State private var stats: AdminStats?
    @State private var extras: AdminExtras?
    @State private var more: AdminMore?
    @State private var pioneerTarget: AdminStats.User?
    @State private var pioneerInput = ""
    @State private var renameTarget: AdminStats.User?
    @State private var renameInput = ""
    @State private var loading = false
    @State private var error: String?
    @State private var filled = false
    @State private var tab = 0
    @State private var search = ""
    @State private var peopleFilter: PeopleFilter = .all   // فلتر الناس

    // منح بلس بمدة
    @State private var grantTarget: AdminStats.User?
    // إشعار موجّه لشخص
    @State private var pushTarget: AdminStats.User?
    @State private var pushTitle = ""
    @State private var pushBody = ""

    @State private var minVersion = ""
    @State private var updateMessage = ""
    @State private var annTitle = ""
    @State private var annBody = ""
    @State private var annActive = false

    @State private var deleteGroup: AdminStats.Group?
    @State private var deleteUser: AdminStats.User?
    @State private var adminTarget: AdminStats.User?
    @State private var toast: String?
    /// صاحب التطبيق (يتحدد في السيرفر): هو بس يشوف زر مسح السجل
    @State private var owner = false

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "ar_SA")
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        tabBar

                        if let error {
                            notice(error)
                        }

                        if let s = stats {
                            switch tab {
                            case 0: overview(s)
                            case 5:
                                if let m = more {
                                    EarningsAdminView(more: m, act: act)
                                } else {
                                    notice("شغّل ملف supabase/v9.sql عشان تطلع «أرباحي»")
                                }
                                if let e = extras {
                                    PlusAdminCard(extras: e, act: act)
                                }
                                PreviewFreeCard()
                                if let m = more {
                                    NotifyPurchasesAdminCard(more: m, act: act)
                                }
                                if let m = more, !(m.money.plusStrict ?? false) {
                                    // تختفي أول ما تتشغل: بعدها حماية بلس شغالة دايم
                                    PlusStrictAdminCard(more: m, act: act)
                                }
                            case 6:
                                if let m = more {
                                    AdminLogList(log: m.log, owner: owner, clear: clearLog)
                                } else {
                                    notice("شغّل ملف supabase/v9.sql عشان يشتغل السجل")
                                }
                            case 7:
                                BroadcastAdminCard(act: act)
                                announceCard
                            case 8:
                                if let e = extras {
                                    ChallengesAdminCard(extras: e, act: act)
                                } else {
                                    notice("شغّل ملف supabase/v5.sql عشان تطلع التحديات")
                                }
                                if let m = more {
                                    SpecialChallengeAdminCard(more: m, act: act)
                                }
                            case 9:
                                if let m = more {
                                    MaintenanceAdminCard(more: m, act: act)
                                }
                                updateCard(s)
                            case 10: ProductsAdminCard()
                            case 2: usersList(s)
                            case 3:
                                if let m = more { TopGroupsAdminCard(groups: m.topGroups) }
                                groupsList(s)
                            default:
                                if let e = extras {
                                    ReportsAdminList(extras: e, act: act)
                                } else {
                                    notice("شغّل ملف supabase/v5.sql عشان تشتغل البلاغات")
                                }
                            }
                        } else if loading {
                            ProgressView().tint(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        }
                    }
                    .padding(.horizontal, 18)
                    .screenWidth()
                    .padding(.vertical, 12)
                }
                .refreshable { await load() }
            }
            .navigationTitle("لوحة الأدمن")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .task { await load() }
        .overlay(alignment: .top) { toastView }
        .animation(.easeInOut(duration: 0.25), value: toast)
        .confirmationDialog(deleteGroup.map { "تحذف مجموعة «\($0.name)» لكل أعضائها؟" } ?? "",
                            isPresented: Binding(get: { deleteGroup != nil }, set: { if !$0 { deleteGroup = nil } }),
                            titleVisibility: .visible,
                            presenting: deleteGroup) { g in
            Button("احذف المجموعة", role: .destructive) {
                Task { await act("darbak_admin_delete_group", ["p_code": g.code], done: "انحذفت المجموعة") }
            }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog(adminTarget.map { $0.admin ? "تشيل الأدمن عن «\($0.name)»؟" : "متأكد تخلي «\($0.name)» أدمن؟" } ?? "",
                            isPresented: Binding(get: { adminTarget != nil }, set: { if !$0 { adminTarget = nil } }),
                            titleVisibility: .visible,
                            presenting: adminTarget) { u in
            Button(u.admin ? "شيل الأدمن" : "خله أدمن", role: u.admin ? .destructive : nil) {
                Task {
                    await act("darbak_admin_set_admin", ["p_member": u.id, "p_on": !u.admin],
                              done: u.admin ? "انشال الأدمن عن \(u.name)" : "صار \(u.name) أدمن 👑")
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { u in
            Text(u.admin ? "ما عاد يقدر يفتح لوحة الأدمن." : "بيقدر يفتح لوحة الأدمن ويتحكم في كل شي: يحذف حسابات وقروبات، ويغير الأسعار والتحديات، ويقفل التطبيق بالتحديث الإجباري.")
        }
        .alert("رقم الرواد", isPresented: Binding(get: { pioneerTarget != nil }, set: { if !$0 { pioneerTarget = nil } }),
               presenting: pioneerTarget) { u in
            TextField("من ١ لين ١٠٠ (فاضي = شيله)", text: $pioneerInput)
                .keyboardType(.numberPad)
            Button("حفظ") {
                let n = Int(pioneerInput)
                Task {
                    await act("darbak_admin_set_pioneer", ["p_member": u.id, "p_no": n.map { $0 as Any } ?? NSNull()],
                              done: n.map { "صار \(u.name) رقم #\($0) في الرواد" } ?? "انشال رقم الرواد عن \(u.name)")
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { u in
            Text("رقم «\(u.name)» في شارة أول ١٠٠")
        }
        .alert("غيّر الاسم", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } }),
               presenting: renameTarget) { u in
            TextField("الاسم الجديد", text: $renameInput)
            Button("حفظ") {
                let n = renameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { await act("darbak_admin_rename", ["p_member": u.id, "p_name": n], done: "صار اسمه «\(n.isEmpty ? "مستخدم" : n)»") }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { u in
            Text("الاسم الحالي: «\(u.name)». لو تركته فاضي يصير «مستخدم»")
        }
        .confirmationDialog(deleteUser.map { "تحذف حساب «\($0.name)»؟ يطلع من كل المجموعات" } ?? "",
                            isPresented: Binding(get: { deleteUser != nil }, set: { if !$0 { deleteUser = nil } }),
                            titleVisibility: .visible,
                            presenting: deleteUser) { u in
            Button("احذف الحساب", role: .destructive) {
                Task { await act("darbak_admin_delete_user", ["p_member": u.id], done: "انحذف الحساب") }
            }
            Button("إلغاء", role: .cancel) {}
        }
        // منح بلس مجاني: اختر المدة
        .confirmationDialog(grantTarget.map { "فعّل بلس لـ «\($0.name)» — كم المدة؟" } ?? "",
                            isPresented: Binding(get: { grantTarget != nil }, set: { if !$0 { grantTarget = nil } }),
                            titleVisibility: .visible,
                            presenting: grantTarget) { u in
            Button("٧ أيام") { grantPlus(u, days: 7, label: "٧ أيام") }
            Button("شهر") { grantPlus(u, days: 30, label: "شهر") }
            Button("٣ شهور") { grantPlus(u, days: 90, label: "٣ شهور") }
            Button("سنة") { grantPlus(u, days: 365, label: "سنة") }
            Button("للأبد ∞") { grantPlus(u, days: nil, label: "للأبد") }
            Button("إلغاء", role: .cancel) {}
        } message: { _ in
            Text("بعد المدة يرجع عادي تلقائياً. «للأبد» يبقى معاه دايم.")
        }
        // إشعار موجّه لشخص واحد
        .alert(pushTarget.map { "إشعار لـ «\($0.name)»" } ?? "",
               isPresented: Binding(get: { pushTarget != nil }, set: { if !$0 { pushTarget = nil } }),
               presenting: pushTarget) { u in
            TextField("العنوان", text: $pushTitle)
            TextField("النص (اختياري)", text: $pushBody)
            Button("إرسال") {
                let t = pushTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                let b = pushBody.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { return }
                Task { await act("darbak_admin_push_one", ["p_member": u.id, "p_title": t, "p_body": b],
                                 done: "انرسل الإشعار لـ \(u.name)") }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { _ in
            Text("يوصله إشعار على جواله هو بس (لو مفعّل الإشعارات).")
        }
    }

    /// منح بلس بمدة (أيام) أو للأبد (days = nil)
    private func grantPlus(_ u: AdminStats.User, days: Int?, label: String) {
        Task {
            await act("darbak_admin_grant_plus",
                      ["p_member": u.id, "p_days": days.map { $0 as Any } ?? NSNull()],
                      done: days == nil ? "تفعّل بلس لـ \(u.name) للأبد 👑" : "تفعّل بلس لـ \(u.name) · \(label) 👑")
        }
    }

    // MARK: - التحميل والأوامر

    private func load() async {
        loading = true
        do {
            let data = try await friends.adminCall("darbak_admin_stats")
            let s = try JSONDecoder().decode(AdminStats.self, from: data)
            stats = s
            if let e = try? await friends.adminCall("darbak_admin_extras") {
                extras = try? JSONDecoder().decode(AdminExtras.self, from: e)
            }
            if let m = try? await friends.adminCall("darbak_admin_more") {
                more = try? JSONDecoder().decode(AdminMore.self, from: m)
            }
            if let o = try? await friends.adminCall("darbak_admin_is_owner") {
                owner = String(decoding: o, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "true"
            }
            error = nil
            if !filled {
                filled = true
                minVersion = s.config.minVersion ?? ""
                updateMessage = s.config.updateMessage ?? ""
                annTitle = s.config.title ?? ""
                annBody = s.config.body ?? ""
                annActive = s.config.active
            }
        } catch {
            self.error = Cloud.message(for: error)
        }
        loading = false
    }

    private func act(_ fn: String, _ params: [String: Any], done: String) async {
        do {
            _ = try await friends.adminCall(fn, params)
            toast = done
            Haptics.success()
            // سجل التغييرات
            _ = try? await friends.adminCall("darbak_admin_add_log", ["p_action": done])
            await load()
            RemoteConfig.shared.refresh(force: true)
        } catch {
            toast = Cloud.message(for: error)
        }
    }

    /// مسح السجل كامل (لصاحب التطبيق بس، وما ينكتب في السجل)
    private func clearLog() async {
        do {
            _ = try await friends.adminCall("darbak_admin_clear_log")
            toast = "انمسح السجل"
            Haptics.success()
            await load()
        } catch {
            toast = Cloud.message(for: error)
        }
    }

    // MARK: - الأقسام

    private let tabs: [(Int, String, String)] = [
        (0, "نظرة عامة", "chart.bar.fill"), (5, "أرباحي", "dollarsign.circle.fill"), (7, "الإشعارات", "bell.fill"),
        (8, "التحديات", "trophy.fill"), (10, "المنتجات", "barcode"), (9, "الصيانة", "wrench.and.screwdriver.fill"), (2, "الناس", "person.2.fill"), (3, "القروبات", "person.3.fill"), (4, "البلاغات", "flag.fill"), (6, "السجل", "clock.fill")
    ]

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tabs, id: \.0) { t in
                    let on = tab == t.0
                    Button {
                        Haptics.tap()
                        tab = t.0
                    } label: {
                        Label(t.1, systemImage: t.2)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(on ? Palette.bgTop : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(on ? AnyShapeStyle(Palette.cyan) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - نظرة عامة

    private func overview(_ s: AdminStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                tile("المستخدمين", s.users, "person.2.fill", Palette.cyan)
                tile("نشطين اليوم", s.activeDay, "bolt.fill", Palette.green)
                tile("نشطين الأسبوع", s.activeWeek, "calendar", Palette.blue)
                tile("جدد هذا الأسبوع", s.newWeek, "sparkles", Palette.violet)
                tile("المجموعات", s.groups, "person.3.fill", Palette.pink)
                tile("العضويات", s.memberships, "link", Palette.orange)
                if let m = more {
                    tile("جدد اليوم", m.newToday, "person.badge.plus", Palette.green)
                    tile("مشتركين بلس", m.plus, "crown.fill", Palette.gold)
                    tile("بلس مجاني (هدية)", m.plusGranted, "gift.fill", Palette.pink)
                    tile("الرواد (أول ١٠٠)", m.pioneers, "rosette", Palette.text2)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("خطوات الكل هذا الأسبوع")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
                Text(Fmt.num(s.weekSteps))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.gold)
                    .shadow(color: Palette.gold.opacity(0.5), radius: 8)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: Palette.gold)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("النسخ عند الناس")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("نسختك: \(updates.current)")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                let top = max(s.versions.map(\.count).max() ?? 1, 1)
                ForEach(s.versions) { v in
                    HStack(spacing: 10) {
                        Text(v.version)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 64, alignment: .leading)
                        GeometryReader { g in
                            Capsule()
                                .fill(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(g.size.width * CGFloat(v.count) / CGFloat(top), 4))
                        }
                        .frame(height: 8)
                        Text(Fmt.num(v.count))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
                Text("«ما زامن» = ما شارك بياناته بعد (يتصحح أول ما يفتح التطبيق)، أو نسخة قبل 2.8")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
            .padding(16)
            .glassCard()
        }
    }

    private func tile(_ title: String, _ value: Int, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
            Text(Fmt.num(value))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.5), radius: 6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 18, tint: color)
    }

    // MARK: - التحكم

    private func updateCard(_ s: AdminStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("تحديث إجباري", systemImage: "arrow.down.app.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("اللي نسخته أقدم من الرقم هذا يطلع له شاشة «لازم تحدث» وما يقدر يكمل. أنت ما تقفل عليك.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 8) {
                InputField(title: "أقل نسخة مسموحة", text: $minVersion, placeholder: "مثلا 2.8", keyboard: .decimalPad)
                Button("آخر نسخة") {
                    minVersion = updates.current
                }
                .buttonStyle(SoftButtonStyle(color: Palette.text2))
                .padding(.bottom, 6)
            }
            InputField(title: "الرسالة (اختياري)", text: $updateMessage, placeholder: "مثلا: حدث عشان يشتغل القروب")
            HStack(spacing: 10) {
                Button {
                    hideKeyboard()
                    Task {
                        await act("darbak_admin_set_update",
                                  ["p_min_version": minVersion, "p_message": updateMessage],
                                  done: minVersion.isEmpty ? "انشال التحديث الإجباري" : "صار التحديث إجباري")
                    }
                } label: {
                    Label("حفظ", systemImage: "checkmark")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                if s.config.minVersion != nil {
                    Button {
                        minVersion = ""
                        updateMessage = ""
                        Task {
                            await act("darbak_admin_set_update", ["p_min_version": "", "p_message": ""],
                                      done: "انشال التحديث الإجباري")
                        }
                    } label: {
                        Label("شيل الإجبار", systemImage: "xmark")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.pink))
                }
            }
            Text(s.config.minVersion.map { "شغال الحين: أقل نسخة \($0)" } ?? "الحين: ما فيه تحديث إجباري")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(s.config.minVersion == nil ? Palette.text3 : Palette.orange)
        }
        .padding(16)
        .glassCard()
    }

    private var announceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("رسالة لكل الناس", systemImage: "megaphone.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("تطلع في الصفحة الرئيسية عند الكل لين يقفلونها. لو غيرت الكلام تطلع لهم من جديد.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            InputField(title: "العنوان", text: $annTitle, placeholder: "مثلا: تحدي جديد 🔥")
            InputField(title: "النص", text: $annBody, placeholder: "مثلا: الأول اليوم ياخذ لقب ملك اليوم")
            Toggle(isOn: $annActive) {
                Text("ظاهرة للناس")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .tint(Palette.gold)
            Button {
                hideKeyboard()
                Task {
                    await act("darbak_admin_set_announcement",
                              ["p_title": annTitle, "p_body": annBody, "p_active": annActive],
                              done: annActive ? "انشرت الرسالة" : "انشالت الرسالة")
                }
            } label: {
                Label(annActive ? "انشر" : "حفظ", systemImage: "paperplane.fill")
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.gold, Palette.orange]))
            .disabled(annActive && annTitle.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(16)
        .glassCard(tint: Palette.gold)
    }

    // MARK: - الناس

    /// ترتيب/تصفية الناس حسب الفلتر المختار
    private func filteredUsers(_ s: AdminStats) -> [AdminStats.User] {
        let q = search.trimmingCharacters(in: .whitespaces)
        var base = q.isEmpty ? s.users_list : s.users_list.filter { $0.name.localizedCaseInsensitiveContains(q) }
        let inactiveCut = Date().addingTimeInterval(-14 * 24 * 3600).timeIntervalSince1970
        switch peopleFilter {
        case .all:
            break
        case .subscribers:
            base = base.filter { $0.plus == true }
        case .topSteps:
            base = base.sorted { $0.weekSteps > $1.weekSteps }
        case .topLevel:
            base = base.sorted { $0.level > $1.level }
        case .reported:
            let ids = Set((extras?.reports ?? []).map { $0.target.lowercased() })
            base = base.filter { ids.contains($0.id.lowercased()) }
        case .newest:
            base = base   // القائمة أصلاً مرتبة بالأحدث نشاطاً؛ الجدد غالباً فوق
        case .granted:
            base = base.filter { $0.plusG == true }
        case .inactive:
            base = base.filter { $0.updated < inactiveCut }.sorted { $0.updated < $1.updated }
        }
        return base
    }

    private func usersList(_ s: AdminStats) -> some View {
        let list = filteredUsers(s)
        let subsCount = s.users_list.filter { $0.plus == true }.count
        return VStack(alignment: .leading, spacing: 10) {
            InputField(title: "دور بالاسم", text: $search, placeholder: "اسم الشخص")
            // فلتر الناس: منسدلة فيها كل الخيارات
            Menu {
                Picker("الفلتر", selection: $peopleFilter) {
                    ForEach(PeopleFilter.allCases) { f in
                        Label(f.label, systemImage: f.icon).tag(f)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                    Text("الفلتر: \(peopleFilter.label)")
                        .fontWeight(.bold)
                    if peopleFilter == .subscribers { Text("(\(Fmt.num(subsCount)))") }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11))
                }
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity)
                .background(Palette.cyan.opacity(0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.cyan.opacity(0.4), lineWidth: 1))
            }
            Text("\(Fmt.num(list.count)) شخص · \(peopleFilter == .all ? "الأحدث نشاطا فوق" : peopleFilter.label)")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            ForEach(list) { u in
                HStack(spacing: 10) {
                    Text(u.emoji)
                        .font(.system(size: 24))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(u.name)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if u.admin {
                                // أدمن = نجمة بيضا
                                Image(systemName: "star.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            if u.plus == true {
                                // مشترك بلس = نجمة ذهبية
                                Image(systemName: "star.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Palette.gold)
                            }
                        }
                        Text("مستوى \(Fmt.num(u.level)) · نسخة \(u.version) · \(Fmt.num(u.groups)) مجموعات")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text2)
                        Text("آخر ظهور \(Self.relative.localizedString(for: Date(timeIntervalSince1970: u.updated), relativeTo: Date()))")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Fmt.num(u.weekSteps))
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("هذا الأسبوع")
                            .font(.system(size: 9, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                    let isMe = friends.isMe(id: u.id)
                    Menu {
                            Button {
                                pushTitle = ""
                                pushBody = ""
                                pushTarget = u
                            } label: {
                                Label("إرسال إشعار", systemImage: "bell.badge.fill")
                            }
                            Button {
                                UIPasteboard.general.string = u.id
                                toast = "نسخت رقمه"
                            } label: {
                                Label("انسخ رقمه", systemImage: "doc.on.doc")
                            }
                            Button {
                                renameInput = u.name
                                renameTarget = u
                            } label: {
                                Label("غيّر اسمه", systemImage: "pencil")
                            }
                            if !isMe {
                                Button {
                                    adminTarget = u
                                } label: {
                                    Label(u.admin ? "شيل الأدمن" : "خله أدمن", systemImage: u.admin ? "person.badge.minus" : "person.badge.key.fill")
                                }
                            }
                            if let e = extras {
                                let granted = e.isGranted(u.id)
                                if granted {
                                    Button(role: .destructive) {
                                        Task { await act("darbak_admin_set_member", ["p_member": u.id, "p_field": "plus", "p_value": false],
                                                         done: "انشال بلس") }
                                    } label: {
                                        Label("شيل بلس المجاني", systemImage: "crown.fill")
                                    }
                                } else {
                                    Button {
                                        grantTarget = u
                                    } label: {
                                        Label("فعّل له بلس مجاني", systemImage: "crown.fill")
                                    }
                                }
                                let hidden = e.isHidden(u.id)
                                Button {
                                    Task { await act("darbak_admin_set_member", ["p_member": u.id, "p_field": "hidden", "p_value": !hidden],
                                                     done: hidden ? "رجع للصدارة" : "انخفى من الصدارة") }
                                } label: {
                                    Label(hidden ? "رجّعه للصدارة" : "اخفه من الصدارة", systemImage: "eye.slash")
                                }
                                if !isMe {
                                    Button {
                                        Task { await act("darbak_admin_rename", ["p_member": u.id, "p_name": "مستخدم"], done: "تغير اسمه") }
                                    } label: {
                                        Label("سمّه «مستخدم»", systemImage: "textformat")
                                    }
                                }
                            }
                            if let m = more {
                                Button {
                                    pioneerInput = m.pioneerOf[u.id].map(String.init) ?? ""
                                    pioneerTarget = u
                                } label: {
                                    Label(m.pioneerOf[u.id].map { "رقم الرواد: #\($0)" } ?? "أعطه رقم الرواد", systemImage: "rosette")
                                }
                                let banned = m.banned.contains(u.id)
                                if !isMe {
                                Button(role: banned ? nil : .destructive) {
                                    Task { await act("darbak_admin_set_member", ["p_member": u.id, "p_field": "banned", "p_value": !banned],
                                                     done: banned ? "انفك الحظر عن \(u.name)" : "انحظر \(u.name) من التطبيق") }
                                } label: {
                                    Label(banned ? "فك الحظر" : "احظره من التطبيق", systemImage: "hand.raised.fill")
                                }
                                }
                            }
                            if !isMe {
                                Button(role: .destructive) {
                                    deleteUser = u
                                } label: {
                                    Label("احذف الحساب", systemImage: "trash")
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Palette.text2)
                                .frame(width: 26, height: 30)
                        }
                }
                .padding(12)
                .glassCard(radius: 16)
            }
        }
    }

    // MARK: - المجموعات

    private func groupsList(_ s: AdminStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(Fmt.num(s.groups_list.count)) مجموعة · الأحدث فوق")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            ForEach(s.groups_list) { g in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(g.name)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(g.code)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Palette.cyan)
                            .environment(\.layoutDirection, .leftToRight)
                        Text("المسؤول: \(g.owner) · \(Fmt.num(g.members)) أعضاء")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text2)
                        Text("انشأت \(Self.relative.localizedString(for: Date(timeIntervalSince1970: g.created), relativeTo: Date()))")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                    Spacer()
                    Button {
                        deleteGroup = g
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Palette.pink)
                            .frame(width: 36, height: 36)
                            .background(Palette.pink.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .glassCard(radius: 16)
            }
            if s.groups_list.isEmpty {
                notice("ما فيه مجموعات للحين.")
            }
        }
    }

    // MARK: - أشياء صغيرة

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.8))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 18, tint: Palette.orange)
    }

    @ViewBuilder
    private var toastView: some View {
        if let t = toast {
            Text(t)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Palette.card.opacity(0.95), in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.gold.opacity(0.5), lineWidth: 1))
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: t) {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    if toast == t { toast = nil }
                }
        }
    }
}
