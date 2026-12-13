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
                // leading يلف تلقائيًا: يمين بالعربي، يسار بالإنجليزي
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("جلسة مشي"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("شغّل التايمر وشوف كم خطوة ومسافة وسعرات مشيتها"))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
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

    /// وقفها بعد ما مشى → نعرض الحصيلة بنفس الشاشة
    private var finished: Bool { !session.isRunning && session.summary != nil }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 24) {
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

                // التايمر دايم فوق
                if finished {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(Palette.green)
                        .shadow(color: Palette.green.opacity(0.7), radius: 10)
                }
                Text(WalkSession.clock(session.elapsed))
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text(statusLine)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(session.isRunning ? Palette.green : (finished ? Palette.gold : Palette.text2))
                    .multilineTextAlignment(.center)

                // الأرقام تحت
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

                // الأزرار
                if finished {
                    VStack(spacing: 12) {
                        Button {
                            session.start()
                        } label: {
                            Label(L("ابدأ من جديد"), systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.green, Palette.cyan]))

                        Button {
                            dismiss()
                        } label: {
                            Text(L("تم")).frame(maxWidth: .infinity)
                        }
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                } else {
                    Button {
                        if session.isRunning { session.stop(); Haptics.success() }
                        else { session.start() }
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
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .screenWidth()
        }
        .onAppear {
            // كل ما نفتح الشاشة من جديد نبدأ نظيف (لو مو شغّال تايمر)
            if !session.isRunning { session.reset() }
        }
    }

    private var statusLine: String {
        if session.isRunning { return L("ماشي الحين…") }
        if finished {
            return session.steps <= 0
                ? L("ما سجّلنا خطوات — جرّب وأنت تمشي")
                : L("خلّصت 👏 هذي حصيلة مشيتك")
        }
        return L("جاهز تبدأ؟")
    }
}
