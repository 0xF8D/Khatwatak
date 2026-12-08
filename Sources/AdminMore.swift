// خطوتك — © 0xF8D
//
// لوحة الأدمن 6.0: أرباحي، سجل التغييرات، وضع الصيانة، التحدي الخاص، أكثر القروبات نشاطاً.
// كل البيانات من darbak_admin_more (supabase/v9.sql).

import SwiftUI

struct AdminMore: Decodable {
    struct Purchase: Decodable {
        let day: String
        let product: String
        let sandbox: Bool?
    }

    struct Money: Decodable {
        let regular: Double
        let offer: Double
        let vat: Double
        let fee: Double
        let maintenance: Bool
        let maintenanceText: String?
        let plusStrict: Bool?
    }

    struct Special: Decodable {
        let active: Bool
        let title: String?
        let target: Int
        let start: String?
        let end: String?
    }

    struct TopGroup: Decodable, Identifiable {
        let code: String
        let name: String
        let members: Int
        let steps: Int
        var id: String { code }
    }

    struct Log: Decodable, Identifiable {
        let action: String
        let at: Double
        let who: String
        var id: String { "\(at)-\(action)" }
    }

    let plus: Int
    let plusGranted: Int
    let newToday: Int
    let pioneers: Int
    let banned: [String]
    let pioneerOf: [String: Int]
    let purchases: [Purchase]
    let money: Money
    let special: Special
    let topGroups: [TopGroup]
    let log: [Log]
}

enum AdminDate {
    static let day: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Riyadh")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static var riyadh: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
        c.firstWeekday = 1
        return c
    }
}

private func sar(_ x: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "ar_SA")
    f.minimumFractionDigits = 2
    f.maximumFractionDigits = 2
    return (f.string(from: NSNumber(value: x)) ?? String(format: "%.2f", x)) + " ر.س"
}

// MARK: - أرباحي

struct EarningsAdminView: View {
    let more: AdminMore
    let act: AdminAction

    enum Period: Int, CaseIterable { case today, week, month, all }
    @State private var period: Period = .month
    @State private var showSandbox = false

    @State private var regular = ""
    @State private var offer = ""
    @State private var vat = ""
    @State private var fee = ""
    @State private var filled = false

    private var m: AdminMore.Money { more.money }

    /// الصافي من عملية وحدة: نشيل الضريبة من السعر، وبعدها عمولة أبل
    private func net(_ price: Double) -> Double {
        let noVat = price / (1 + m.vat / 100)
        return noVat * (1 - m.fee / 100)
    }

    private func inPeriod(_ day: String) -> Bool {
        guard let d = AdminDate.day.date(from: day) else { return false }
        let cal = AdminDate.riyadh
        let now = Date()
        switch period {
        case .today: return cal.isDate(d, inSameDayAs: now)
        case .week: return cal.isDate(d, equalTo: now, toGranularity: .weekOfYear)
        case .month: return cal.isDate(d, equalTo: now, toGranularity: .month)
        case .all: return true
        }
    }

