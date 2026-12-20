// خطوتك — © 0xF8D
//
// شارة «أول ١٠٠» (الرواد): بطاقة أسود وفضي برقمك (#07)، تطلع جنب اسمك في القروب،
// وتنفتح بضغطة، وفيها زر مشاركة. الرقم يجي من السيرفر (darbak_my_status).

import SwiftUI

/// البطاقة نفسها
struct PioneerCard: View {
    let number: Int
    var width: CGFloat = 320

    private var h: CGFloat { width * 0.62 }
    private var label: String { String(format: "#%02d", number) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x1C1C1F), Color(hex: 0x0A0A0B), Color(hex: 0x050505)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            // لمعة فضية بالعرض
            RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
                .fill(LinearGradient(stops: [
                    .init(color: .clear, location: 0.25),
                    .init(color: .white.opacity(0.10), location: 0.45),
                    .init(color: .clear, location: 0.62)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color(hex: 0xD9DCE3).opacity(0.7), Color(hex: 0x55585F).opacity(0.5)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)

            VStack(alignment: .leading, spacing: 0) {
                Text("KHATWATAK · DAY ONE")
                    .font(.system(size: width * 0.04, weight: .bold, design: .rounded))
                    .tracking(width * 0.01)
                    .foregroundStyle(Color(hex: 0xC9CDD6))
                Spacer(minLength: 0)
                Text(label)
                    .font(.system(size: width * 0.21, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xAEB3BE), Color(hex: 0xE6E8EE)],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.6), radius: 4, y: 3)
                Spacer(minLength: 0)
                HStack {
                    Image(AppTheme.active.logoName)
                        .resizable()
                        .frame(width: width * 0.12, height: width * 0.12)
                        .clipShape(RoundedRectangle(cornerRadius: width * 0.028, style: .continuous))
                    Spacer()
                    Text(L("من الرواد"))
                        .font(.system(size: width * 0.045, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0xE6E8EE))
                }
            }
            .padding(width * 0.06)
            .environment(\.layoutDirection, .leftToRight)

            // الشريحة الفضية
            RoundedRectangle(cornerRadius: width * 0.014, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xE9EBEF), Color(hex: 0x9EA3AD), Color(hex: 0xD3D6DC)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: width * 0.12, height: width * 0.085)
                .offset(x: width * 0.82, y: h * 0.27)
        }
        .frame(width: width, height: h)
        .environment(\.layoutDirection, .leftToRight)
        .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
    }
}

/// «#07» الصغيرة جنب الاسم
struct PioneerTag: View {
    let number: Int

    var body: some View {
        Text(String(format: "#%02d", number))
            .font(.system(size: 9, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(hex: 0xE6E8EE))
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Color(hex: 0x0A0A0B), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(hex: 0xC9CDD6).opacity(0.6), lineWidth: 0.8))
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityLabel(L("من الرواد %1$@", "\(number)"))
    }
}

/// الصفحة اللي تنفتح لما تضغط الشارة
struct PioneerSheet: View {
    let number: Int
    let name: String
    var joined: Date? = nil
    var isMe = false
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                PioneerCard(number: number, width: 320)
                    .padding(.top, 34)
                Text(name)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("واحد من أول ١٠٠ شخص حمّلوا خطوتك 🤍"))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .multilineTextAlignment(.center)
                if let joined {
                    Text(L("انضم %1$@", "\(Fmt.dayMonthYear(joined))"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                if isMe, let image {
                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview(L("بطاقة الرواد في خطوتك"), image: Image(uiImage: image))) {
                        Label(L("شارك البطاقة"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Color(hex: 0x6B7080), Color(hex: 0x2A2D35)]))
                    .padding(.horizontal, 24)
                    .padding(.top, 6)
                }
                Spacer(minLength: 0)
            }
            .screenWidth()
        }
        .onAppear { if isMe { render() } }
    }

    @MainActor
    private func render() {
        let card = VStack(spacing: 18) {
            PioneerCard(number: number, width: 340)
            Text(name)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L("واحد من أول ١٠٠ شخص حمّلوا خطوتك 🤍"))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.7))
        }
        .padding(30)
        .background(LinearGradient(colors: [Color(hex: 0x0B0D16), Color(hex: 0x151827)], startPoint: .top, endPoint: .bottom))
        .environment(\.layoutDirection, AppLang.direction)
        .environment(\.locale, AppLang.locale)
        let r = ImageRenderer(content: card)
        r.scale = 3
        image = r.uiImage
    }
}

/// بطاقتك في الإعدادات (لصاحبها بس)
struct PioneerSettingsCard: View {
    @ObservedObject private var community = CommunityStore.shared
    @ObservedObject private var friends = FriendStore.shared
    @State private var open = false

    var body: some View {
        if let n = community.pioneer {
            Button {
                Haptics.tap()
                open = true
            } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("بطاقتك 🤍"))
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L("أنت رقم %1$@ من أول ١٠٠ شخص حمّلوا خطوتك. اضغط عشان تشوفها أو تشاركها", "\(Fmt.num(n))"))
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    PioneerCard(number: n, width: 120)
                }
                .padding(16)
                .glassCard()
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                PioneerSheet(number: n, name: friends.trimmedName, joined: community.pioneerAt, isMe: true)
                    .appEnvironment()
                    .presentationDetents([.large])
            }
        }
    }
}
