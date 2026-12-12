// خطوتك — © 0xF8D
//
// «خطوتك بلس»: ينشئ لين ٣ قروبات (كل قروب لين ٥٠ شخص)، ويسوي تحديات، ويطلع حوله إطار ذهبي.
// شراء مرة وحدة من الآب ستور (StoreKit). فيه منتجين: السعر العادي، وسعر العرض اللي يشغله الأدمن.
// والأدمن يقدر يعطي بلس مجاني لأي أحد (للتجربة) من لوحة الأدمن.

import SwiftUI
import StoreKit

final class PlusStore: ObservableObject {
    static let shared = PlusStore()

    static let regularID = "com.f8d.steps.plus"
    static let offerID = "com.f8d.steps.plus.offer"
    static let ids: Set<String> = [regularID, offerID]
    static let fallbackPrice = L("٢٩٫٩٩ ر.س")
    static let maxGroups = 3
    static let maxMembers = 50

    /// اشتراه من الآب ستور
    @Published private(set) var purchased: Bool
    /// الأدمن عطاه بلس
    @Published private(set) var granted: Bool
    /// تاريخ انتهاء التجربة المجانية (٣ أيام) — nil يعني ما جرّب
    @Published private(set) var trialUntil: Date?
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var busy = false
    @Published var message: String?

    /// التجربة المجانية شغّالة الحين؟
    var trialActive: Bool {
        guard let trialUntil else { return false }
        return trialUntil > Date()
    }
    /// كم يوم باقي في التجربة (١ لين ٣)
    var trialDaysLeft: Int {
        guard let trialUntil, trialActive else { return 0 }
        let secs = trialUntil.timeIntervalSinceNow
        return max(1, Int((secs / 86400).rounded(.up)))
    }
    /// يقدر يبدأ تجربة؟ (ما اشترى، ما عطوه، وما جرّب من قبل)
    var canStartTrial: Bool { !purchased && !granted && trialUntil == nil }

    var active: Bool { (purchased || granted || trialActive) && !previewFree }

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
        purchased = d.bool(forKey: "plusPurchased")
        granted = d.bool(forKey: "plusGranted")
        let t = d.double(forKey: "plusTrialUntil")
        trialUntil = t > 0 ? Date(timeIntervalSince1970: t) : nil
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

    /// المنتج اللي يطلع للناس الحين (العرض لو الأدمن مشغله)
    var product: Product? {
        if RemoteConfig.shared.plusOffer, let p = products[Self.offerID] { return p }
        return products[Self.regularID] ?? products[Self.offerID]
    }

    var priceText: String { product?.displayPrice ?? Self.fallbackPrice }

    /// السعر العادي (يطلع مشطوب وقت العرض)
    var regularPriceText: String? {
        guard RemoteConfig.shared.plusOffer, products[Self.offerID] != nil else { return nil }
        return products[Self.regularID]?.displayPrice
    }

    func loadProducts() async {
        guard let list = try? await Product.products(for: Array(Self.ids)) else { return }
        let map = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        await MainActor.run { self.products = map }
    }

    func refreshEntitlements() async {
        var has = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Self.ids.contains(t.productID), t.revocationDate == nil {
                has = true
                Self.log(t)
                PlusVerifier.send(jws: result.jwsRepresentation, tx: String(t.originalID))
            }
        }
        await MainActor.run { self.setPurchased(has) }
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

