// خطوتك — © 0xF8D
//
// «خطوتك بلس»: اشتراك من الآب ستور (StoreKit) بخطتين — ٦ أشهر، وسنة (الأوفر) — مع ٧ أيام تجربة مجانية.
// التجربة تفتح الثيمات والسعرات والأرقام بس. القروبات والهالة والتنبيهات تحتاج دفع فعلي.
// اللي اشتروا «لمرة وحدة» قبل (لايف تايم) يبقون بلس للأبد. والأدمن يقدر يعطي بلس لأي أحد.

import SwiftUI
import StoreKit

final class PlusStore: ObservableObject {
    static let shared = PlusStore()

    /// الاشتراكات: ٦ أشهر، وسنة (الأوفر). كلها مع ٧ أيام تجربة مجانية.
    static let subID = "com.f8d.steps.plus.6m"
    static let yearID = "com.f8d.steps.plus.1y"
    static let subIDs: Set<String> = [subID, yearID]
    /// منتجات اللايف تايم القديمة — ما تنباع بعد، بس نعترف فيها عشان اللي اشترى قبل يبقى بلس للأبد
    static let regularID = "com.f8d.steps.plus"
    static let offerID = "com.f8d.steps.plus.offer"
    static let legacyIDs: Set<String> = [regularID, offerID]
    static let ids: Set<String> = [subID, yearID, regularID, offerID]
    static let fallbackPrice6m = L("١٩٫٩٩ ر.س")
    static let fallbackPriceYear = L("٢٩٫٩٩ ر.س")
    static let maxGroups = 3
    static let maxMembers = 50

    /// عنده اشتراك/شراء شغّال (يشمل أيام التجربة المجانية)
    @Published private(set) var entitled: Bool
    /// دفع فعلي (لايف تايم، أو اشتراك عدّى التجربة) — هذا اللي يفتح القروبات
    @Published private(set) var paid: Bool
    /// شراء لمرة وحدة قديم (لايف تايم)
    @Published private(set) var lifetime: Bool
    /// الأدمن عطاه بلس
    @Published private(set) var granted: Bool
    /// يستاهل عرض التجربة المجانية (ما استخدمها قبل)
    @Published private(set) var trialEligible = true
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var busy = false
    @Published var message: String?

    /// الثيمات والسعرات والأرقام: تنفتح بالتجربة أو بالدفع أو من الأدمن
    var active: Bool { (entitled || granted) && !previewFree }
    /// القروبات والهالة والتنبيهات: تحتاج دفع فعلي (مو تجربة)
    var paidActive: Bool { (paid || granted) && !previewFree }
    /// حالياً في التجربة المجانية (مفتوح بس ما دفع)
    var inTrial: Bool { entitled && !paid && !granted && !previewFree }

    /// للأدمن: يشوف التطبيق كأنه غير مشترك (للتجربة)
    @Published var previewFree: Bool = UserDefaults.standard.bool(forKey: "plusPreviewFree") {
        didSet {
            UserDefaults.standard.set(previewFree, forKey: "plusPreviewFree")
            changed()
        }
    }

    private let d = UserDefaults.standard
    private var updates: Task<Void, Never>?