    var body: some View {
        let list = more.purchases.filter { (showSandbox || !($0.sandbox ?? false)) && inPeriod($0.day) }
        let reg = list.filter { $0.product == "com.f8d.steps.plus" }.count
        let off = list.filter { $0.product == "com.f8d.steps.plus.offer" }.count
        let gross = Double(reg) * m.regular + Double(off) * m.offer
        let netTotal = Double(reg) * net(m.regular) + Double(off) * net(m.offer)
        let byDay = Dictionary(grouping: more.purchases.filter { showSandbox || !($0.sandbox ?? false) }, by: \.day)
            .mapValues { ps in ps.reduce(0.0) { $0 + net($1.product == "com.f8d.steps.plus" ? m.regular : m.offer) } }
        let best = byDay.max { $0.value < $1.value }

        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $period) {
                Text("اليوم").tag(Period.today)
                Text("الأسبوع").tag(Period.week)
                Text("الشهر").tag(Period.month)
                Text("الكل").tag(Period.all)
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 6) {
                Text("يوصلك تقريباً 💰")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
                Text(sar(netTotal))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.green)
                    .shadow(color: Palette.green.opacity(0.5), radius: 8)
                Text("الإجمالي قبل الخصم: \(sar(gross))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(tint: Palette.green)

            HStack(spacing: 12) {
                countTile("العادي", reg, sar(m.regular), Palette.gold)
                countTile("العرض", off, sar(m.offer), Palette.pink)
            }

            if let best {
                HStack {
                    Label("أفضل يوم", systemImage: "star.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.gold)
                    Spacer()
                    Text("\(best.key) · \(sar(best.value))")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(14)
                .glassCard(radius: 16)
            }

            Toggle(isOn: $showSandbox) {
                Text("احسب مشتريات التجربة (TestFlight)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .tint(Palette.cyan)

            VStack(alignment: .leading, spacing: 10) {
                Label("الأسعار والخصومات", systemImage: "percent")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                HStack(spacing: 10) {
                    InputField(title: "السعر العادي", text: $regular, placeholder: "29.99")
                    InputField(title: "سعر العرض", text: $offer, placeholder: "19.99")
                }
                HStack(spacing: 10) {
                    InputField(title: "الضريبة ٪", text: $vat, placeholder: "15")
                    InputField(title: "عمولة أبل ٪", text: $fee, placeholder: "15")
                }
                Text("الصافي = السعر ÷ (١ + الضريبة) × (١ − العمولة). العادي يوصلك \(sar(net(m.regular))) والعرض \(sar(net(m.offer))). الأسعار هنا للحساب بس، السعر الحقيقي يتغير من App Store Connect.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    hideKeyboard()
                    Task {
                        await act("darbak_admin_set_money", [
                            "p_regular": Double(regular) ?? m.regular, "p_offer": Double(offer) ?? m.offer,
                            "p_vat": Double(vat) ?? m.vat, "p_fee": Double(fee) ?? m.fee
                        ], "انحفظت الأسعار")
                    }
                } label: {
                    Label("حفظ", systemImage: "checkmark")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.green))
            }
            .padding(16)
            .glassCard()

            Text("الأرقام تقديرية من سجل التطبيق. الرسمي في App Store Connect ← Payments and Financial Reports.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
        .onAppear {
            guard !filled else { return }
            filled = true
            regular = String(m.regular)
            offer = String(m.offer)
            vat = String(Int(m.vat))
            fee = String(Int(m.fee))
        }
    }

    private func countTile(_ title: String, _ n: Int, _ price: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
            Text(Fmt.num(n))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(c)
            Text(price)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 16, tint: c)
    }
}

// MARK: - وضع الصيانة

struct MaintenanceAdminCard: View {
    let more: AdminMore
    let act: AdminAction
    @State private var on = false
    @State private var text = ""
    @State private var filled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("وضع الصيانة 🛠️", systemImage: "wrench.and.screwdriver.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("لو شغّلته، التطبيق يتقفل عند الكل (إلا الأدمن) وتطلع لهم رسالتك.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
            Toggle(isOn: $on) {
                Text("شغّل الصيانة")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .tint(Palette.orange)
            InputField(title: "الرسالة", text: $text, placeholder: "نسوي تحديث بسيط، نرجع بعد شوي 🙏")
            Button {
                hideKeyboard()
                Task { await act("darbak_admin_set_maintenance", ["p_on": on, "p_text": text], on ? "تشغّلت الصيانة" : "انطفت الصيانة") }
            } label: {
                Label("حفظ", systemImage: "checkmark")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.orange))
        }
        .padding(16)
        .glassCard(tint: Palette.orange)
        .onAppear {
            guard !filled else { return }
            filled = true
            on = more.money.maintenance
            text = more.money.maintenanceText ?? ""
        }
    }
}

// MARK: - التحدي الخاص

struct SpecialChallengeAdminCard: View {
    let more: AdminMore
    let act: AdminAction
    @State private var active = false
    @State private var title = ""
    @State private var target = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(6 * 86400)
    @State private var filled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("تحدي خاص للكل", systemImage: "flag.2.crossed.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("مثل «تحدي اليوم الوطني 🇸🇦». يطلع للكل في صفحة إنجازاتي، وكل واحد يشوف كم مشى من الهدف.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: $active) {
                Text("شغّل التحدي")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .tint(Palette.green)
            InputField(title: "العنوان", text: $title, placeholder: "تحدي اليوم الوطني 🇸🇦")
            InputField(title: "الهدف (خطوات بالمجموع)", text: $target, placeholder: "100000")
            DatePicker("يبدأ", selection: $start, displayedComponents: .date)
                .foregroundStyle(.white)
            DatePicker("يخلص", selection: $end, in: start..., displayedComponents: .date)
                .foregroundStyle(.white)
            Button {
                hideKeyboard()
                Task {
                    await act("darbak_admin_set_special", [
                        "p_active": active, "p_title": title, "p_target": Int(target) ?? 100_000,
                        "p_start": AdminDate.day.string(from: start), "p_end": AdminDate.day.string(from: end)
                    ], active ? "انحفظ التحدي الخاص" : "انطفى التحدي الخاص")
                }
            } label: {
                Label("حفظ", systemImage: "checkmark")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.green))
        }
        .padding(16)
        .glassCard(tint: Palette.green)
        .onAppear {
            guard !filled else { return }
            filled = true
            let s = more.special
            active = s.active
            title = s.title ?? ""
            target = String(s.target)
            if let d = s.start.flatMap({ AdminDate.day.date(from: $0) }) { start = d }
            if let d = s.end.flatMap({ AdminDate.day.date(from: $0) }) { end = d }
        }
    }
}

