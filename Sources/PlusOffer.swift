// خطوتك — © 0xF8D
//
// عرض ترقية ذكي: لما المستخدم يلمس ميزة بلس، نطلع له بطاقة لطيفة
// تذكر الميزة اللي بغاها بالضبط + مزايا بلس، وزر يفتح الباقات.

import SwiftUI

struct PlusOffer: View {
    let feature: String          // اسم الميزة اللي لمسها، مثل «التقويم الكامل»
    let icon: String
    let perk: String             // سطر يوضّح وش بياخذ
    var extraPerks: [String] = []

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var plus = PlusStore.shared
    @State private var showFull = false

    private var perks: [String] {
        extraPerks.isEmpty
            ? [perk,
               L("قروبات وتحديات مع أخوياك"),
               L("كل أرقامك القديمة بالتقويم"),
               L("ثيمات وهالة ذهبية في الصدارة")]
            : ([perk] + extraPerks)
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Palette.text2)
                            .padding(10)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                ScrollView {
                    VStack(spacing: 18) {
                        ZStack {
                            Circle().fill(Palette.gold.opacity(0.15)).frame(width: 82, height: 82)
                            Image(systemName: icon)
                                .font(.system(size: 34, weight: .bold))
                                .foregroundStyle(Palette.gold)
                                .shadow(color: Palette.gold.opacity(0.5), radius: 10)
                        }
                        .padding(.top, 4)

                        VStack(spacing: 6) {
                            Text(L("«%1$@» من خطوتك بلس 👑", "\(feature)"))
                                .font(.system(size: 21, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(perk)
                                .font(.system(size: 14, design: .rounded))
                                .foregroundStyle(Palette.text2)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(perks, id: \.self) { p in
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(Palette.gold)
                                    Text(p)
                                        .font(.system(size: 14, weight: .medium, design: .rounded))
                                        .foregroundStyle(.white)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(tint: Palette.gold)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)
                    .screenWidth()
                }

                VStack(spacing: 10) {
                    Button { showFull = true } label: {
                        Label(plus.trialEligible ? L("ابدأ ٧ أيام مجاناً") : L("اشترك في بلس"),
                              systemImage: "crown.fill")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.gold, Palette.orange]))
                    Button(L("مب الحين")) { dismiss() }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .screenWidth()
            }
        }
        .sheet(isPresented: $showFull) { PlusView().appEnvironment() }
    }
}