    init() {
        entitled = d.bool(forKey: "plusEntitled")
        paid = d.bool(forKey: "plusPaid")
        lifetime = d.bool(forKey: "plusLifetime")
        granted = d.bool(forKey: "plusGranted")
        updates = Task.detached { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result {
                    await t.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
        Task {
            await refreshEntitlements()
            await loadProducts()
        }
    }

    var yearly: Product? { products[Self.yearID] }
    var sixMonth: Product? { products[Self.subID] }

    /// سعر خطة معيّنة
    func priceText(_ id: String) -> String {
        if let p = products[id] { return p.displayPrice }
        return id == Self.yearID ? Self.fallbackPriceYear : Self.fallbackPrice6m
    }
    /// السعر الرئيسي (السنوي) — للواجهات العامة والـonboarding
    var priceText: String { priceText(Self.yearID) }

    func loadProducts() async {
        guard let list = try? await Product.products(for: Array(Self.ids)) else { return }
        let map = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        var elig = true
        // الأهلية للتجربة على مستوى المجموعة كلها — نكتفي بفحص خطة وحدة
        if let sub = (map[Self.yearID] ?? map[Self.subID])?.subscription {
            elig = await sub.isEligibleForIntroOffer
        }
        await MainActor.run {
            self.products = map
            self.trialEligible = elig
        }
    }

    func refreshEntitlements() async {
        var ent = false
        var pd = false
        var life = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, Self.ids.contains(t.productID), t.revocationDate == nil else { continue }
            ent = true
            let isLegacy = Self.legacyIDs.contains(t.productID)
            if isLegacy { life = true }
            // اللايف تايم دائماً مدفوع. الاشتراك مدفوع إلا إذا كان الحين في فترة التجربة المجانية.
            let isPaid = isLegacy || !Self.isIntroTrial(t)
            if isPaid {
                pd = true
                Self.log(t)
                PlusVerifier.send(jws: result.jwsRepresentation, tx: String(t.originalID))
            }
        }
        let (e, p, l) = (ent, pd, life)
        await MainActor.run { self.setState(entitled: e, paid: p, lifetime: l) }
    }

    /// المعاملة الحين في فترة التجربة المجانية (عرض تعريفي)؟
    static func isIntroTrial(_ t: StoreKit.Transaction) -> Bool {
        if #available(iOS 17.2, *) {
            return t.offer?.type == .introductory
        } else {
            return t.offerType == .introductory
        }
    }

    /// نسجل الشراء في السيرفر مرة وحدة (عشان «أرباحي» في لوحة الأدمن)
    static func log(_ t: StoreKit.Transaction) {
        let tx = String(t.originalID)
        let d = UserDefaults.standard
        var done = Set(d.stringArray(forKey: "loggedPurchases") ?? [])
        guard !done.contains(tx), Cloud.isConfigured else { return }
        let f = FriendStore.shared
        var env = "production"
        if #available(iOS 16.0, *) { env = t.environment.rawValue }
        let params: [String: Any] = ["p_tx": tx, "p_product": t.productID,
                                     "p_date": t.originalPurchaseDate.timeIntervalSince1970, "p_env": env]
        Task {
            do {
                _ = try await Cloud.call("darbak_log_purchase", f.auth().merging(params) { _, n in n })
                done.insert(tx)
                d.set(Array(done), forKey: "loggedPurchases")
            } catch {}
        }
    }

