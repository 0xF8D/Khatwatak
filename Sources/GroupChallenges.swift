// خطوتك — © 0xF8D
//
// تحديات القروب وصفحة إعدادات القروب.
// التحدي: خطوات، طوابق، مسافة، أو أيام الهدف. نوعين:
// - سباق: أول واحد يوصل الهدف يفوز
// - الأعلى: اللي يجمع أكثر لين نهاية المدة يفوز
// التحديات ما تعطي XP (للمنافسة بس).

import SwiftUI
import UIKit

enum ChallengeMetric: String, CaseIterable, Identifiable {
    case steps, floors, distance, goalDays = "goal_days"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steps: return L("خطوات")
        case .floors: return L("طوابق")
        case .distance: return L("مسافة")
        case .goalDays: return L("أيام الهدف")
        }
    }

    var icon: String {
        switch self {
        case .steps: return "figure.walk"
        case .floors: return "stairs"
        case .distance: return "point.topleft.down.curvedto.point.bottomright.up"
        case .goalDays: return "target"
        }
    }

    var unit: String {
        switch self {
        case .steps: return L("خطوة")
        case .floors: return L("طابق")
        case .distance: return L("كم")
        case .goalDays: return L("يوم")
        }
    }

    /// الهدف بوحدة العرض (المسافة بالكيلو) ← قيمة السيرفر (المسافة بالمتر)
    func serverValue(_ v: Int) -> Int { self == .distance ? v * 1000 : v }

    func format(_ server: Int) -> String {
        switch self {
        case .distance: return Fmt.dec(Double(server) / 1000)
        default: return Fmt.num(server)
        }
    }

    var presets: [Int] {
        switch self {
        case .steps: return [50_000, 100_000, 150_000, 200_000]
        case .floors: return [20, 50, 100, 200]
        case .distance: return [20, 50, 100, 150]
        case .goalDays: return [3, 5, 7, 10]
        }
    }

    var stepBy: Int {
        switch self {
        case .steps: return 5_000
        case .floors, .distance: return 5
        case .goalDays: return 1
        }
    }

    var defaultTarget: Int { presets[1] }

    /// اسم الهدف بالكلام: «١٠٠ ألف خطوة»
    func phrase(_ display: Int) -> String {
        if self == .steps && display >= 1000 && display % 1000 == 0 {
            return L("%1$@ ألف خطوة", "\(Fmt.num(display / 1000))")
        }
        return "\(Fmt.num(display)) \(unit)"
    }
}

// MARK: - كرت التحدي

struct ChallengeCard: View {
    @EnvironmentObject var friends: FriendStore
    @EnvironmentObject var health: HealthStore
    let group: CloudGroup
    let challenge: GroupChallenge
    let onNew: () -> Void
    @State private var expanded = false
    @State private var confirmCancel = false

    private var metric: ChallengeMetric { ChallengeMetric(rawValue: challenge.metric) ?? .steps }

    private struct Line: Identifiable {
        let id: String
        let name: String
        let level: Int
        let plus: Bool
        let total: Int
        let reached: Double?
        let isMe: Bool
    }

    private var lines: [Line] {
        let byID = Dictionary(uniqueKeysWithValues: challenge.standings.map { ($0.id.lowercased(), $0) })
        let list = group.members.map { m -> Line in
            let s = byID[m.id.lowercased()]
            let me = friends.isMe(m)
            return Line(id: m.id, name: me ? friends.trimmedName : m.name,
                        level: me ? health.progress.level.level : m.level,
                        plus: me ? PlusStore.shared.paidActive : m.isPlus,
                        total: s?.total ?? 0, reached: s?.reached, isMe: me)
        }
        return list.sorted { a, b in
            if challenge.isRace {
                switch (a.reached, b.reached) {
                case let (x?, y?): return x < y
                case (.some, nil): return true
                case (nil, .some): return false
                default: break
                }
            }
            return a.total > b.total
        }
    }

