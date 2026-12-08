// خطوتك — © 0xF8D
//
// بطاقة مشاركة السلسلة: تطلع تلقائي عند ٣ و٧ و١٤ و٣٠ و٦٠ و١٠٠ يوم، ومن صفحة السلسلة.

import SwiftUI

struct StreakShareCard: View {
    let days: Int
    private var name: String { FriendStore.shared.trimmedName }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom, Palette.cardDeep], startPoint: .top, endPoint: .bottom)
            Circle().fill(Palette.orange.opacity(0.35)).frame(width: 300, height: 300).blur(radius: 100).offset(y: -40)
            Circle().fill(Palette.pink.opacity(0.25)).frame(width: 220, height: 220).blur(radius: 90).offset(x: 120, y: 220)

            VStack(spacing: 0) {
                HStack {
                    Text(L("خطوتك"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                    Spacer()
                    if !name.isEmpty {
                        Text(name)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                }
                Spacer(minLength: 0)
                Text("🔥")
                    .font(.system(size: 110))
                    .shadow(color: Palette.orange.opacity(0.8), radius: 30)
                Text(Fmt.num(days))
                    .font(.system(size: 96, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, Palette.orange], startPoint: .top, endPoint: .bottom))
                Text(Fmt.streakUnit(days))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("وصلت هدفي كل يوم وما وقفت 💪"))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Image(AppTheme.active.logoName)
                        .resizable()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text(L("حمّل خطوتك وتحداني"))
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                }
            }
            .padding(26)
        }
        .frame(width: 360, height: 640)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

struct StreakShareSheet: View {
    let days: Int
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                Text(L("شارك سلسلتك 🔥"))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 24)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 460)
                        .shadow(color: Palette.orange.opacity(0.4), radius: 20)
                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview(L("سلسلتي في خطوتك"), image: Image(uiImage: image))) {
                        Label(L("شارك"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.orange, Palette.pink]))
                    .padding(.horizontal, 24)
                } else {
                    ProgressView().tint(.white)
                }
                Spacer(minLength: 0)
            }
            .screenWidth()
        }
        .onAppear { render() }
    }

    @MainActor
    private func render() {
        let r = ImageRenderer(content: StreakShareCard(days: days)
            .environment(\.layoutDirection, AppLang.direction)
            .environment(\.locale, AppLang.locale))
        r.scale = 3
        image = r.uiImage
    }
}
