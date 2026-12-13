// خطوتك — © 0xF8D
//
// شاشة الترحيب: أول ما يفتح التطبيق. ٣ صفحات تشرح الفكرة، وآخرها الموافقة على
// سياسة الخصوصية وشروط الاستخدام. تطلع مرة وحدة (ولو تغيرت الشروط نرفع الرقم).

import SwiftUI

enum Onboarding {
    static let version = 1
    static let key = "termsAccepted"

    static var accepted: Bool {
        UserDefaults.standard.integer(forKey: key) >= version
    }

    static func accept() {
        UserDefaults.standard.set(version, forKey: key)
    }
}

struct OnboardingView: View {
    let done: () -> Void
    /// لو الشاشة انبنت من جديد بعد الموافقة (مثلاً رجع ثيمك من النسخة المحفوظة)، نكمل من صفحة أبل بدل ما نبدأ من الأول
    @State private var page = Onboarding.accepted ? 5 : 0
    @State private var agreed = Onboarding.accepted
    @State private var finished = false
    @State private var committed = Onboarding.accepted
    @State private var healthAsked = false
    @State private var healthAsking = false
    /// أبل ما عرضت شاشة السماح (سبق وأجاب) → نوجّهه للإعدادات
    @State private var healthNoSheet = false
    /// بعد ربط صحتي: نعرض شاشة «جارٍ الاستيراد» ونحن نقرأ السجل
    @State private var importing = false
    @ObservedObject private var apple = AppleAccount.shared
    @ObservedObject private var friends = FriendStore.shared
    @ObservedObject private var health = HealthStore.shared
    @ObservedObject private var plus = PlusStore.shared
    @State private var pname = ""

    // ترتيب الصفحات: ٠..٢ تعريف · الموافقة · الصحة · أبل · بلس
    private var consentTag: Int { pages.count }       // ٣
    private var healthTag: Int { pages.count + 1 }    // ٤
    private var appleTag: Int { pages.count + 2 }     // ٥
    private var plusTag: Int { pages.count + 3 }      // ٦

    /// الاسم لازم ٣ حروف أو أكثر عشان يكمل
    private var nameOK: Bool {
        pname.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
    }

    private var healthOK: Bool { health.access == .ok && healthAsked }

    private struct Page {
        let icon: String
        let colors: [Color]
        let title: String
        let body: String
    }

    private var pages: [Page] {
        [
            Page(icon: "figure.walk", colors: [Palette.cyan, Palette.blue],
                 title: L("هلا فيك في خطوتك 👋"),
                 body: L("عداد خطوات يقرأ من «صحتي» (الجوال والساعة)، ويحوّل مشيك لمستويات وتحديات.")),
            Page(icon: "diamond.fill", colors: [Palette.gold, Palette.orange],
                 title: L("مستويات وجواهر 💎"),
                 body: L("كل خطوة تعطيك XP. اطلع من البرونزي لين الماسي، وخلّص تحديات الأسبوع والشهر.")),
            Page(icon: "person.3.fill", colors: [Palette.violet, Palette.pink],
                 title: L("تحدّ أخوياك 🔥"),
                 body: L("ادخل قروب بكود، وشوف ترتيبكم كل يوم، ونافس كل الناس في لوحة الصدارة."))
        ]
    }