    private var title: String {
        let display = metric == .distance ? challenge.target / 1000 : challenge.target
        if challenge.isRace {
            return L("أول واحد يوصل %1$@", "\(metric.phrase(display))")
        }
        switch metric {
        case .steps: return L("مين يمشي أكثر خطوات؟")
        case .floors: return L("مين يطلع طوابق أكثر؟")
        case .distance: return L("مين يقطع مسافة أطول؟")
        case .goalDays: return L("مين يوصل هدفه أكثر أيام؟")
        }
    }

    private var winner: Line? {
        let l = lines
        if challenge.isRace, let first = l.first, first.reached != nil { return first }
        if challenge.ended, let first = l.first, first.total > 0 { return first }
        return nil
    }

    var body: some View {
        let l = lines
        let shown = expanded ? l : Array(l.prefix(3))
        let top = challenge.isRace ? max(challenge.target, 1) : max(l.first?.total ?? 1, 1)
        let finished = challenge.ended || (challenge.isRace && winner != nil)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(statusText, systemImage: finished ? "flag.checkered" : "bolt.fill")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.pink.opacity(0.85))
                Spacer()
                Text(challenge.isRace ? L("سباق") : L("الأعلى"))
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Palette.pink, in: Capsule())
                if friends.canManage(group) {
                    Menu {
                        Button { onNew() } label: { Label(L("تحدي جديد"), systemImage: "plus") }
                        if !finished {
                            Button(role: .destructive) { confirmCancel = true } label: {
                                Label(L("ألغ التحدي"), systemImage: "xmark")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 28, height: 26)
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: metric.icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Palette.pink)
                Text(title)
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let w = winner {
                HStack(spacing: 10) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Palette.gold)
                    MemberAvatar(name: w.name, level: w.level, plus: w.plus, size: 30)
                    Text(w.isMe ? L("فزت أنت! 🎉") : L("فاز %1$@", "\(w.name)"))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.gold)
                    Spacer()
                }
                .padding(10)
                .background(Palette.gold.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            ForEach(Array(shown.enumerated()), id: \.element.id) { i, line in
                HStack(spacing: 10) {
                    Text(Fmt.num(i + 1))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(i == 0 ? Palette.gold : Palette.text3)
                        .frame(width: 16)
                    MemberAvatar(name: line.name, level: line.level, plus: line.plus, size: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(line.isMe ? L("%1$@ (أنت)", "\(line.name)") : line.name)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(line.isMe ? Palette.cyan : .white)
                                .lineLimit(1)
                            if challenge.isRace && line.reached != nil {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Palette.green)
                            }
                            Spacer()
                            Text(metric.format(line.total))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.text2)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule()
                                    .fill(LinearGradient(colors: [Palette.violet, Palette.pink], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(4, g.size.width * min(Double(line.total) / Double(top), 1)))
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }

            if l.count > 3 {
                Button(expanded ? L("أقل") : L("شوف الكل (%1$@)", "\(Fmt.num(l.count))")) {
                    withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.pink.opacity(0.85))
            }

            if finished && friends.canManage(group) {
                Button {
                    onNew()
                } label: {
                    Label(L("تحدي جديد"), systemImage: "bolt.fill")
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
            }
        }
        .padding(16)
        .background(
            ZStack {
                LinearGradient(colors: [Palette.violet.opacity(0.42), Palette.card, Palette.bgTop],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(RadialGradient(colors: [Palette.pink.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 90))
                    .frame(width: 180, height: 180)
                    .offset(x: 140, y: -70)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.pink.opacity(0.4), lineWidth: 1))
        .shadow(color: Palette.pink.opacity(0.15), radius: 14)
        .confirmationDialog(L("تلغي التحدي لكل القروب؟"), isPresented: $confirmCancel, titleVisibility: .visible) {
            Button(L("ألغه"), role: .destructive) { Task { await friends.cancelChallenge(in: group) } }
            Button(L("رجوع"), role: .cancel) {}
        }
    }

    private var statusText: String {
        if challenge.ended { return L("خلص التحدي") }
        if challenge.isRace && winner != nil { return L("خلص السباق") }
        let left = challenge.daysLeft
        let period: String
        switch challenge.totalDays {
        case 1: period = L("تحدي اليوم")
        case 7: period = L("تحدي الأسبوع")
        case 28...31: period = L("تحدي الشهر")
        default: period = L("تحدي %1$@ أيام", "\(Fmt.num(challenge.totalDays))")
        }
        if left <= 1 { return L("%1$@ · آخر يوم", "\(period)") }
        return L("%1$@ · باقي %2$@ أيام", "\(period)", "\(Fmt.num(left))")
    }
}

// MARK: - إنشاء تحدي

struct ChallengeSheet: View {
    @EnvironmentObject var friends: FriendStore
    @Environment(\.dismiss) private var dismiss
    let group: CloudGroup

    @State private var metric: ChallengeMetric = .steps
    @State private var race = true
    @State private var target = ChallengeMetric.steps.defaultTarget
    @State private var days = 7

    private let durations: [(Int, String)] = [(1, L("يوم")), (3, L("٣ أيام")), (7, L("أسبوع")), (14, L("أسبوعين")), (30, L("شهر"))]

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("تحدي جديد"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.top, 22)
                    if group.challenge.map({ !$0.ended }) ?? false {
                        Text(L("فيه تحدي شغال، الجديد بيلغيه"))
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.orange)
                    }

                    section(L("على وش؟"))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(ChallengeMetric.allCases) { m in
                            Button {
                                Haptics.tap()
                                metric = m
                                target = m.defaultTarget
                                if m == .goalDays { target = min(target, days) }
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: m.icon)
                                        .font(.system(size: 20, weight: .bold))
                                    Text(m.title)
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                }
                                .foregroundStyle(metric == m ? .white : Palette.text2)
                                .frame(maxWidth: .infinity, minHeight: 72)
                                .background((metric == m ? Palette.cyan.opacity(0.14) : Color.white.opacity(0.04)),
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(metric == m ? Palette.cyan : Color.white.opacity(0.08), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    section(L("نوع التحدي"))
                    Picker("", selection: $race) {
                        Text(L("🏁 سباق: أول من يوصل")).tag(true)
                        Text(L("🏆 الأعلى بنهاية المدة")).tag(false)
                    }
                    .pickerStyle(.segmented)

                    if race {
                        section(L("الهدف"))
                        HStack {
                            stepButton("minus") { target = max(metric.stepBy, target - metric.stepBy) }
                            Spacer()
                            VStack(spacing: 2) {
                                Text(Fmt.num(target))
                                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .contentTransition(.numericText())
                                Text(metric.unit)
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundStyle(Palette.text3)
                            }
                            Spacer()
                            stepButton("plus") { target += metric.stepBy }
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        chips(metric.presets.map { ($0, metric == .steps ? L("%1$@ ألف", "\(Fmt.num($0 / 1000))") : Fmt.num($0)) },
                              selected: target) { target = $0 }
                    }

                    section(L("المدة"))
                    chips(durations.map { ($0.0, $0.1) }, selected: days) {
                        days = $0
                        if metric == .goalDays { target = min(target, days) }
                    }

                    Text(summary)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .padding(.top, 8)

                    Button {
                        Task {
                            let t = race ? metric.serverValue(target) : 1
                            if await friends.createChallenge(in: group, metric: metric.rawValue,
                                                             kind: race ? "race" : "total", target: t, days: days) {
                                dismiss()
                            }
                        }
                    } label: {
                        Label(L("ابدأ التحدي"), systemImage: "bolt.fill")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
                    .disabled(friends.busy)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .screenWidth()
            }
        }
        .overlay(alignment: .top) {
            if let t = friends.toast { ToastBubble(text: t) { friends.toast = nil } }
        }
    }

    private var summary: String {
        let d = durations.first { $0.0 == days }?.1 ?? L("%1$@ أيام", "\(Fmt.num(days))")
        if race {
            return L("أول واحد في «%1$@» يوصل %2$@ خلال %3$@ يفوز.", "\(group.name)", "\(metric.phrase(target))", "\(d)")
        }
        return L("اللي يجمع أكثر %1$@ في «%2$@» خلال %3$@ يفوز.", "\(metric.title)", "\(group.name)", "\(d)")
    }

    private func section(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.text2)
            .padding(.top, 10)
    }

    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.easeOut(duration: 0.15)) { action() }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Palette.cyan)
                .frame(width: 42, height: 42)
                .background(Palette.cyan.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func chips(_ items: [(Int, String)], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                Button {
                    Haptics.tap()
                    pick(item.0)
                } label: {
                    Text(item.1)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(selected == item.0 ? .white : Palette.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background((selected == item.0 ? Palette.pink.opacity(0.18) : Color.white.opacity(0.04)), in: Capsule())
                        .overlay(Capsule().strokeBorder(selected == item.0 ? Palette.pink : Color.white.opacity(0.1), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - إعدادات القروب

struct GroupSettingsSheet: View {
    @EnvironmentObject var friends: FriendStore
    @EnvironmentObject var health: HealthStore
    @Environment(\.dismiss) private var dismiss
    let code: String

    @State private var name = ""
    @State private var isPrivate = false
    @State private var loaded = false
    @State private var confirmLeave = false
    @State private var action: MemberAction?
    @State private var showInvite = false

    enum MemberAction: Identifiable {
        case kick(GroupMember), transfer(GroupMember)
        var id: String {
            switch self {
            case .kick(let m): return "k" + m.id
            case .transfer(let m): return "t" + m.id
            }
        }
    }

    private var group: CloudGroup? { friends.groups.first { $0.code == code } }

    var body: some View {
        ZStack {
            AppBackground()
            if let g = group {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(g.name)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.top, 22)
                        codeCard(g)
                        if friends.isOwner(g) { ownerCard(g) }
                        membersCard(g)
                        Button(friends.isOwner(g) ? L("احذف القروب") : L("اطلع من القروب")) {
                            confirmLeave = true
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.pink))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                    .screenWidth()
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    name = g.name
                    isPrivate = g.privateGroup
                }
                .confirmationDialog(friends.isOwner(g) ? L("تحذف القروب لكل الأعضاء؟") : L("تطلع من القروب؟"),
                                    isPresented: $confirmLeave, titleVisibility: .visible) {
                    Button(friends.isOwner(g) ? L("احذف القروب") : L("اطلع"), role: .destructive) {
                        Task {
                            await friends.leave(g)
                            dismiss()
                        }
                    }
                    Button(L("إلغاء"), role: .cancel) {}
                }
                .confirmationDialog(actionTitle, isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }),
                                    titleVisibility: .visible, presenting: action) { a in
                    switch a {
                    case .kick(let m):
                        Button(L("طلّعه"), role: .destructive) { Task { await friends.kick(m, from: g) } }
                    case .transfer(let m):
                        Button(L("انقل الملكية لـ%1$@", "\(m.name)"), role: .destructive) { Task { await friends.transfer(g, to: m) } }
                    }
                    Button(L("إلغاء"), role: .cancel) {}
                }
            } else {
                Text(L("القروب ما عاد موجود"))
                    .foregroundStyle(Palette.text2)
                    .onAppear { dismiss() }
            }
        }
        .overlay(alignment: .top) {
            if let t = friends.toast { ToastBubble(text: t) { friends.toast = nil } }
        }
        .sheet(isPresented: $showInvite) {
            if let g = group {
                InviteShareView(group: g)
                    .appEnvironment()
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var actionTitle: String {
        switch action {
        case .kick(let m)?: return L("تطلع %1$@ من القروب؟ (ما يقدر يرجع بنفس الكود)", "\(m.name)")
        case .transfer(let m)?: return L("%1$@ بيصير المالك، وأنت تصير مشرف", "\(m.name)")
        case nil: return ""
        }
    }

    private func codeCard(_ g: CloudGroup) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("كود القروب"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
                Text(g.code)
                    .font(.system(size: 24, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Palette.cyan)
                    .tracking(2)
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer()
            Button {
                UIPasteboard.general.string = g.code
                Haptics.tap()
                friends.toast = L("نسخت الكود ✓")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.07), in: Circle())
            }
            .foregroundStyle(.white)
            Button {
                showInvite = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [Palette.violet, Palette.pink], startPoint: .leading, endPoint: .trailing), in: Circle())
            }
            .foregroundStyle(.white)
        }
        .padding(14)
        .glassCard(tint: Palette.cyan)
    }

    private func ownerCard(_ g: CloudGroup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            InputField(title: L("اسم القروب"), text: $name, placeholder: g.name)
            Text(L("مين يقدر يدخل؟"))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
            Picker("", selection: $isPrivate) {
                Text(L("عام: بالكود على طول")).tag(false)
                Text(L("خاص: بموافقتي")).tag(true)
            }
            .pickerStyle(.segmented)
            if g.privateGroup && !isPrivate && !g.pendingRequests.isEmpty {
                Text(L("لو صار عام، الطلبات اللي تنتظر بتدخل كلها"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
            Button(L("احفظ")) {
                hideKeyboard()
                Task { await friends.updateGroup(g, name: name, isPrivate: isPrivate) }
            }
            .buttonStyle(SoftButtonStyle(color: Palette.cyan))
            .disabled(friends.busy || (name.trimmingCharacters(in: .whitespaces) == g.name && isPrivate == g.privateGroup))
        }
        .padding(16)
        .glassCard()
    }

    private func membersCard(_ g: CloudGroup) -> some View {
        let owner = friends.isOwner(g)
        let manager = friends.canManage(g)
        return VStack(alignment: .leading, spacing: 4) {
            Text(L("الأعضاء (%1$@ من %2$@)", "\(Fmt.num(g.members.count))", "\(Fmt.num(PlusStore.maxMembers))"))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.bottom, 6)
            ForEach(g.members) { m in
                let me = friends.isMe(m)
                HStack(spacing: 10) {
                    MemberAvatar(name: me ? friends.trimmedName : m.name,
                                 level: me ? health.progress.level.level : m.level,
                                 plus: me ? PlusStore.shared.paidActive : m.isPlus, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(me ? L("%1$@ (أنت)", "\(m.name)") : m.name)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(m.isOwner ? L("المالك") : (m.isAdmin ? L("مشرف") : L("عضو")))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(m.isOwner ? Palette.gold : (m.isAdmin ? Palette.cyan : Palette.text3))
                    }
                    Spacer()
                    if !me && !m.isOwner && (owner || (manager && !m.isAdmin)) {
                        Menu {
                            if owner {
                                Button {
                                    Task { await friends.setRole(m, in: g, admin: !m.isAdmin) }
                                } label: {
                                    Label(m.isAdmin ? L("شيل الإشراف") : L("خله مشرف"), systemImage: "person.badge.key")
                                }
                                Button {
                                    action = .transfer(m)
                                } label: {
                                    Label(L("انقل ملكية القروب له"), systemImage: "crown")
                                }
                            }
                            Button(role: .destructive) {
                                action = .kick(m)
                            } label: {
                                Label(L("طلّعه من القروب"), systemImage: "person.fill.xmark")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Palette.text2)
                                .frame(width: 34, height: 34)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            if !owner && manager {
                Text(L("أنت مشرف: تقبل الطلبات وتطلع الأعضاء وتسوي تحديات"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .padding(.top, 4)
            }
        }
        .padding(16)
        .glassCard()
    }
}