// MARK: - أكثر القروبات نشاطاً

struct TopGroupsAdminCard: View {
    let groups: [AdminMore.TopGroup]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("الأكثر نشاطاً هذا الأسبوع", systemImage: "flame.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            ForEach(Array(groups.prefix(5).enumerated()), id: \.element.id) { i, g in
                HStack {
                    Text(Fmt.num(i + 1))
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(i == 0 ? Palette.gold : Palette.text3)
                        .frame(width: 18)
                    Text(g.name)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("· \(Fmt.num(g.members)) عضو")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text3)
                    Spacer()
                    Text(Fmt.num(g.steps))
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                }
            }
            if groups.isEmpty {
                Text("ما فيه قروبات للحين")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
        }
        .padding(16)
        .glassCard()
    }
}

// MARK: - سجل التغييرات

struct AdminLogList: View {
    let log: [AdminMore.Log]

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "ar_SA")
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("آخر ١٠٠ تغيير في اللوحة")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            if log.isEmpty {
                Text("ما فيه تغييرات للحين")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            ForEach(log) { l in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "pencil.circle.fill")
                        .foregroundStyle(Palette.cyan)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.action)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("\(l.who) · \(Self.relative.localizedString(for: Date(timeIntervalSince1970: l.at), relativeTo: Date()))")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .glassCard(radius: 14)
            }
        }
    }
}

// MARK: - شاشة الصيانة (للناس)

struct MaintenanceGate: View {
    @ObservedObject var config = RemoteConfig.shared
    @ObservedObject var friends = FriendStore.shared

    var body: some View {
        if config.maintenance && !config.mustUpdate && !friends.isAdmin {
            ZStack {
                LinearGradient(colors: [Palette.bgTop.opacity(0.55), Color.black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                VStack(spacing: 14) {
                    Text("🛠️").font(.system(size: 64))
                    Text(L("نسوي صيانة"))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(config.maintenanceText.flatMap { $0.isEmpty ? nil : $0 } ?? L("نسوي تحديث بسيط، نرجع بعد شوي 🙏"))
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .multilineTextAlignment(.center)
                    Button(L("جرّب مرة ثانية")) { config.refresh(force: true) }
                        .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                        .padding(.top, 6)
                }
                .padding(28)
                .glassCard()
                .padding(24)
            }
            .transition(.opacity)
        }
    }
}

// MARK: - التحدي الخاص (للناس، في إنجازاتي)

struct SpecialChallengeCard: View {
    @ObservedObject var config = RemoteConfig.shared
    let steps: [Date: Int]

    var body: some View {
        if let s = config.special, let start = AdminDate.day.date(from: s.start), let end = AdminDate.day.date(from: s.end) {
            let cal = AppCalendar.local
            let from = cal.startOfDay(for: start), to = cal.startOfDay(for: end)
            let total = steps.filter { $0.key >= from && $0.key <= to }.values.reduce(0, +)
            let p = min(Double(total) / Double(max(s.target, 1)), 1)
            let started = Date() >= from
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(s.title ?? L("تحدي خاص"))
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    if p >= 1 {
                        Text(L("خلصته ✓"))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(Palette.green)
                    }
                }
                Text(started ? L("امش %1$@ خطوة من %2$@ لين %3$@", "\(Fmt.num(s.target))", "\(Fmt.dayMonth(from))", "\(Fmt.dayMonth(to))")
                             : L("يبدأ %1$@ · الهدف %2$@ خطوة", "\(Fmt.dayMonth(from))", "\(Fmt.num(s.target))"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text2)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [Palette.green, Palette.cyan], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(g.size.width * p, 6))
                    }
                }
                .frame(height: 10)
                Text(L("%1$@ من %2$@", "\(Fmt.num(total))", "\(Fmt.num(s.target))"))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            .padding(16)
            .glassCard(tint: Palette.green)
        }
    }
}