    var body: some View {
        ZStack {
            AppBackground()
            content
            // شاشة «جارٍ الاستيراد» فوق الكل — تغطي وقت قراءة السجل بعد ربط صحتي
            if importing {
                importOverlay
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
    }

    private var content: some View {
        ZStack {
            VStack(spacing: 0) {
                // بدون سحب بالإصبع: التنقل بالأزرار فقط، عشان ما يقدر يقدّم ولا يرجّع
                // (ولا يسوي سبام) — من «خصوصيتك تهمنا» وكل الصفحات بعدها.
                currentPageView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(page)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: page)

                pageDots

                if page < pages.count {
                    Button {
                        withAnimation { page += 1 }
                    } label: {
                        Text(L("التالي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                } else if page == consentTag {
                    // الاسم إجباري: الزر مقفل لين يكتب اسمه ويوافق (واللف بالإصبع مقفول فوق)
                    Button {
                        Haptics.tap()
                        commitConsent()
                        withAnimation { page += 1 }
                    } label: {
                        Text(L("التالي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                    .disabled(!(agreed && nameOK))
                    .opacity(agreed && nameOK ? 1 : 0.5)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                } else if page == healthTag {
                    // إجباري: الزر مقفل لين يضغط «اربط صحتي» ويختار من شاشة أبل
                    Button {
                        hideKeyboard()
                        withAnimation { page += 1 }
                    } label: {
                        Text(L("التالي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: healthAsked ? [Palette.cyan, Palette.blue] : [Palette.text3, Palette.text3]))
                    .disabled(!healthAsked)
                    .opacity(healthAsked ? 1 : 0.5)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                } else if page == appleTag {
                    // تسجيل أبل اختياري: الزر دايم شغّال، يودّيك لصفحة بلس
                    Button {
                        Haptics.tap()
                        withAnimation { page += 1 }
                    } label: {
                        Text(apple.linked ? L("التالي") : L("تخطي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: apple.linked ? [Palette.cyan, Palette.blue] : [Palette.text3, Palette.text3]))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
                // صفحة بلس (الأخيرة): أزرارها جوّا الصفحة نفسها
            }
            .screenWidth()
            .onChange(of: page) { _ in hideKeyboard() }   // ينتقل لصفحة ثانية: نقفل الكيبورد
            .onChange(of: apple.linked) { linked in
                // سجل دخول بأبل في صفحة أبل: نقدّمه لصفحة بلس (مب نكمّل على طول)
                guard linked, page == appleTag else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if page == appleTag { withAnimation { page += 1 } }
                }
            }
            .onAppear {
                // لو عنده اسم حقيقي من قبل (مو Walker التلقائي) نعبّيه له
                if pname.isEmpty {
                    let cur = friends.trimmedName
                    if !cur.isEmpty && !cur.hasPrefix("Walker") { pname = cur }
                }
                // انبنت من جديد وأنت مسجل بأبل: لا تعيد الترحيب
                if Onboarding.accepted && apple.linked {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { finish() }
                }
            }
        }
    }

    /// الصفحة الحالية (بدون TabView — عشان ما فيه سحب)
    @ViewBuilder private var currentPageView: some View {
        if page < pages.count {
            pageView(pages[page])
        } else if page == consentTag {
            consentPage
        } else if page == healthTag {
            healthPage
        } else if page == appleTag {
            applePage
        } else {
            onboardingPlusPage
        }
    }

    /// نقاط التقدم (بدل مؤشر TabView)
    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<(pages.count + 4), id: \.self) { i in
                Circle()
                    .fill(i == page ? Palette.cyan : Color.white.opacity(0.22))
                    .frame(width: 7, height: 7)
            }
        }
        .padding(.vertical, 10)
    }

    /// تثبيت الموافقة: الاسم + تفعيل المشاركة (يظهر في الصدارة والقروب). مرة وحدة،
    /// سواء ضغط «التالي» أو لف بإصبعه بعد ما كتب اسمه ووافق.
    private func commitConsent() {
        guard agreed && nameOK, !committed else { return }
        committed = true
        Onboarding.accept()
        let nm = String(pname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        friends.name = nm
        friends.consented = true
        Task {
            await friends.sync(force: true)
            // الموافقة = الظهور في الصدارة تلقائيًا (يقدر يخفيه بعدين من الإعدادات)
            await CommunityStore.shared.setBoard(true)
        }
    }

    private func finish() {
        // ما نكمّل ونطلّع المستخدم وشاشة «صحتي» مفتوحة (عشان ما تنقفل بوجهه)
        guard !finished, !healthAsking else { return }
        finished = true
        Haptics.success()
        Onboarding.accept()
        HealthStore.shared.start()   // ضمان: لو تخطى زر الصحة، الإذن يطلب هنا
        done()
    }

    /// نخلّي شاشة «جارٍ الاستيراد» تبين لين السجل يجهز (أو لين ٦ ثواني كحد أقصى)،
    /// وبعدها نقفلها ونقدّم المستخدم لصفحة أبل. أقل مدة ٢٫٦ ثانية عشان ما تومض بسرعة.
    private func startImportWatch() {
        let minShow = 2.6, cap = 6.0
        let begin = Date()
        func tick() {
            guard importing else { return }
            let elapsed = Date().timeIntervalSince(begin)
            if (!health.isLoading && elapsed >= minShow) || elapsed >= cap {
                Haptics.tap()
                withAnimation {
                    importing = false
                    if page == healthTag { page += 1 }   // لصفحة أبل
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { tick() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + minShow) { tick() }
    }

    private func pageView(_ p: Page) -> some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [p.colors[0].opacity(0.45), .clear], center: .center, startRadius: 4, endRadius: 110))
                    .frame(width: 220, height: 220)
                Image(systemName: p.icon)
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: p.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: p.colors[0].opacity(0.6), radius: 18)
            }
            Text(p.title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(p.body)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 30)
            Spacer()
            Spacer()
        }
    }

    private var consentPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                .frame(maxWidth: .infinity)
            Text(L("خصوصيتك تهمنا"))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)

            // الاسم إجباري: يطلع في القروب والصدارة
            VStack(alignment: .leading, spacing: 6) {
                Label(L("اسمك"), systemImage: "person.fill")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                TextField("", text: $pname, prompt: Text(L("اكتب اسمك")).foregroundColor(Palette.text3))
                    .textInputAutocapitalization(.words)
                    .disableAutocorrection(true)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.cyan.opacity(nameOK ? 0.5 : 0.18), lineWidth: 1))
                Label(L("اسمك بيظهر في الصدارة والقروبات"), systemImage: "trophy.fill")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.gold)
            }
            .padding(14)
            .glassCard()

            VStack(alignment: .leading, spacing: 12) {
                point("iphone", L("خطواتك تنقرا من «صحتي» وتبقى في جوالك."))
                point("person.3.fill", L("اسمك ومجموع خطواتك اليومي يظهرون في الصدارة والقروبات (تقدر تخفي ظهورك أي وقت من الإعدادات)."))
                point("nosign", L("ما فيه إعلانات ولا تتبع، وما نبيع بياناتك."))
                point("bell.fill", L("نرسل لك إشعارات عن قروبك، وأخبار وتحديات خطوتك. تقدر توقفها أي وقت من الإعدادات."))
                point("trash.fill", L("تقدر تحذف حسابك وبياناتك أي وقت من الإعدادات."))
            }
            .padding(16)
            .glassCard()

            Button {
                Haptics.tap()
                agreed.toggle()
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: agreed ? "checkmark.square.fill" : "square")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(agreed ? Palette.cyan : Palette.text2)
                    Text(L("قرأت وأوافق على سياسة الخصوصية وشروط الاستخدام"))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 18) {
                Link(L("سياسة الخصوصية"), destination: AppLinks.privacy)
                Link(L("شروط الاستخدام"), destination: AppLinks.terms)
            }
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.cyan)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private var applePage: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "apple.logo")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(.white)
            Text(L("احفظ حسابك"))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L("سجل دخول بأبل عشان ما يضيع حسابك لو غيرت جوالك أو حذفت التطبيق. ولو عندك حساب من قبل، يرجع لك."))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
            if apple.linked {
                Label(L("انحفظ حسابك بأبل ✓"), systemImage: "checkmark.seal.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.green)
            } else {
                AppleSignInButton()
                    .padding(.horizontal, 10)
            }
            if let m = apple.message, !apple.linked {
                Text(m)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.orange)
                    .multilineTextAlignment(.center)
            }
            Text(L("اختياري، تقدر تسويه بعدين من الإعدادات"))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private var healthPage: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Palette.pink.opacity(0.4), .clear], center: .center, startRadius: 4, endRadius: 110))
                    .frame(width: 220, height: 220)
                Image(systemName: "heart.fill")
                    .font(.system(size: 60, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Palette.pink, Palette.orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Palette.pink.opacity(0.6), radius: 18)
            }
            Text(L("اربط خطواتك"))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L("خطوتك يقرأ خطواتك من «صحتي» — الجوال والساعة.\n\n١. اضغط «اربط صحتي».\n٢. فعّل كل الموضوعات الـ٤ واضغط «متابعة».\n٣. لما يسألك كم بياناتك تشارك، اختر «كل البيانات المسجلة» عشان يطلع لك سجلك كامل (مب آخر ٣٠ يوم)."))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22)

            if healthOK {
                Label(L("انربطت صحتك ✓"), systemImage: "checkmark.seal.fill")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.green)
                    .padding(.top, 6)
            } else {
                Button {
                    guard !healthAsking else { return }
                    Haptics.tap()
                    healthAsking = true
                    // ننتظر لين المستخدم يخلص من شاشة «صحتي» (السماح/الرفض)
                    // وبعدها بس نفتح له زر «التالي» — ما يقدّم قبل ما يتعامل معها
                    HealthStore.shared.requestAuthForOnboarding { shown in
                        healthAsking = false
                        healthAsked = true
                        healthNoSheet = !shown   // أبل ما عرضت الشاشة (سبق وأجاب)
                        // عرض الشاشة انعرضت فعلاً → نطلّع شاشة «جارٍ الاستيراد» ونكمّل تلقائي
                        if shown {
                            withAnimation { importing = true }
                            startImportWatch()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if healthAsking { ProgressView().tint(.white) }
                        else { Image(systemName: "heart.fill") }
                        Text(healthAsking ? L("جاري الربط…") : L("اربط صحتي"))
                    }
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.pink, Palette.orange]))
                .disabled(healthAsking)
                .padding(.horizontal, 24)
                .padding(.top, 6)

                // أبل ما عرضت الشاشة (سبق وأجاب على الإذن): نوضّح ونعطيه زر الإعدادات
                if healthNoSheet && !healthOK {
                    VStack(spacing: 8) {
                        Text(L("إذن «صحتي» مسجّل من قبل على جهازك، وأبل ما تعيد عرضه. فعّله من الإعدادات:"))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        } label: {
                            Text(L("افتح الإعدادات ← صحتي ← خطوتك ← شغّل الكل"))
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.cyan)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
                }
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    // MARK: - شاشة «جارٍ الاستيراد» (بعد ربط صحتي)

    private var importOverlay: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 22) {
                Spacer()
                ImportPulse()
                Text(L("جارٍ الاستيراد…"))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("نحلّل خطواتك ونبني لك سجلك الكامل. ثانية بس وتطلع لك 👟"))
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 36)
                if health.todaySteps > 0 {
                    Text(L("%1$@ خطوة اليوم", Fmt.num(health.todaySteps)))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                        .padding(.top, 2)
                }
                Spacer()
                ImportBar()
                    .frame(height: 6)
                    .padding(.horizontal, 60)
                Text(L("يجري استيراد البيانات…"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .padding(.top, 6)
                    .padding(.bottom, 40)
            }
            .screenWidth()
        }
    }

    // MARK: - صفحة بلس داخل التهيئة (آخر صفحة)

    private var onboardingPlusPage: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.goldLight, Palette.gold, Palette.goldDeep],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 84, height: 84)
                    .shadow(color: Palette.gold.opacity(0.5), radius: 20)
                Image(systemName: "crown.fill")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(Color(hex: 0x3A2600))
            }
            HStack(spacing: 7) {
                Text(L("خطوتك")).foregroundStyle(.white)
                Text(L("بلس")).foregroundStyle(LinearGradient(colors: [Palette.goldLight, Palette.gold], startPoint: .top, endPoint: .bottom))
            }
            .font(.system(size: 28, weight: .heavy, design: .rounded))

            VStack(alignment: .leading, spacing: 11) {
                plusPoint("person.3.fill", L("سوّ قروبك وتحدى أخوياك"))
                plusPoint("flag.checkered", L("تحديات على كيفك + كل أرقامك القديمة"))
                plusPoint("fork.knife", L("حاسبة السعرات والأكل"))
                plusPoint("paintpalette.fill", L("ثيمات وهالة ذهبية ❄️"))
            }
            .padding(16)
            .glassCard(tint: Palette.gold)
            .padding(.horizontal, 24)

            Spacer()

            if plus.active {
                // عنده بلس أصلاً (شراء/هدية/تجربة شغّالة) — نكمّل بس
                if plus.trialActive && !plus.purchased && !plus.granted {
                    Label(L("تجربتك شغّالة — باقي %1$@ يوم", "\(plus.trialDaysLeft)"), systemImage: "gift.fill")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.gold)
                } else {
                    Label(L("بلس مفعّل عندك ✓"), systemImage: "checkmark.seal.fill")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.green)
                }
                Button { finish() } label: { Text(L("يلا نبدأ")) }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                    .padding(.horizontal, 24).padding(.top, 8)
            } else if plus.canStartTrial {
                Button {
                    Haptics.tap()
                    Task {
                        await plus.startTrial()
                        finish()
                    }
                } label: {
                    if plus.busy { ProgressView().tint(Color(hex: 0x3A2600)) }
                    else { Label(L("ابدأ تجربتك المجانية · ٣ أيام"), systemImage: "gift.fill") }
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
                .disabled(plus.busy)
                .padding(.horizontal, 24)

                Text(L("بدون بطاقة وبدون خصم — تنفتح لك كل مميزات بلس ٣ أيام، وبعدها يرجع المجاني تلقائي."))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 30)
                    .padding(.top, 4)

                Button(L("لاحقًا")) { finish() }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .disabled(plus.busy)
                    .padding(.top, 6)
            } else {
                // جرّب التجربة من قبل → يشتري أو يكمّل مجاني
                Button {
                    Haptics.tap()
                    Task { await plus.buy() }
                } label: {
                    if plus.busy { ProgressView().tint(Color(hex: 0x3A2600)) }
                    else { Label(L("اشترك في بلس · %1$@", plus.priceText), systemImage: "crown.fill") }
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
                .disabled(plus.busy)
                .padding(.horizontal, 24)

                Button(L("أكمل بالمجاني")) { finish() }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .disabled(plus.busy)
                    .padding(.top, 8)
            }

            if let m = plus.message {
                Text(m)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.orange)
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)
            }
            Spacer()
        }
        .padding(.bottom, 10)
    }

    private func plusPoint(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.gold)
                .frame(width: 30, height: 30)
                .background(Palette.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.cyan)
                .frame(width: 22)
            Text(text)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - عناصر شاشة الاستيراد

