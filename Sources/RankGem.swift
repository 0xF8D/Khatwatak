// خطوتك — © 0xF8D
//
// أحجار الرتب: برونزي، فضي، ذهبي، ياقوتي، ملكي، ماسي.
// كل ما زادت الرتبة: قصّات أكثر، ولمعة وتوهج أقوى، والماسي له أشعة تلف.

import SwiftUI

enum GemStyle: Int {
    case bronze, silver, gold, ruby, royal, diamond, legendary

    /// فاتح، وسط، غامق، أغمق
    var palette: [Color] {
        switch self {
        case .bronze: return [Color(hex: 0xE0A183), Color(hex: 0xA5512E), Color(hex: 0x6E2E16), Color(hex: 0x3E170A)]
        case .silver: return [Color(hex: 0xFFFFFF), Color(hex: 0xC9D3E3), Color(hex: 0x8B97AD), Color(hex: 0x56627A)]
        case .gold: return [Color(hex: 0xFFFBD0), Color(hex: 0xFFD819), Color(hex: 0xE0A800), Color(hex: 0x8A6500)]
        case .ruby: return [Color(hex: 0xFF9AA8), Color(hex: 0xE0213F), Color(hex: 0x9C0C24), Color(hex: 0x5C0414)]
        case .royal: return [Color(hex: 0xE8C8FF), Color(hex: 0x9B4DFF), Color(hex: 0x5F1FB8), Color(hex: 0x2C0A66)]
        case .diamond: return [Color(hex: 0xFFFFFF), Color(hex: 0xD9FBFF), Color(hex: 0x8FE9FF), Color(hex: 0x4FB6E8)]
        case .legendary: return [Color(hex: 0xFFF3C0), Color(hex: 0xFFC24D), Color(hex: 0xB24BFF), Color(hex: 0x3A0E7A)]
        }
    }

    var glow: Color {
        switch self {
        case .bronze: return Color(hex: 0xB5603A)
        case .silver: return Color(hex: 0xD6DEEB)
        case .gold: return Color(hex: 0xFFD400)
        case .ruby: return Color(hex: 0xFF3A5C)
        case .royal: return Color(hex: 0xB46BFF)
        case .diamond: return Color(hex: 0x9FF0FF)
        case .legendary: return Color(hex: 0xD08BFF)
        }
    }

    /// عدد الأضلاع، نسبة الوجه الداخلي، قصّات نجمية، الدوران
    fileprivate var cut: (n: Int, rx: CGFloat, ry: CGFloat, inner: CGFloat, star: Bool, rot: Double) {
        switch self {
        case .bronze: return (6, 60, 70, 0.52, false, -90)
        case .silver: return (6, 62, 74, 0.5, true, -90)
        case .gold: return (8, 66, 74, 0.5, true, -67.5)
        case .ruby: return (10, 68, 76, 0.48, true, -90)
        case .royal: return (12, 62, 82, 0.46, true, -75)
        case .diamond: return (0, 0, 0, 0, false, 0)
        case .legendary: return (16, 70, 78, 0.46, true, -90)
        }
    }
}

struct RankGem: View {
    let style: GemStyle
    var size: CGFloat = 60
    /// اللمعات والأشعة والتوهج (نطفيها للأحجام الصغيرة)
    var effects = true

    @State private var twinkle = false
    @State private var spin = false

    init(style: GemStyle, size: CGFloat = 60, effects: Bool = true) {
        self.style = style
        self.size = size
        self.effects = effects
    }

    init(level: Int, size: CGFloat = 60, effects: Bool = true) {
        self.init(style: Rank.of(level: level).gem, size: size, effects: effects)
    }

    private var tier: Int { style.rawValue }