    func buy() async {
        await MainActor.run { self.busy = true; self.message = nil }
        if products.isEmpty { await loadProducts() }
        guard let p = product else {
            await MainActor.run {
                self.busy = false
                self.message = Distribution.isAppStore ? L("الشراء مو متاح الحين، جرب بعد شوي") : L("الشراء متاح في نسخة الآب ستور")
            }
            return
        }
        do {
            let result = try await p.purchase()
            switch result {
            case .success(let v):
                if case .verified(let t) = v {
                    await t.finish()
                    Self.log(t)
                    PlusVerifier.send(jws: v.jwsRepresentation, tx: String(t.originalID))
                    await MainActor.run {
                        self.setPurchased(true)
                        Haptics.success()
                    }
                } else {
                    await MainActor.run { self.message = L("ما قدرنا نتأكد من الشراء") }
                }
            case .pending:
                await MainActor.run { self.message = L("الشراء ينتظر موافقة") }
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            await MainActor.run { self.message = L("ما تم الشراء، جرب مرة ثانية") }
        }
        await MainActor.run { self.busy = false }
    }

    func restore() async {
        await MainActor.run { self.busy = true; self.message = nil }
        try? await AppStore.sync()
        await refreshEntitlements()
        await MainActor.run {
            self.busy = false
            self.message = self.purchased ? L("رجع لك بلس ✓") : L("ما لقينا شراء سابق على حسابك")
        }
    }

    /// يبدأ التجربة المجانية ٣ أيام (مرة وحدة بس، السيرفر يتذكر)
    func startTrial() async {
        await MainActor.run { self.busy = true; self.message = nil }
        guard Cloud.isConfigured else {
            await MainActor.run { self.busy = false; self.message = L("جرّب بعد شوي") }
            return
        }
        let f = FriendStore.shared
        do {
            let data = try await Cloud.call("darbak_start_trial", f.auth())
            // الدالة ترجّع epoch وقت البداية (رقم مفرد)
            let start = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Double
            let startDate = (start ?? 0) > 0 ? Date(timeIntervalSince1970: start!) : Date()
            await MainActor.run {
                self.setTrial(start: startDate)
                self.busy = false
                if self.trialActive { Haptics.success() }
            }
        } catch {
            await MainActor.run { self.busy = false; self.message = L("ما قدرنا نبدأ التجربة، جرّب مرة ثانية") }
        }
    }

    /// وقت بداية التجربة من السيرفر → ننهيها بعد ٣ أيام
    func setTrial(start: Date) {
        let until = start.addingTimeInterval(3 * 86400)
        guard trialUntil != until else { return }
        let was = active
        trialUntil = until
        d.set(until.timeIntervalSince1970, forKey: "plusTrialUntil")
        if was != active { changed() }
    }

    /// من السيرفر (الأدمن عطاك بلس)
    func setGranted(_ v: Bool) {
        guard v != granted else { return }
        let was = active
        granted = v
        d.set(v, forKey: "plusGranted")
        if was != active { changed() }
    }

    private func setPurchased(_ v: Bool) {
        guard v != purchased else { return }
        let was = active
        purchased = v
        d.set(v, forKey: "plusPurchased")
        if was != active { changed() }
    }

    private func changed() {
        FriendStore.shared.plusChanged()
        ThemeStore.shared.plusChanged()
    }
}

// MARK: - صفحة الاشتراك

struct PlusView: View {
    @ObservedObject private var plus = PlusStore.shared
    @ObservedObject private var config = RemoteConfig.shared
    @Environment(\.dismiss) private var dismiss
    @State private var glow = false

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
                            feature("figure.walk.motion", L("خله يمشي 👊"), L("ترسل لأحد في القروب «قم امشِ» ويوصله تنبيه، مرة كل ٦ ساعات"))
                            feature("rectangle.on.rectangle", L("ويدجت القروب"), L("على شاشة القفل: مركزك وكم باقي لك على اللي قدامك"))
                            feature("paintpalette.fill", L("ثيمات"), L("ليلي، ذهبي، ياقوتي، وزمردي"))
                            feature("trophy.fill", L("لوحة الصدارة بإطار ذهبي"), L("اسمك يطلع مميز بين كل الناس"))
                            feature("sparkles", L("هالة ذهبية"), L("حول صورتك في كل القروبات، والكل يعرف إنك داعم"), last: true)
                        }
                    }
                    .padding(.horizontal, 16)
                    .glassCard(tint: Palette.gold)
                    .padding(.top, 22)

                    if plus.active {
                        if plus.trialActive && !plus.purchased && !plus.granted {
                            VStack(spacing: 10) {
                                Text(L("تجربتك المجانية شغّالة — باقي %1$@ يوم", "\(plus.trialDaysLeft)"))
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Palette.gold)
                                Text(L("ابقَ مع بلس للأبد — اشترك مرة وحدة"))
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Palette.text2)
                                Button {
                                    Task { await plus.buy() }
                                } label: {
                                    if plus.busy {
                                        ProgressView().tint(Color(hex: 0x3A2600))
                                    } else {
                                        Label(L("اشترك في بلس · %1$@", plus.priceText), systemImage: "crown.fill")
                                    }
                                }
                                .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
                                .disabled(plus.busy)
                            }
                            .padding(.top, 22)
                        } else {
                            Text(plus.purchased ? L("شكراً لدعمك 💛 بلس لك مدى الحياة") : L("بلس مفعّل لك من الإدارة"))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.text2)
                                .padding(.top, 22)
                        }
                    } else {
                        if let offer = config.plusOfferText, config.plusOffer {
                            Text(offer)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: 0x3A2600))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Palette.gold, in: Capsule())
                                .padding(.top, 20)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(plus.priceText)
                                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Palette.gold)
                                    if let old = plus.regularPriceText {
                                        Text(old)
                                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                                            .foregroundStyle(Palette.text3)
                                            .strikethrough()
                                    }
                                }
                                Text(L("ادفع مرة وحدة، وتبقى لك للأبد"))
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Palette.text2)
                            }
                            Spacer()
                            Text(L("بدون اشتراك شهري"))
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: 0x3A2600))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Palette.gold, in: Capsule())
                        }
                        .padding(16)
                        .background(Palette.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.gold, lineWidth: 1.5))
                        .padding(.top, 14)

                        Button {
                            Task { await plus.buy() }
                        } label: {
                            if plus.busy {
                                ProgressView().tint(Color(hex: 0x3A2600))
                            } else {
                                Label(L("اشترك في بلس"), systemImage: "crown.fill")
                            }
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
                        .disabled(plus.busy)
                        .padding(.top, 14)

                        if plus.canStartTrial {
                            Button {
                                Task { await plus.startTrial() }
                            } label: {
                                Label(L("جرّب ٣ أيام مجانًا"), systemImage: "gift.fill")
                            }
                            .buttonStyle(NeonButtonStyle(colors: [Palette.green, Palette.cyan]))
                            .disabled(plus.busy)
                            .padding(.top, 12)

                            Text(L("بدون أي دفع — تنفتح لك كل مميزات بلس ٣ أيام"))
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Palette.text3)
                                .padding(.top, 6)
                        }

                        Button(L("استعادة المشتريات")) {
                            Task { await plus.restore() }
                        }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .disabled(plus.busy)
                        .padding(.top, 12)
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
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
        }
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
