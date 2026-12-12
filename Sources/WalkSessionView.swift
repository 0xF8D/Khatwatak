// خطوتك — © 0xF8D
//
// واجهة جلسة المشي: كرت في الصفحة الرئيسية + شاشة التايمر المباشرة + شاشة الملخّص.

import SwiftUI

// كرت صغير في الصفحة الرئيسية يفتح شاشة التايمر
struct WalkSessionCard: View {
    @State private var show = false

    var body: some View {
        Button {
            show = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Palette.green.opacity(0.18))
                        .frame(width: 46, height: 46)
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Palette.green)
                }
                VStack(alignment: .trailing, spacing: 3) {
                    Text(L("جلسة مشي"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("شغّل التايمر وشوف كم خطوة ومسافة وسعرات مشيتها"))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text2)
            }
            .padding(14)
            .glassCard(radius: 18, tint: Palette.green)
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $show) {
            WalkSessionLiveView()
                .appEnvironment()
        }
    }
}

// شاشة التايمر المباشرة
struct WalkSessionLiveView: View {
    @ObservedObject private var session = WalkSession.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showSummary = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 26) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Palette.text2)
                            .padding(10)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    Spacer()
                    Text(L("جلسة مشي"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    Color.clear.frame(width: 40, height: 40)
                }

                Spacer()

                // الساعة
                Text(WalkSession.clock(session.elapsed))
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text(session.isRunning ? L("ماشي الحين…") : L("جاهز تبدأ؟"))
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(session.isRunning ? Palette.green : Palette.text2)

                // الأرقام المباشرة
                HStack(spacing: 12) {
                    StatBox(icon: "figure.walk", value: Fmt.num(session.steps),
                            unit: L("خطوة"), color: Palette.green)
                    StatBox(icon: "location.north.line.fill", value: Fmt.dec(session.distanceKm),
                            unit: L("كم"), color: Palette.cyan)
                    StatBox(icon: "flame.fill", value: Fmt.num(session.kcal),
                            unit: L("سعرة"), color: Palette.orange)
                }
                .padding(.horizontal, 18)

                Spacer()

                // زر التشغيل / الإيقاف
                Button {
                    if session.isRunning {
                        session.stop()
                        showSummary = true
                    } else {
                        session.start()
                    }
                } label: {
                    Label(session.isRunning ? L("إيقاف") : L("ابدأ"),
                          systemImage: session.isRunning ? "stop.fill" : "play.fill")
                }
                .buttonStyle(NeonButtonStyle(colors: session.isRunning
                                             ? [Palette.pink, Palette.orange]
                                             : [Palette.green, Palette.cyan]))
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .screenWidth()
        }
        .sheet(isPresented: $showSummary) {
            if let s = session.summary {
                WalkSummaryView(summary: s) { dismiss() }
                    .appEnvironment()
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
        }
    }
}

// شاشة الملخّص بعد الإيقاف
struct WalkSummaryView: View {
    let summary: WalkSession.Summary
    var onClose: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    private var line: String {
        if summary.steps <= 0 { return L("ما سجّلنا خطوات هالمرة — جرّب مرة ثانية وأنت تمشي.") }
        return L("مشيت %1$@ خطوة خلال %2$@ 👏", Fmt.num(summary.steps), WalkSession.clock(summary.duration))
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 22) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(Palette.green)
                    .shadow(color: Palette.green.opacity(0.7), radius: 10)
                    .padding(.top, 8)

                Text(line)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    StatBox(icon: "stopwatch.fill", value: WalkSession.clock(summary.duration),
                            unit: L("المدة"), color: Palette.violet)
                    StatBox(icon: "location.north.line.fill", value: Fmt.dec(summary.distanceKm),
                            unit: L("كم"), color: Palette.cyan)
                    StatBox(icon: "flame.fill", value: Fmt.num(summary.kcal),
                            unit: L("سعرة"), color: Palette.orange)
                }
                .padding(.horizontal, 18)

                Spacer()

                Button {
                    dismiss()
                    onClose()
                } label: {
                    Text(L("تمام"))
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.green, Palette.cyan]))
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .screenWidth()
        }
    }
}