/// قلب ينبض مع هالة — أثناء استيراد السجل
private struct ImportPulse: View {
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Palette.pink.opacity(0.4), .clear], center: .center, startRadius: 4, endRadius: 120))
                .frame(width: 240, height: 240)
                .scaleEffect(pulse ? 1.12 : 0.88)
            Image(systemName: "heart.fill")
                .font(.system(size: 62, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Palette.pink, Palette.orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Palette.pink.opacity(0.6), radius: 18)
                .scaleEffect(pulse ? 1.08 : 0.94)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// شريط تقدم غير محدد (يروح ويجي) — إحساس بالشغل
private struct ImportBar: View {
    @State private var x: CGFloat = -1
    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(Color.white.opacity(0.08))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * 0.4)
                        .offset(x: x * geo.size.width)
                }
                .clipShape(Capsule())
                .onAppear {
                    x = -0.4
                    withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) { x = 1.0 }
                }
        }
    }
}

// MARK: - الانترو (أول ما يفتح التطبيق، بألوان الثيم)

struct SplashView: View {
    @State private var progress: CGFloat = 0
    @State private var showName = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Circle()
                .fill(Palette.ring.first?.opacity(0.25) ?? .clear)
                .frame(width: 280, height: 280)
                .blur(radius: 80)
                .scaleEffect(pulse ? 1.15 : 0.9)
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(AngularGradient(colors: Palette.ring + [Palette.ring.first ?? .white], center: .center),
                                style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: (Palette.ring.first ?? .white).opacity(0.6), radius: 12)
                    Image(AppTheme.active.markName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 66, height: 66)
                        .scaleEffect(showName ? 1 : 0.6)
                        .opacity(showName ? 1 : 0)
                }
                .frame(width: 120, height: 120)
                Text(L("خطوتك"))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, Palette.ring.first ?? .white], startPoint: .top, endPoint: .bottom))
                    .opacity(showName ? 1 : 0)
                    .offset(y: showName ? 0 : 10)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8)) { progress = 1 }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7).delay(0.35)) { showName = true }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}
