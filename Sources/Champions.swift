// خطوتك — © 0xF8D
//
// سجل الأبطال العام (زر 🏆 في الرئيسية): أبطال الأيام والأسابيع والشهور اللي فاتت من كل الناس.
// وصدارة القروب (تبويب «الصدارة» جنب «قروبي»): ترتيب قروبك اليوم والأسبوع والشهر.
// يحتاج supabase/v10.sql

import SwiftUI

private let dayParser: DateFormatter = {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian)
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .autoupdatingCurrent
    f.dateFormat = "yyyy-MM-dd"
    return f
}()

// MARK: - أبطال اللي فات (عام)

struct ChampionsHistory: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject private var community = CommunityStore.shared

    struct Champ: Decodable, Identifiable {
        let from: String
        let id: String
        let name: String
        let plus: Bool?
        let steps: Int
        var date: Date { dayParser.date(from: from) ?? Date() }
    }
    private struct Payload: Decodable {
        let days: [Champ]
        let weeks: [Champ]
        let months: [Champ]
    }

    @State private var data: Payload?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("أبطال اللي فات"))
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.top, 8)
            if let data {
                if data.days.isEmpty && data.weeks.isEmpty && data.months.isEmpty {
                    Text(L("أول ما يخلص يوم، بطله يطلع هنا"))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(Palette.text2)
                } else {
                    section(L("أبطال الأيام"), data.days) { Fmt.weekday($0) + " · " + Fmt.dayMonth($0) }
                    section(L("أبطال الأسابيع"), data.weeks) { L("أسبوع %1$@", "\(Fmt.dayMonth($0))") }
                    section(L("أبطال الشهور"), data.months) { Fmt.monthYear($0) }
                }
            } else if failed {
                Text(L("ما قدرنا نجيب الأبطال. اسحب لتحت وجرب مرة ثانية."))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
        .task(id: community.reloadTick) { await load() }
    }

    private func load() async {
        do {
            let d = try await Cloud.call("darbak_champions", friends.auth())
            let p = try JSONDecoder().decode(Payload.self, from: d)
            await MainActor.run { data = p; failed = false }
        } catch {
            await MainActor.run { failed = data == nil }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ list: [Champ], label: @escaping (Date) -> String) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, c in
                        HStack(spacing: 10) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Palette.gold)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(community.isBlocked(c.id) ? L("مستخدم محظور") : c.name)
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .foregroundStyle(friends.isMe(id: c.id) ? Palette.cyan : .white)
                                        .lineLimit(1)
                                    if c.plus == true {
                                        Image(systemName: "crown.fill")
                                            .font(.system(size: 9))
                                            .foregroundStyle(Palette.gold.opacity(0.8))
                                    }
                                }
                                Text(label(c.date))
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundStyle(Palette.text3)
                            }
                            Spacer()
                            Text(Fmt.num(c.steps))
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .padding(.vertical, 10)
                        if i < list.count - 1 {
                            Divider().overlay(Color.white.opacity(0.08))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .glassCard(radius: 16)
            }
        }
    }
}

// MARK: - صدارة القروب

struct GroupBoardSection: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject private var community = CommunityStore.shared
    let group: CloudGroup
    var openHistory: () -> Void = {}

    struct Row: Decodable, Identifiable {
        let id: String
        let name: String
        let level: Int?
        let plus: Bool?
        let streak: Int?
        let steps: Int
        let rank: Int
    }

    @State private var period: BoardPeriod = .day
    @State private var cache: [BoardPeriod: [Row]] = [:]
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $period) {
                ForEach(BoardPeriod.allCases) { p in
                    Text(p.title).tag(p)
                }
            }
            .pickerStyle(.segmented)

            if let rows = cache[period] {
                list(rows)
            } else if failed {
                Text(L("ما قدرنا نجيب الصدارة. اسحب لتحت وجرب مرة ثانية."))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 30)
            }

            Button {
                Haptics.tap()
                openHistory()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(Palette.gold)
                    Text(L("أبطال تحديات القروب"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.text3)
                }
                .padding(14)
                .glassCard(tint: Palette.gold)
            }
            .buttonStyle(.plain)
        }
        .task(id: "\(group.code)-\(period.rawValue)-\(community.reloadTick)") { await load() }
    }

    private func load() async {
        do {
            let d = try await Cloud.call("darbak_group_board",
                                         friends.auth().merging(["p_code": group.code, "p_period": period.rawValue]) { _, n in n })
            let rows = try JSONDecoder().decode([Row].self, from: d)
            await MainActor.run { cache[period] = rows; failed = false }
        } catch {
            await MainActor.run { failed = cache[period] == nil }
        }
    }

    private func list(_ rows: [Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                let me = friends.isMe(id: r.id)
                HStack(spacing: 12) {
                    Text(r.rank <= 3 && r.steps > 0 ? ["🥇", "🥈", "🥉"][r.rank - 1] : "\(r.rank)")
                        .font(.system(size: r.rank <= 3 && r.steps > 0 ? 20 : 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .frame(width: 30)
                    HStack(spacing: 4) {
                        Text(me ? friends.trimmedName : (community.isBlocked(r.id) ? L("مستخدم محظور") : r.name))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(me ? Palette.cyan : .white)
                            .lineLimit(1)
                        if r.plus == true {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(Palette.gold.opacity(0.8))
                        }
                        if let s = r.streak, s > 0 {
                            Text("🔥\(Fmt.num(s))")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.orange)
                        }
                    }
                    Spacer()
                    Text(Fmt.num(r.steps))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(.vertical, 11)
                if i < rows.count - 1 {
                    Divider().overlay(Color.white.opacity(0.08))
                }
            }
        }
        .padding(.horizontal, 14)
        .glassCard(radius: 18)
    }
}