    /// يشتري خطة معيّنة
    func buy(_ id: String) async {
        await MainActor.run { self.busy = true; self.message = nil }
        if products.isEmpty { await loadProducts() }
        guard let p = products[id] ?? yearly ?? sixMonth else {
            await MainActor.run {
                self.busy = false
                self.message = Distribution.isAppStore ? L("الاشتراك مو متاح الحين، جرب بعد شوي") : L("الاشتراك متاح في نسخة الآب ستور")
            }
            return
        }
        do {
            let result = try await p.purchase()
            switch result {
            case .success(let v):
                if case .verified(let t) = v {
                    await t.finish()
                    await refreshEntitlements()
                    await MainActor.run { Haptics.success() }
                } else {
                    await MainActor.run { self.message = L("ما قدرنا نتأكد من الاشتراك") }
                }
            case .pending:
                await MainActor.run { self.message = L("الاشتراك ينتظر موافقة") }
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            await MainActor.run { self.message = L("ما تم الاشتراك، جرب مرة ثانية") }
        }
        await MainActor.run { self.busy = false }
    }

    func restore() async {
        await MainActor.run { self.busy = true; self.message = nil }
        try? await AppStore.sync()
        await refreshEntitlements()
        await MainActor.run {
            self.busy = false
            self.message = self.entitled ? L("رجع لك بلس ✓") : L("ما لقينا اشتراك أو شراء سابق على حسابك")
        }
    }

    /// من السيرفر (الأدمن عطاك بلس)
    func setGranted(_ v: Bool) {
        guard v != granted else { return }
        let wasActive = active
        let wasPaid = paidActive
        granted = v
        d.set(v, forKey: "plusGranted")
        if wasActive != active || wasPaid != paidActive { changed() }
    }

    private func setState(entitled e: Bool, paid p: Bool, lifetime l: Bool) {
        guard e != entitled || p != paid || l != lifetime else { return }
        let wasActive = active
        let wasPaid = paidActive
        entitled = e
        paid = p
        lifetime = l
        d.set(e, forKey: "plusEntitled")
        d.set(p, forKey: "plusPaid")
        d.set(l, forKey: "plusLifetime")
        if wasActive != active || wasPaid != paidActive { changed() }
    }

    private func changed() {
        FriendStore.shared.plusChanged()
        ThemeStore.shared.plusChanged()
    }
}

// MARK: - صفحة الاشتراك

struct PlusView: View {
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var glow = false
    @State private var showManage = false
    @State private var plan = PlusStore.yearID

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Palette.text2)
                                .frame(width: 34, height: 34)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                    }
                    .padding(.top, 14)

                    ZStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(LinearGradient(colors: [Palette.goldLight, Palette.gold, Palette.goldDeep],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 96, height: 96)
                            .shadow(color: Palette.gold.opacity(glow ? 0.8 : 0.4), radius: glow ? 34 : 18)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(Color(hex: 0x3A2600))
                    }
                    .padding(.top, 4)

                    HStack(spacing: 8) {
                        Text(L("خطوتك"))
                            .foregroundStyle(.white)
                        Text(L("بلس"))
                            .foregroundStyle(LinearGradient(colors: [Palette.goldLight, Palette.gold],
                                                            startPoint: .top, endPoint: .bottom))
                    }
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .padding(.top, 16)

                    Text(plus.active ? L("مفعّل عندك ✓") : L("سوّ قروبك وتحدى أخوياك"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(plus.active ? Palette.green : Palette.text2)
                        .padding(.top, 4)

                    VStack(spacing: 0) {
                        Group {
                            feature("person.3.fill", L("أنشئ لين ٣ قروبات"), L("كل قروب لين ٥٠ شخص، ودخولهم مجاني"))
                            feature("flag.checkered", L("تحديات على كيفك"), L("خطوات، طوابق، مسافة، أو أيام الهدف، وبالمدة اللي تبيها"))
                            feature("lock.shield.fill", L("قروب خاص"), L("محد يدخل إلا لما توافق عليه"))
                            feature("person.badge.key.fill", L("مشرفين"), L("تعطي أحد إشراف يقبل الطلبات معك"))
                            feature("calendar", L("كل أرقامك القديمة"), L("تقويم تختار منه أي يوم، أو أسبوع، أو شهر، أو سنة"))
                            feature("fork.knife", L("حاسبة السعرات"), L("سجل أكلك وطبخاتك، واحسب احتياجك اليومي"))
                            feature("snowflake", L("تجميد أكثر ❄️"), L("تجميدين كل جمعة، ولين ٨ تجميدات تحمي سلسلتك"))
                        }
                        Group {
                            feature("bell.badge.fill", L("«تعداك فلان»"), L("يوصلك تنبيه لو أحد سبقك اليوم أو في التحدي"))
                            feature("rectangle.on.rectangle", L("ويدجت القروب"), L("على شاشة القفل: مركزك وكم باقي لك على اللي قدامك"))
                            feature("paintpalette.fill", L("ثيمات"), L("ليلي، ذهبي، ياقوتي، وزمردي"))
                            feature("trophy.fill", L("لوحة الصدارة بإطار ذهبي"), L("اسمك يطلع مميز بين كل الناس"))
                            feature("sparkles", L("هالة ذهبية"), L("حول صورتك في كل القروبات، والكل يعرف إنك داعم"), last: true)
                        }
                    }
                    .padding(.horizontal, 16)
                    .glassCard(tint: Palette.gold)
                    .padding(.top, 22)

                    if plus.paidActive {
                        subscriberNote
                    } else if plus.inTrial {
                        trialNote
                    } else {
                        offerBlock
                    }

                    if let m = plus.message {
                        Text(m)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.orange)
                            .multilineTextAlignment(.center)
                            .padding(.top, 10)
                    }

                    HStack(spacing: 16) {
                        Link(L("شروط الاستخدام"), destination: AppLinks.terms)
                        Link(L("سياسة الخصوصية"), destination: AppLinks.privacy)
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .screenWidth()
            }
        }
        .manageSubscriptionsSheet(isPresented: $showManage)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    // المشترك الحالي (دافع، أو لايف تايم، أو من الإدارة)
    private var subscriberNote: some View {
        VStack(spacing: 12) {
            Text(statusText)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
                .multilineTextAlignment(.center)
            if plus.paid && !plus.lifetime {
                Button(L("إدارة الاشتراك أو إلغاؤه")) { showManage = true }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
        }
        .padding(.top, 22)
    }

    private var statusText: String {
        if plus.lifetime { return L("شكراً لدعمك 💛 بلس لك مدى الحياة") }
        if plus.paid { return L("اشتراكك شغّال ✓ شكراً لدعمك 💛") }
        return L("بلس مفعّل لك من الإدارة")
    }

    // في التجربة المجانية
    private var trialNote: some View {
        VStack(spacing: 10) {
            Label(L("تجربتك المجانية شغّالة ✓"), systemImage: "gift.fill")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.gold)
            Text(L("يبدأ الاشتراك تلقائياً بعد التجربة حسب خطتك. تقدر تلغي أي وقت من الإعدادات."))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
            Button(L("إدارة الاشتراك أو إلغاؤه")) { showManage = true }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
        }
        .padding(.top, 22)
    }

    // غير مشترك — خطتين
    private var offerBlock: some View {
        VStack(spacing: 10) {
            planCard(id: PlusStore.yearID, title: L("سنة كاملة"), per: L("كل سنة"), best: true)
            planCard(id: PlusStore.subID, title: L("٦ أشهر"), per: L("كل ٦ أشهر"), best: false)

            Button {
                Task { await plus.buy(plan) }
            } label: {
                if plus.busy {
                    ProgressView().tint(Color(hex: 0x3A2600))
                } else {
                    Label(L("اشترك · %1$@", plus.priceText(plan)), systemImage: "crown.fill")
                }
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
            .disabled(plus.busy)
            .padding(.top, 4)

            if plus.trialEligible {
                Text(L("يشمل ٧ أيام تجربة مجانية — تقدر تلغي قبل التجديد"))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .multilineTextAlignment(.center)
            }

            Text(L("الاشتراك يتجدد تلقائياً (%1$@) ما لم تلغِه قبل ٢٤ ساعة من نهاية الفترة. الدفع يُخصم من حساب آبل، وتقدر تدير الاشتراك أو تلغيه من إعدادات آبل.",
                   "\(plus.priceText(plan)) \(plan == PlusStore.yearID ? L("كل سنة") : L("كل ٦ أشهر"))"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
                .padding(.top, 6)

            Button(L("استعادة المشتريات")) {
                Task { await plus.restore() }
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.text2)
            .disabled(plus.busy)
            .padding(.top, 6)
        }
        .padding(.top, 16)
    }

    private func planCard(id: String, title: String, per: String, best: Bool) -> some View {
        let selected = plan == id
        return Button {
            Haptics.tap()
            plan = id
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(selected ? Palette.gold : Palette.text3)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        if best {
                            Text(L("الأوفر"))
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: 0x3A2600))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Palette.gold, in: Capsule())
                        }
                    }
                    Text(plus.trialEligible ? L("%1$@ · مع ٧ أيام مجانية", per) : per)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                Spacer()
                Text(plus.priceText(id))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.gold)
            }
            .padding(16)
            .background((selected ? Palette.gold.opacity(0.10) : Color.white.opacity(0.04)),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(selected ? Palette.gold : Color.white.opacity(0.10), lineWidth: selected ? 1.8 : 1))
        }
        .buttonStyle(.plain)
    }

    private func feature(_ icon: String, _ title: String, _ sub: String, last: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.gold)
                .frame(width: 38, height: 38)
                .background(Palette.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(sub)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
        }
    }
}