// MARK: - إرسال إشعار للكل

struct BroadcastAdminCard: View {
    let act: AdminAction
    @EnvironmentObject var friends: FriendStore
    @State private var title = ""
    @State private var text = ""
    @State private var audience = "all"
    @State private var stats: [String: Any] = [:]
    @State private var confirm = false

    private func count(_ k: String) -> Int { stats[k] as? Int ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("إرسال إشعار 📣", systemImage: "bell.badge.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            if !(stats["ready"] as? Bool ?? false) && !stats.isEmpty {
                Text("الإشعارات الفورية مو مفعّلة في السيرفر للحين (جدول darbak_push_cfg فاضي).")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
            Text("يوصل للي مفعّلين «أخبار وتحديات». خلّه قليل ومفيد (تحدي جديد، ميزة جديدة)، مو إعلانات.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            Picker("", selection: $audience) {
                Text("الكل \(Fmt.num(count("news")))").tag("all")
                Text("بلس \(Fmt.num(count("plus")))").tag("plus")
                Text("عربي \(Fmt.num(count("ar")))").tag("ar")
                Text("English \(Fmt.num(count("en")))").tag("en")
            }
            .pickerStyle(.segmented)
            InputField(title: "العنوان", text: $title, placeholder: "تحدي اليوم الوطني بدأ 🇸🇦")
            InputField(title: "النص", text: $text, placeholder: "امش ١٠٠ ألف خطوة هالأسبوع وخذ الوسام")
            Button {
                hideKeyboard()
                confirm = true
            } label: {
                Label("أرسل", systemImage: "paperplane.fill")
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            Text("مسجلين للإشعارات: \(Fmt.num(count("tokens"))) · ينتظر الإرسال: \(Fmt.num(count("pending")))")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
        .padding(16)
        .glassCard(tint: Palette.violet)
        .task { await loadStats() }
        .confirmationDialog("ترسل «\(title)»؟", isPresented: $confirm, titleVisibility: .visible) {
            Button("أرسل الحين") {
                Task {
                    await act("darbak_admin_broadcast", ["p_title": title, "p_body": text, "p_audience": audience],
                              "انرسل إشعار: \(title)")
                    title = ""
                    text = ""
                    await loadStats()
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private func loadStats() async {
        guard let data = try? await friends.adminCall("darbak_admin_push_stats"),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        stats = obj
    }
}

// MARK: - حماية بلس

struct PlusStrictAdminCard: View {
    let more: AdminMore
    let act: AdminAction
    @State private var on = false
    @State private var filled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { on }, set: { v in
                on = v
                Task { await act("darbak_admin_set_plus_strict", ["p_on": v], v ? "تشغّلت حماية بلس" : "انطفت حماية بلس") }
            })) {
                Label("حماية بلس من السيرفر 🛡️", systemImage: "checkmark.shield.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .tint(Palette.green)
            Text("لو شغّلتها، بلس ما ينفتح في السيرفر (إنشاء قروب، «خله يمشي») إلا بإيصال من أبل تتأكد منه دالة verify-plus. شغّلها بعد ما تنشر الدالة وتجرب شراء من TestFlight.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .glassCard(tint: Palette.green)
        .onAppear {
            guard !filled else { return }
            filled = true
            on = more.money.plusStrict ?? false
        }
    }
}