    var body: some View {
        ZStack {
            if effects && (style == .diamond || style == .legendary) {
                Rays(color: style.glow)
                    .frame(width: size * 1.15, height: size * 1.15)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .opacity(0.6)
            }
            if effects && tier >= 2 && style != .royal {
                Circle()
                    .fill(RadialGradient(colors: [style.glow.opacity(0.15 + Double(tier) * 0.08), .clear],
                                         center: .center, startRadius: 0, endRadius: size * 0.5))
                    .frame(width: size * 1.05, height: size * 1.05)
                    .scaleEffect(twinkle ? 1.05 : 0.95)
            }
            GemCanvas(style: style)
                .frame(width: size, height: size)
                .shadow(color: style.glow.opacity(effects ? 0.65 : 0.35), radius: effects ? (2 + CGFloat(tier) * 2.5) * size / 100 : 1)
            if effects && size >= 36 {
                sparkles
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard effects else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { twinkle = true }
            if style == .diamond || style == .legendary {
                withAnimation(.linear(duration: 18).repeatForever(autoreverses: false)) { spin = true }
            }
        }
    }

    /// مواقع اللمعات (من ٢٠٠×٢٠٨)
    private var sparkles: some View {
        let spots: [(CGFloat, CGFloat, CGFloat)] = [(150, 52, 9), (56, 150, 6), (160, 148, 7), (48, 62, 8), (100, 26, 12), (30, 104, 7)]
        let count = (style == .diamond || style == .legendary) ? 6 : min(tier, 4)
        return ZStack {
            ForEach(0..<count, id: \.self) { i in
                let s = spots[i]
                Sparkle()
                    .fill(Color.white)
                    .frame(width: (s.2 + CGFloat(tier)) * 2 * size / 200, height: (s.2 + CGFloat(tier)) * 2 * size / 200)
                    .shadow(color: .white, radius: 2)
                    .scaleEffect(twinkle == (i % 2 == 0) ? 1 : 0.45)
                    .opacity(twinkle == (i % 2 == 0) ? 1 : 0.5)
                    .position(x: s.0 * size / 200, y: s.1 * size / 208)
            }
        }
        .frame(width: size, height: size)
    }
}

/// لمعة رباعية
struct Sparkle: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let s = min(r.width, r.height) / 2
        let k = s * 0.12
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - s))
        p.addQuadCurve(to: CGPoint(x: c.x + s, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + s), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - s, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - s), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }
}

/// أشعة الماسي
private struct Rays: View {
    let color: Color

    var body: some View {
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let r = min(sz.width, sz.height) / 2
            for i in 0..<16 {
                let a = Double(i) * .pi * 2 / 16
                var p = Path()
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a - 0.05)), y: c.y + r * CGFloat(sin(a - 0.05))))
                p.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a + 0.05)), y: c.y + r * CGFloat(sin(a + 0.05))))
                p.closeSubpath()
                ctx.fill(p, with: .radialGradient(Gradient(colors: [.white.opacity(0.9), color.opacity(0)]),
                                                  center: c, startRadius: r * 0.2, endRadius: r))
            }
        }
    }
}

// MARK: - الرسم

private struct GemCanvas: View {
    let style: GemStyle

    var body: some View {
        Canvas { ctx, sz in
            let s = min(sz.width / 200, sz.height / 208)
            let ox = (sz.width - 200 * s) / 2
            let oy = (sz.height - 208 * s) / 2
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
            if style == .diamond {
                drawDiamond(&ctx, pt, s)
            } else {
                drawCut(&ctx, pt, s)
            }
        }
    }

    private func poly(_ n: Int, _ rx: CGFloat, _ ry: CGFloat, _ rot: Double) -> [CGPoint] {
        (0..<n).map { i in
            let a = (rot + 360 * Double(i) / Double(n)) * .pi / 180
            return CGPoint(x: 100 + rx * CGFloat(cos(a)), y: 104 + ry * CGFloat(sin(a)))
        }
    }

    private func path(_ pts: [CGPoint], _ pt: (CGFloat, CGFloat) -> CGPoint) -> Path {
        var p = Path()
        guard let f = pts.first else { return p }
        p.move(to: pt(f.x, f.y))
        for q in pts.dropFirst() { p.addLine(to: pt(q.x, q.y)) }
        p.closeSubpath()
        return p
    }

