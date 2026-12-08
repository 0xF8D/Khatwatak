// خطوتك — © 0xF8D
//
// أوسمة الإنجازات: تنحسب من سجل خطواتك (حتى القديم)، فتنفتح لك أول ما تحقق الشرط.

import SwiftUI

struct Achievement: Identifiable {
    let id: String
    let icon: String
    let title: String
    let detail: String
    let colors: [Color]
    let earned: Bool
}

enum Achievements {
    static func all(steps: [Date: Int], goal: Int) -> [Achievement] {
        let days = steps.keys.sorted()
        let total = steps.values.reduce(0, +)
        let best = steps.values.max() ?? 0

        // أطول سلسلة أيام وصلت فيها الهدف
        var longest = 0, run = 0
        var prev: Date?
        let cal = AppCalendar.local
        for d in days {
            let ok = (steps[d] ?? 0) >= goal
            if ok, let p = prev, cal.dateComponents([.day], from: p, to: d).day == 1, run > 0 {
                run += 1
            } else {
                run = ok ? 1 : 0
            }
            if !ok { run = 0 }
            longest = max(longest, run)
            prev = d
        }

        // أفضل أسبوع (أحد ← سبت)
        var weeks: [Date: Int] = [:]
        for (d, s) in steps {
            if let w = cal.dateInterval(of: .weekOfYear, for: d)?.start { weeks[w, default: 0] += s }
        }
        let bestWeek = weeks.values.max() ?? 0

        let gold = [Palette.gold, Palette.orange]
        let cool = [Palette.cyan, Palette.blue]
        let hot = [Palette.orange, Palette.pink]
        let royal = [Palette.violet, Palette.pink]

        return [
            Achievement(id: "t100k", icon: "figure.walk", title: L("أول ١٠٠ ألف"),
                        detail: L("مجموع خطواتك وصل ١٠٠ ألف خطوة"), colors: cool, earned: total >= 100_000),
            Achievement(id: "t500k", icon: "figure.walk.motion", title: L("نص مليون"),
                        detail: L("مجموع خطواتك وصل ٥٠٠ ألف خطوة"), colors: cool, earned: total >= 500_000),
            Achievement(id: "t1m", icon: "crown.fill", title: L("المليونير"),
                        detail: L("مجموع خطواتك وصل مليون خطوة"), colors: gold, earned: total >= 1_000_000),
            Achievement(id: "s7", icon: "flame.fill", title: L("أسبوع كامل"),
                        detail: L("وصلت هدفك ٧ أيام ورا بعض"), colors: hot, earned: longest >= 7),
            Achievement(id: "s30", icon: "flame.circle.fill", title: L("شهر نار"),
                        detail: L("وصلت هدفك ٣٠ يوم ورا بعض"), colors: hot, earned: longest >= 30),
            Achievement(id: "d20k", icon: "bolt.fill", title: L("يوم الوحش"),
                        detail: L("مشيت ٢٠ ألف خطوة في يوم واحد"), colors: royal, earned: best >= 20_000),
            Achievement(id: "d30k", icon: "bolt.circle.fill", title: L("ما يوقف"),
                        detail: L("مشيت ٣٠ ألف خطوة في يوم واحد"), colors: royal, earned: best >= 30_000),
            Achievement(id: "w100k", icon: "calendar", title: L("أسبوع الـ١٠٠"),
                        detail: L("مشيت ١٠٠ ألف خطوة في أسبوع واحد"), colors: gold, earned: bestWeek >= 100_000)
        ]
    }
}

struct AchievementsCard: View {
    let steps: [Date: Int]
    let goal: Int
    @State private var picked: Achievement?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        let list = Achievements.all(steps: steps, goal: goal)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("الأوسمة"))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(L("%1$@ من %2$@", "\(Fmt.num(list.filter(\.earned).count))", "\(Fmt.num(list.count))"))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(list) { a in
                    Button {
                        Haptics.tap()
                        picked = a
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(a.earned ? LinearGradient(colors: a.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                                                   : LinearGradient(colors: [Color.white.opacity(0.06), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                                    .shadow(color: a.earned ? a.colors[0].opacity(0.5) : .clear, radius: 8)
                                Image(systemName: a.earned ? a.icon : "lock.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(a.earned ? .white : Palette.text3)
                            }
                            .frame(width: 56, height: 56)
                            Text(a.title)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(a.earned ? .white : Palette.text3)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .glassCard(tint: Palette.violet)
        .alert(picked?.title ?? "", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } })) {
            Button(L("تمام"), role: .cancel) {}
        } message: {
            Text((picked?.earned ?? false) ? "✓ " + (picked?.detail ?? "") : picked?.detail ?? "")
        }
    }
}
