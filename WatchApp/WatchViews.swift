// خطوتك — © 0xF8D
// شاشات الساعة: الحلقة، الموية، القروب

import SwiftUI

struct WatchRoot: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        NavigationStack {
            TabView {
                StepsPage().tag(0)
                WaterPage().tag(1)
                GroupPage().tag(2)
            }
            .tabViewStyle(.verticalPage)
            .containerBackground(for: .tabView) { WatchBackground(theme: model.snap.theme) }
        }
    }
}

struct WatchBackground: View {
    let theme: String
    var body: some View {
        let s = WTheme.surfaces(theme)
        LinearGradient(colors: [s[1], s[0]], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - الحلقة

struct WatchRing: View {
    let progress: Double
    let colors: [Color]
    var width: CGFloat = 12

    var body: some View {
        ZStack {
            Circle().stroke(colors[0].opacity(0.16), lineWidth: width)
            Circle()
                .trim(from: 0, to: min(max(progress, 0.002), 1))
                .stroke(AngularGradient(colors: colors + [colors[0]], center: .center),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(colors[3], style: StrokeStyle(lineWidth: width * 0.55, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}

struct StepsPage: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        let s = model.snap
        let a = WTheme.accents(s.theme)
        VStack(spacing: 6) {
            ZStack {
                WatchRing(progress: s.progress, colors: a)
                VStack(spacing: 0) {
                    Text(WFmt.num(s.steps))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(WL("من %1$@", WFmt.num(s.goal)))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                    if s.streak > 0 {
                        Text("🔥 " + WFmt.num(s.streak))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(WTheme.flame)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 118)

            HStack(spacing: 0) {
                stat(WFmt.dec(s.distanceKm), WL("كم"), a[0])
                stat(WFmt.num(s.kcal), WL("سعرة"), a[2])
                stat(WFmt.num(s.floors), WL("طابق"), a[3])
            }
        }
        .padding(.horizontal, 4)
        .navigationTitle(WL("خطوتك"))
    }

    private func stat(_ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - الموية

struct WaterPage: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        let s = model.snap
        VStack(spacing: 8) {
            ZStack {
                WatchRing(progress: s.waterProgress,
                          colors: [WTheme.water, Color(watchHex: 0x3D7BFF), Color(watchHex: 0x22E1FF), Color(watchHex: 0x9FE8FF)],
                          width: 10)
                VStack(spacing: 0) {
                    Text("💧").font(.system(size: 18))
                    Text(WFmt.num(s.waterMl))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(WL("من %1$@ مل", WFmt.num(s.waterGoal)))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.horizontal, 14)
            }
            .frame(height: 104)

            Button {
                model.addWater(250)
            } label: {
                Text(WL("+٢٥٠ مل"))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
            }
            .tint(WTheme.water)
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 4)
        .navigationTitle(WL("مويتي"))
    }
}

// MARK: - القروب

struct GroupPage: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        let s = model.snap
        let a = WTheme.accents(s.theme)
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if s.ranks.isEmpty {
                    VStack(spacing: 6) {
                        Text("👥").font(.system(size: 28))
                        Text(WL("ادخل قروب من الجوال وتنافس مع ربعك"))
                            .font(.system(size: 13, weight: .medium))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
                } else {
                    Text(s.groupName)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(a[0])
                        .lineLimit(1)
                    ForEach(s.ranks.prefix(8)) { r in
                        HStack(spacing: 6) {
                            Text(medal(r.rank))
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .frame(width: 22)
                            Text(r.me ? WL("أنت") : r.name)
                                .font(.system(size: 14, weight: r.me ? .bold : .medium))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(WFmt.num(r.steps))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(r.me ? a[0] : .white.opacity(0.75))
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .background(RoundedRectangle(cornerRadius: 10)
                            .fill(r.me ? a[0].opacity(0.18) : Color.white.opacity(0.07)))
                    }
                }
            }
        }
        .navigationTitle(WL("ترتيب اليوم"))
    }

    private func medal(_ rank: Int) -> String {
        switch rank {
        case 1: return "🥇"
        case 2: return "🥈"
        case 3: return "🥉"
        default: return WFmt.num(rank)
        }
    }
}