    private func drawCut(_ ctx: inout GraphicsContext, _ pt: (CGFloat, CGFloat) -> CGPoint, _ s: CGFloat) {
        let c = style.palette
        let cut = style.cut
        let P = poly(cut.n, cut.rx, cut.ry, cut.rot)
        let Q = poly(cut.n, cut.rx * cut.inner, cut.ry * cut.inner, cut.rot)
        let outer = path(P, pt)

        ctx.fill(outer, with: .linearGradient(Gradient(stops: [.init(color: c[0], location: 0),
                                                                 .init(color: c[1], location: 0.45),
                                                                 .init(color: c[3], location: 1)]),
                                               startPoint: pt(30, 30), endPoint: pt(170, 180)))
        let n = cut.n
        for i in 0..<n {
            let a = P[i], b = P[(i + 1) % n], qa = Q[i], qb = Q[(i + 1) % n]
            let ang = atan2(Double((a.y + b.y) / 2 - 104), Double((a.x + b.x) / 2 - 100))
            let lit = -cos(ang + .pi * 135 / 180)
            let col: Color = lit > 0 ? .white : .black
            let op = 0.08 + abs(lit) * 0.32
            if cut.star {
                let m = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                let mq = CGPoint(x: (qa.x + qb.x) / 4 + m.x / 2, y: (qa.y + qb.y) / 4 + m.y / 2)
                ctx.fill(path([a, mq, qa], pt), with: .color(col.opacity(op)))
                ctx.fill(path([b, mq, qb], pt), with: .color(col.opacity(op * 0.7)))
                ctx.fill(path([a, m, mq], pt), with: .color(col.opacity(min(op * 1.2, 0.6))))
                ctx.fill(path([b, m, mq], pt), with: .color(col.opacity(op * 0.5)))
                ctx.fill(path([qa, mq, qb], pt), with: .color(.white.opacity(0.05 + max(lit, 0) * 0.2)))
            } else {
                ctx.fill(path([a, b, qb, qa], pt), with: .color(col.opacity(op)))
            }
        }
        // الوجه
        let table = path(Q, pt)
        ctx.fill(table, with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.95), location: 0),
                                                                 .init(color: c[0], location: 0.35),
                                                                 .init(color: c[2], location: 1)]),
                                               center: pt(85, 80), startRadius: 0, endRadius: cut.rx * s))
        // لمعة مايلة وتغميق الأطراف
        ctx.drawLayer { l in
            l.clip(to: outer)
            l.fill(path([CGPoint(x: 20, y: 40), CGPoint(x: 120, y: -20), CGPoint(x: 150, y: 0), CGPoint(x: 40, y: 70)], pt),
                   with: .color(.white.opacity(0.22)))
            l.fill(path([CGPoint(x: 60, y: 200), CGPoint(x: 200, y: 90), CGPoint(x: 200, y: 120), CGPoint(x: 90, y: 215)], pt),
                   with: .color(.white.opacity(0.08)))
            l.fill(Path(CGRect(origin: pt(0, 0), size: CGSize(width: 200 * s, height: 208 * s))),
                   with: .radialGradient(Gradient(stops: [.init(color: .clear, location: 0.6),
                                                          .init(color: .black.opacity(0.28), location: 1)]),
                                         center: pt(100, 104), startRadius: 0, endRadius: 120 * s))
        }
        // الحواف
        ctx.stroke(outer, with: .color(.white.opacity(0.55)), lineWidth: max(1, 2 * s))
        ctx.stroke(table, with: .color(.white.opacity(0.35)), lineWidth: max(0.6, 1.2 * s))
        for i in 0..<n {
            var l = Path()
            l.move(to: pt(P[i].x, P[i].y))
            l.addLine(to: pt(Q[i].x, Q[i].y))
            ctx.stroke(l, with: .color(.white.opacity(0.25)), lineWidth: max(0.5, s))
        }
    }

    private func drawDiamond(_ ctx: inout GraphicsContext, _ pt: (CGFloat, CGFloat) -> CGPoint, _ s: CGFloat) {
        let top: CGFloat = 40, girdle: CGFloat = 86, tip: CGFloat = 190, w: CGFloat = 86, tw: CGFloat = 46
        let crown = path([CGPoint(x: 100 - tw, y: top), CGPoint(x: 100 + tw, y: top),
                          CGPoint(x: 100 + w, y: girdle), CGPoint(x: 100 - w, y: girdle)], pt)
        let pav = path([CGPoint(x: 100 - w, y: girdle), CGPoint(x: 100 + w, y: girdle), CGPoint(x: 100, y: tip)], pt)
        let ice = Gradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex: 0xD9FBFF), location: 0.35),
                                   .init(color: Color(hex: 0x8FE9FF), location: 0.6), .init(color: Color(hex: 0x4FB6E8), location: 1)])
        ctx.fill(crown, with: .linearGradient(ice, startPoint: pt(14, 40), endPoint: pt(186, 190)))
        ctx.fill(pav, with: .linearGradient(ice, startPoint: pt(14, 40), endPoint: pt(186, 190)))

        let ts: [CGFloat] = [100 - tw, 100 - tw / 3, 100 + tw / 3, 100 + tw]
        let shades: [Double] = [0.35, 0.12, 0.28]
        for i in 0..<3 {
            ctx.fill(path([CGPoint(x: ts[i], y: top), CGPoint(x: ts[i + 1], y: top),
                           CGPoint(x: (ts[i] + ts[i + 1]) / 2, y: girdle - 16)], pt), with: .color(.white.opacity(shades[i])))
        }
        let gx: [CGFloat] = [100 - w, 100 - w / 2, 100, 100 + w / 2, 100 + w]
        for i in 0..<4 {
            ctx.fill(path([CGPoint(x: gx[i], y: girdle), CGPoint(x: gx[i + 1], y: girdle),
                           CGPoint(x: (gx[i] + gx[i + 1]) / 2, y: girdle - 16)], pt),
                     with: .color(i % 2 == 0 ? .white.opacity(0.3) : Color(hex: 0x2A7FB8).opacity(0.25)))
        }
        ctx.fill(path([CGPoint(x: 100 - tw, y: top), CGPoint(x: 100 - w, y: girdle), CGPoint(x: 100 - w * 0.75, y: girdle - 16)], pt),
                 with: .color(.white.opacity(0.45)))
        ctx.fill(path([CGPoint(x: 100 + tw, y: top), CGPoint(x: 100 + w, y: girdle), CGPoint(x: 100 + w * 0.75, y: girdle - 16)], pt),
                 with: .color(Color(hex: 0x1F6FA8).opacity(0.3)))
        let px: [CGFloat] = [100 - w, 100 - w * 0.6, 100 - w * 0.2, 100 + w * 0.2, 100 + w * 0.6, 100 + w]
        let pOps: [Double] = [0.45, 0.18, 0.35, 0.22, 0.3]
        for i in 0..<5 {
            ctx.fill(path([CGPoint(x: px[i], y: girdle), CGPoint(x: px[i + 1], y: girdle), CGPoint(x: 100, y: tip)], pt),
                     with: .color((i == 0 || i == 2 ? Color.white : Color(hex: 0x1F6FA8)).opacity(pOps[i])))
        }
        // ألوان قوس قزح
        let rainbow = Gradient(colors: [Color(hex: 0xFF9AD5).opacity(0.55), Color(hex: 0xFFE58A).opacity(0.4),
                                        Color(hex: 0x8AFFC9).opacity(0.4), Color(hex: 0x8AC8FF).opacity(0.5), Color(hex: 0xC79BFF).opacity(0.55)])
        ctx.fill(pav, with: .linearGradient(rainbow, startPoint: pt(14, 140), endPoint: pt(186, 140)))
        ctx.drawLayer { l in
            l.opacity = 0.6
            l.fill(crown, with: .linearGradient(rainbow, startPoint: pt(14, 60), endPoint: pt(186, 60)))
        }
        // الحواف
        let outline = path([CGPoint(x: 100 - tw, y: top), CGPoint(x: 100 + tw, y: top), CGPoint(x: 100 + w, y: girdle),
                            CGPoint(x: 100, y: tip), CGPoint(x: 100 - w, y: girdle)], pt)
        ctx.stroke(outline, with: .color(.white), style: StrokeStyle(lineWidth: max(1, 2.2 * s), lineJoin: .round))
        var g = Path()
        g.move(to: pt(100 - w, girdle)); g.addLine(to: pt(100 + w, girdle))
        ctx.stroke(g, with: .color(.white), lineWidth: max(0.8, 1.6 * s))
        for x in px.dropFirst().dropLast() {
            var l = Path()
            l.move(to: pt(x, girdle)); l.addLine(to: pt(100, tip))
            ctx.stroke(l, with: .color(.white.opacity(0.55)), lineWidth: max(0.5, s))
        }
    }
}
