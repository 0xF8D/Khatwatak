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
    @State private var page = Onboarding.accepted ? 4 : 0
    @State private var agreed = Onboarding.accepted
    @State private var finished = false
    @ObservedObject private var apple = AppleAccount.shared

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
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { i, p in
                        pageView(p).tag(i)
                    }
                    consentPage.tag(pages.count)
                    applePage.tag(pages.count + 1)
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .onChange(of: page) { p in
                    // ما يتعدى صفحة الموافقة إلا لما يوافق
                    if p > pages.count && !agreed { withAnimation { page = pages.count } }
                }
                .onChange(of: apple.linked) { linked in
                    // سجل دخول بأبل: نقفل الترحيب ونبدأ على طول
                    guard linked, page == pages.count + 1 else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { finish() }
                }
                .onAppear {
                    // انبنت من جديد وأنت مسجل بأبل: لا تعيد الترحيب
                    if Onboarding.accepted && apple.linked {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { finish() }
                    }
                }

                if page < pages.count {
                    Button {
                        withAnimation { page += 1 }
                    } label: {
                        Text(L("التالي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                } else if page == pages.count {
                    Button {
                        Haptics.tap()
                        Onboarding.accept()
                        withAnimation { page += 1 }
                    } label: {
                        Text(L("التالي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                    .disabled(!agreed)
                    .opacity(agreed ? 1 : 0.5)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                } else {
                    Button {
                        finish()
                    } label: {
                        Text(apple.linked ? L("يلا نبدأ") : L("تخطي"))
                    }
                    .buttonStyle(NeonButtonStyle(colors: apple.linked ? [Palette.cyan, Palette.blue] : [Palette.text3, Palette.text3]))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
            .screenWidth()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        Haptics.success()
        Onboarding.accept()
        done()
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
            VStack(alignment: .leading, spacing: 12) {
                point("iphone", L("خطواتك تنقرا من «صحتي» وتبقى في جوالك."))
                point("person.3.fill", L("لو دخلت قروب أو الصدارة، ينرسل اسمك ومجموع خطواتك اليومي بس، وبموافقتك."))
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
