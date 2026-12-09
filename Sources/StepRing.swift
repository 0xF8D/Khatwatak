// خطوتك — © 0xF8D

import SwiftUI

struct StepRing: View {
    let steps: Int
    let goal: Int

    private var raw: Double { Double(steps) / Double(max(goal, 1)) }
    private var progress: Double { min(raw, 1) }
    private var complete: Bool { raw >= 1 }
    @State private var spin = false
    @State private var glow = false
    private var tier: BadgeTier? { BadgeTier.highest(for: steps) }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let lw = size * 0.085
            let r = (size - lw) / 2

            ZStack {
                // توهج خلفي
                Circle()
                    .fill(RadialGradient(colors: [Palette.blue.opacity(0.28), Palette.violet.opacity(0.08), .clear],
                                         center: .center, startRadius: size * 0.1, endRadius: size * 0.62))
                    .scaleEffect(1.15)

                // تدريجات داخلية
                ForEach(0..<48, id: \.self) { i in
                    let major = i % 4 == 0
                    Capsule()
                        .fill(Color.white.opacity(major ? 0.28 : 0.1))
                        .frame(width: major ? 2.2 : 1.4, height: major ? lw * 0.42 : lw * 0.24)
                        .offset(y: -(r - lw * 1.05))
                        .rotationEffect(.degrees(Double(i) * 7.5))
                }

                // المسار
                Circle()
                    .stroke(Color.white.opacity(0.06), lineWidth: lw)
                Circle()
                    .stroke(Palette.bgTop.opacity(0.6), lineWidth: lw * 0.55)

                // التقدم
                if complete {
                    // وصلت هدفك: الحلقة تقفل كاملة بألوان متصلة (اللون الأخير يرجع للأول فما فيه فاصل فوق)،
                    // والألوان تدور ببطء، وبس الرقم يزيد
                    Circle()
                        .stroke(
                            AngularGradient(colors: Palette.ring + Palette.ring.reversed().dropFirst(),
                                            center: .center),
                            lineWidth: lw)
                        .rotationEffect(.degrees(spin ? 270 : -90))
                        .shadow(color: Palette.cyan.opacity(glow ? 0.75 : 0.45), radius: glow ? 14 : 9)
                        .shadow(color: Palette.violet.opacity(0.45), radius: 24)
                        .onAppear {
                            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) { spin = true }
                            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { glow = true }
                        }
                    // لمعة رفيعة تلف فوق الحلقة
                    Circle()
                        .trim(from: 0, to: 0.08)
                        .stroke(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.85), .white.opacity(0)],
                                               startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: lw * 0.35, lineCap: .round))
                        .rotationEffect(.degrees(spin ? 630 : -90))
                } else {
                    Circle()
                        .trim(from: 0, to: max(progress, 0.002))
                        .stroke(
                            AngularGradient(colors: Palette.ring,
                                            center: .center,
                                            startAngle: .degrees(0),
                                            endAngle: .degrees(360 * max(progress, 0.05))),
                            style: StrokeStyle(lineWidth: lw, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: Palette.cyan.opacity(0.55), radius: 10)
                        .shadow(color: Palette.violet.opacity(0.45), radius: 24)
                }

                // نقاط الدروع على الحلقة (تختفي لما تقفل الحلقة عشان تطلع نظيفة)
                ForEach(complete ? [] : BadgeTier.all.filter { $0.steps <= goal }) { t in
                    let f = Double(t.steps) / Double(max(goal, 1))
                    let a = (-90 + 360 * f) * Double.pi / 180
                    let reached = steps >= t.steps
                    Circle()
                        .fill(reached ? t.primary : Color.white.opacity(0.25))
                        .overlay(Circle().stroke(Color.white.opacity(reached ? 0.9 : 0.3), lineWidth: 1.5))
                        .frame(width: lw * 0.42, height: lw * 0.42)
                        .shadow(color: reached ? t.primary : .clear, radius: 6)
                        .position(x: size / 2 + r * CGFloat(cos(a)), y: size / 2 + r * CGFloat(sin(a)))
                }

                // رأس الحلقة المضيء (يختفي لما تقفل الحلقة)
                if progress > 0.01 && !complete {
                    let a = (-90 + 360 * progress) * Double.pi / 180
                    Circle()
                        .fill(Color.white)
                        .frame(width: lw * 0.5, height: lw * 0.5)
                        .shadow(color: .white, radius: 5)
                        .shadow(color: Palette.pink, radius: 10)
                        .position(x: size / 2 + r * CGFloat(cos(a)), y: size / 2 + r * CGFloat(sin(a)))
                }

                center(size: size)
                    .padding(.horizontal, lw * 1.8)
                    .environment(\.layoutDirection, AppLang.direction)
            }
            // الحلقة ترسم مع عقارب الساعة من فوق، حتى لو الجوال عربي (بدونها تنقلب وتبدأ من تحت)
            .environment(\.layoutDirection, .leftToRight)
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .animation(.spring(response: 0.9, dampingFraction: 0.8), value: progress)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func center(size: CGFloat) -> some View {
        VStack(spacing: size * 0.02) {
            ZStack {
                if let tier {
                    CrystalBadge(tier: tier, size: size * 0.2)
                        .id(tier.steps)
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                } else {
                    Image(systemName: "figure.walk")
                        .font(.system(size: size * 0.085, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Palette.cyan.opacity(0.7), radius: 8)
                }
            }
            .frame(height: size * 0.2)
            .animation(.spring(response: 0.6, dampingFraction: 0.6), value: tier?.steps)

            TickingSteps(target: steps)
                .font(.system(size: size * 0.19, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.white, Palette.cyan.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Palette.blue.opacity(0.6), radius: 12)
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            Text(L("من %1$@ خطوة", "\(Fmt.num(goal))"))
                .font(.system(size: size * 0.048, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07), in: Capsule())
        }
    }
}

/// العداد يزيد خطوة خطوة وأنت فاتح التطبيق: الآيفون يرسل الخطوات دفعات (+٣، +٥…)،
/// فنوزّع كل دفعة على الوقت لين الدفعة الجاية عشان يمشي العداد بسلاسة بدون وقفات.
/// أول ما تفتح التطبيق (أو ترجع له) يطلع رقمك على طول بدون عد. شكل بس، الرقم الحقيقي ما يتغير.
struct TickingSteps: View {
    let target: Int
    @Environment(\.scenePhase) private var phase
    @State private var shown: Int?
    @State private var job: Task<Void, Never>?
    /// قبل هالوقت أي تحديث يطلع مباشرة (التطبيق توه انفتح ويلحق الأرقام)
    @State private var settleUntil = Date().addingTimeInterval(3)
    /// متى وصلت آخر دفعة (عشان نعرف كم نوزّع الدفعة الجاية)
    @State private var lastBatch = Date()

    var body: some View {
        Text(Fmt.num(shown ?? target))
            .contentTransition(.numericText())
            .onAppear { jump(to: target, settle: true) }
            .onChange(of: target) { new in tick(to: new) }
            .onChange(of: phase) { p in
                if p == .active { jump(to: target, settle: true) } else { job?.cancel() }
            }
            .onDisappear { job?.cancel() }
    }

    private func jump(to new: Int, settle: Bool = false) {
        job?.cancel()
        if settle { settleUntil = Date().addingTimeInterval(3) }
        lastBatch = Date()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { shown = new }
    }

    private func tick(to new: Int) {
        let now = Date()
        let from = shown ?? new
        let diff = new - from
        // نزول، أو التطبيق توه انفتح، أو قفزة كبيرة (فوق ٢٠٠): نروح للرقم مباشرة
        guard diff > 0, diff <= 200, now >= settleUntil else {
            jump(to: new)
            return
        }
        // نوزّع الدفعة على نفس الوقت اللي أخذته الدفعة اللي قبلها (بين ١ و٦ ثواني)
        // فالعداد يظل يمشي لين توصل الدفعة الجاية بدل ما يركض ويوقف
        let window = min(6, max(1, now.timeIntervalSince(lastBatch)))
        lastBatch = now
        let step = min(1.0, max(0.03, window / Double(diff)))
        job?.cancel()
        job = Task { @MainActor in
            var v = from
            while v < new {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                if Task.isCancelled { return }
                v += 1
                withAnimation(.easeOut(duration: min(step, 0.25))) { shown = v }
            }
        }
    }
}
