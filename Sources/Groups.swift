// خطوتك — © 0xF8D
//
// صفحة القروب: الترتيب، التحدي، الطلبات، وصفحات الدخول والإنشاء والإعدادات.

import SwiftUI
import UIKit

// MARK: - صورة العضو (أول حرف + لون المستوى، والمشترك بإطار ذهبي)

struct MemberAvatar: View {
    let name: String
    let level: Int
    var plus = false
    var size: CGFloat = 40

    private var initial: String {
        let t = name.trimmingCharacters(in: .whitespaces)
        return t.first.map { String($0).uppercased() } ?? "؟"
    }

    var body: some View {
        let rank = Rank.of(level: level)
        ZStack {
            Circle()
                .fill(rank.gradient)
            Text(initial)
                .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                .foregroundStyle(rank.gem == .silver || rank.gem == .diamond || rank.gem == .gold ? Color(hex: 0x16203A) : .white)
        }
        .frame(width: size, height: size)
        .overlay {
            if plus {
                PlusHalo(size: size)
            }
        }
        .overlay(alignment: .bottomLeading) {
            // حجر الرتبة
            RankGem(style: rank.gem, size: size * 0.52, effects: false)
                .shadow(color: .black.opacity(0.6), radius: 2)
                .offset(x: -size * 0.16, y: size * 0.12)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// إطار المشترك: هالة ذهبية تلف وتنبض، ولمعات حولها
struct PlusHalo: View {
    let size: CGFloat
    @State private var spin = false
    @State private var pulse = false

    private var ring: CGFloat { max(2.5, size * 0.085) }

    var body: some View {
        ZStack {
            // توهج ينبض
            Circle()
                .stroke(Palette.gold.opacity(pulse ? 0.55 : 0.25), lineWidth: ring * 2.2)
                .blur(radius: ring * (pulse ? 2.2 : 1.4))
                .padding(-ring * 1.2)
            // الحلقة: ذهب متدرج يلف
            Circle()
                .strokeBorder(
                    AngularGradient(colors: [Color(hex: 0xFFF6CF), Palette.gold, Color(hex: 0xFF9A3D), Palette.goldLight,
                                             Palette.goldDeep, Color(hex: 0xFFF6CF)],
                                    center: .center),
                    lineWidth: ring)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .padding(-ring * 1.15)
            // خط لمعة أبيض يدور
            Circle()
                .trim(from: 0, to: 0.12)
                .stroke(LinearGradient(colors: [.white.opacity(0), .white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: ring * 0.55, lineCap: .round))
                .rotationEffect(.degrees(spin ? 360 * 2 : 0))
                .padding(-ring * 0.7)
            // حد داخلي رفيع
            Circle()
                .strokeBorder(Color.white.opacity(0.55), lineWidth: 0.8)
                .padding(-ring * 0.15)
            if size >= 34 {
                sparkle(x: -0.36, y: -0.42, s: 0.16, on: pulse)
                sparkle(x: 0.46, y: 0.30, s: 0.11, on: !pulse)
                sparkle(x: 0.44, y: -0.18, s: 0.08, on: pulse)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func sparkle(x: CGFloat, y: CGFloat, s: CGFloat, on: Bool) -> some View {
        Sparkle()
            .fill(Color.white)
            .frame(width: size * s * 2, height: size * s * 2)
            .shadow(color: Palette.goldLight, radius: 3)
            .scaleEffect(on ? 1 : 0.35)
            .opacity(on ? 1 : 0.3)
            .offset(x: size * x, y: size * y)
    }
}

// MARK: - الصفحة

struct FriendsView: View {
    @EnvironmentObject var friends: FriendStore
    @EnvironmentObject var health: HealthStore
    @ObservedObject private var plus = PlusStore.shared

    @State private var editingProfile = false
    @State private var sheet: SheetKind?
    @State private var weekMember: WeekSheet?
    @State private var codeInput = ""
    @State private var boardTab = false
    @State private var pioneerOpen: PioneerOpen?

    struct PioneerOpen: Identifiable {
        let number: Int
        let name: String
        let isMe: Bool
        var id: Int { number }
    }
    @ObservedObject private var community = CommunityStore.shared

    enum SheetKind: Identifiable {
        case join, create, challenge(CloudGroup), settings(CloudGroup), plus, history(CloudGroup)
        var id: String {
            switch self {
            case .history(let g): return "h-\(g.code)"
            case .join: return "join"
            case .create: return "create"
            case .challenge(let g): return "ch-\(g.code)"
            case .settings(let g): return "set-\(g.code)"
            case .plus: return "plus"
            }
        }
    }

    struct WeekSheet: Identifiable {
        let id: String
        let name: String
        let level: Int
        let plus: Bool
        let days: [Int]
        var member: GroupMember? = nil
        var group: CloudGroup? = nil
    }

    static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = AppLang.locale
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    if !Cloud.isConfigured {
                        notice(L("القروبات مو مفعلة في هذي النسخة."))
                    } else {
                        if !friends.consented {
                            consentCard
                        } else if editingProfile {
                            profileEditor
                        }

                        if friends.consented && friends.hasName && friends.selectedGroup != nil {
                            Picker("", selection: $boardTab) {
                                Text(L("قروبي")).tag(false)
                                Text(L("🏆 الصدارة")).tag(true)
                            }
                            .pickerStyle(.segmented)
                        }

                        if boardTab && friends.consented && friends.hasName, let g = friends.selectedGroup {
                            if friends.groups.count > 1 {
                                groupSwitcher
                            }
                            GroupBoardSection(group: g, openHistory: { sheet = .history(g) })
                        } else {

                        ForEach(friends.pending) { p in
                            pendingCard(p)
                        }

                        if let g = friends.selectedGroup {
                            if friends.groups.count > 1 {
                                groupSwitcher
                            }
                            if friends.canManage(g) && !g.pendingRequests.isEmpty {
                                requestsCard(g)
                            }
                            if let c = g.challenge {
                                ChallengeCard(group: g, challenge: c, onNew: { sheet = .challenge(g) })
                            }
                            rankingCard(g)
                        } else if friends.consented {
                            joinHero
                            howItWorks
                            createTeaser
                        }
                        }

                        if friends.offline {
                            notice(L("ما فيه اتصال بالإنترنت. الأرقام تتحدث أول ما يرجع."))
                        }
                    }
                }
                .padding(.horizontal, 18)
                .screenWidth()
                .padding(.bottom, 30)
            }
            .refreshable {
                await friends.sync(force: true)
                if boardTab { await MainActor.run { CommunityStore.shared.reloadTick += 1 } }
            }
        }
        .overlay(alignment: .top) { toastView }
        .animation(.easeInOut(duration: 0.25), value: friends.toast)
        .sheet(item: $sheet) { s in
            sheetView(s)
                .appEnvironment()
        }
        .sheet(item: $weekMember) { m in
            MemberWeekView(name: m.name, level: m.level, plus: m.plus, days: m.days, onNudge: nudgeAction(m),
                           memberID: m.member?.id, groupCode: m.group?.code)
                .appEnvironment()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $pioneerOpen) { p in
            PioneerSheet(number: p.number, name: p.name, joined: p.isMe ? community.pioneerAt : nil, isMe: p.isMe)
                .appEnvironment()
                .presentationDetents([.large])
        }
        .onChange(of: friends.importTick) { _ in
            // فتحت رابط دعوة ولسى ما كتبت اسمك
            if !friends.hasName { codeInput = friends.pendingCode }
        }
        .liveBoardRefresh()
    }

    @ViewBuilder
    private func sheetView(_ s: SheetKind) -> some View {
        switch s {
        case .join:
            GroupSheet(startOnCreate: false, openPlus: { sheet = .plus })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        case .create:
            GroupSheet(startOnCreate: true, openPlus: { sheet = .plus })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        case .challenge(let g):
            ChallengeSheet(group: g)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        case .settings(let g):
            GroupSettingsSheet(code: g.code)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        case .plus:
            PlusView()
        case .history(let g):
            HistorySheet(group: g)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - الراس

    private var header: some View {
        HStack(alignment: .bottom) {
            if boardTab, let g = friends.selectedGroup {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("الصدارة"))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(g.name)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .lineLimit(1)
                }
            } else if let g = friends.selectedGroup {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(L("%1$@ عضو", "\(Fmt.num(g.members.count))"))
                        if g.privateGroup {
                            Label(L("خاص"), systemImage: "lock.fill")
                                .labelStyle(.titleAndIcon)
                        }
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    Text(g.name)
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("القروب"))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("نافس أخوياك على الخطوات"))
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
            }
            Spacer()
            if !boardTab && friends.selectedGroup != nil && friends.consented {
                HStack(spacing: 8) {
                    circleButton("plus") { sheet = .join }
                    if let g = friends.selectedGroup {
                        groupMenu(g)
                    }
                }
            }
        }
        .padding(.top, 10)
    }

    /// ⋯ القروب: تحدي جديد، أبطال التحديات، الإعدادات
    private func groupMenu(_ g: CloudGroup) -> some View {
        Menu {
            if friends.canManage(g) && g.challenge == nil {
                Button {
                    sheet = .challenge(g)
                } label: {
                    Label(L("سوّ تحدي للقروب"), systemImage: "bolt.fill")
                }
            }
            Button {
                sheet = .history(g)
            } label: {
                Label(L("أبطال تحديات القروب"), systemImage: "trophy.fill")
            }
            Button {
                sheet = .settings(g)
            } label: {
                Label(L("إعدادات القروب"), systemImage: "gearshape.fill")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.cyan)
                .frame(width: 40, height: 40)
                .background(Palette.cyan.opacity(0.12), in: Circle())
                .overlay(Circle().strokeBorder(Palette.cyan.opacity(0.35), lineWidth: 1))
        }
    }

    /// سجل الأبطال 🏆 (زر صغير فوق)
    private func trophyButton(action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: "trophy.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.gold)
                .frame(width: 40, height: 40)
                .background(Palette.gold.opacity(0.12), in: Circle())
                .overlay(Circle().strokeBorder(Palette.gold.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("سجل الأبطال"))
    }

    private func circleButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.cyan)
                .frame(width: 40, height: 40)
                .background(Palette.cyan.opacity(0.12), in: Circle())
                .overlay(Circle().strokeBorder(Palette.cyan.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var groupSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(friends.groups) { g in
                    let on = g.code == friends.selectedGroup?.code
                    Button {
                        Haptics.tap()
                        withAnimation(.easeOut(duration: 0.2)) { friends.selectedCode = g.code }
                    } label: {
                        HStack(spacing: 5) {
                            if friends.isOwner(g) {
                                Image(systemName: "crown.fill").font(.system(size: 10))
                            }
                            Text(g.name).lineLimit(1)
                            if friends.canManage(g) && !g.pendingRequests.isEmpty {
                                Circle().fill(Palette.pink).frame(width: 7, height: 7)
                            }
                        }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(on ? Palette.cyan : Palette.text2)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background((on ? Palette.cyan.opacity(0.14) : Color.white.opacity(0.05)), in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Palette.cyan.opacity(0.6) : Color.white.opacity(0.1), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - بدون قروب

    private var joinHero: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                .shadow(color: Palette.cyan.opacity(0.5), radius: 12)
                .padding(.top, 4)
            Text(L("ادخل قروب أخوياك"))
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L("اطلب الكود من مالك القروب وحطه هنا"))
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.text2)
            CodeEntry(code: $codeInput)
            HStack(spacing: 8) {
                Button {
                    hideKeyboard()
                    Task {
                        if await friends.joinGroup(code: codeInput) { codeInput = "" }
                    }
                } label: {
                    Text(L("ادخل"))
                }
                .buttonStyle(NeonButtonStyle())
                Button {
                    if let s = UIPasteboard.general.string { codeInput = FriendStore.cleanCode(s) }
                } label: {
                    Label(L("لصق"), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
            }
            .disabled(!friends.hasName || friends.busy)
            if !friends.hasName {
                Text(L("اكتب اسمك فوق أول"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .glassCard(tint: Palette.cyan)
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("كيف تشتغل؟"))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            step(1, L("خويك يرسل لك كود القروب"))
            step(2, L("تدخل وتشوف ترتيب اليوم والتحديات"))
            step(3, L("اللي يمشي أكثر ياخذ التاج 👑"))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(spacing: 10) {
            Text(Fmt.num(n))
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.cyan)
                .frame(width: 22, height: 22)
                .background(Palette.cyan.opacity(0.12), in: Circle())
            Text(t)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
        }
    }

    /// إنشاء قروب: صغير ومقفل (للمشترك)
    private var createTeaser: some View {
        Button {
            sheet = plus.paidActive ? .create : .plus
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: 0x3A2600))
                    .frame(width: 36, height: 36)
                    .background(LinearGradient(colors: [Palette.goldLight, Palette.goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("أنشئ قروبك الخاص"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("لين ٥٠ شخص، وتحديات تسويها بنفسك"))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                Spacer()
                Text(plus.paidActive ? L("أنشئ") : L("بلس 🔒"))
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x3A2600))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Palette.gold, in: Capsule())
            }
            .padding(12)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Palette.gold.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }
        .buttonStyle(.plain)
        .disabled(!friends.hasName)
    }

    private func pendingCard(_ p: PendingGroup) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "hourglass")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Palette.gold)
                .frame(width: 38, height: 38)
                .background(Palette.gold.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(L("طلبت تدخل «%1$@»", "\(p.name)"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(L("انتظر لين المالك يقبلك"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            Spacer()
            Button(L("إلغاء")) {
                Task { await friends.cancelRequest(p) }
            }
            .buttonStyle(SoftButtonStyle(color: Palette.pink))
        }
        .padding(14)
        .glassCard(radius: 18, tint: Palette.gold)
    }

    // MARK: - طلبات الدخول

    private func requestsCard(_ g: CloudGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L("طلبات دخول"), systemImage: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(Fmt.num(g.pendingRequests.count))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Palette.pink, in: Capsule())
            }
            ForEach(g.pendingRequests) { r in
                HStack(spacing: 10) {
                    MemberAvatar(name: r.name, level: r.level, plus: r.plus ?? false, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L("%1$@ · مستوى %2$@", "\(Rank.of(level: r.level).title)", "\(Fmt.num(r.level))"))
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                    Spacer()
                    Button {
                        Task { await friends.respond(r, in: g, accept: false) }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.pink)
                            .frame(width: 36, height: 36)
                            .background(Palette.pink.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Button {
                        Task { await friends.respond(r, in: g, accept: true) }
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.bgTop)
                            .frame(width: 36, height: 36)
                            .background(Palette.green, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .glassCard(tint: Palette.pink)
    }

    // MARK: - التحدي

    @ViewBuilder
    private func challengeSection(_ g: CloudGroup) -> some View {
        if let c = g.challenge {
            ChallengeCard(group: g, challenge: c, onNew: { sheet = .challenge(g) })
        } else if friends.canManage(g) {
            Button {
                sheet = .challenge(g)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(LinearGradient(colors: [Palette.violet, Palette.pink], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("سوّ تحدي للقروب"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L("خطوات، طوابق، مسافة، أو أيام الهدف"))
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.text3)
                }
                .padding(14)
                .glassCard(tint: Palette.pink)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - ترتيب اليوم

    private struct Row: Identifiable {
        let member: GroupMember
        let name: String
        let level: Int
        let plus: Bool
        let total: Int
        let days: [Int]
        let isMe: Bool
        let current: Bool
        var id: String { member.id }
    }

    private var todayIndex: Int {
        let cal = AppCalendar.local
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? AppCalendar.startOfToday()
        let n = cal.dateComponents([.day], from: start, to: AppCalendar.startOfToday()).day ?? 0
        return min(max(n, 0), 6)
    }

    private func rows(for g: CloudGroup) -> [Row] {
        let week = FriendStore.weekKey
        let myDays = health.week(offset: 0).map { $0.isFuture ? 0 : $0.steps }
        let t = todayIndex
        return g.members.map { m in
            let me = friends.isMe(m)
            let current = me || m.week == week
            let days = me ? myDays : (current ? m.days : Array(repeating: 0, count: 7))
            return Row(member: m,
                       name: me ? friends.trimmedName : (community.isBlocked(m.id) ? L("مستخدم محظور") : m.name),
                       level: me ? health.progress.level.level : m.level,
                       plus: me ? plus.paidActive : m.isPlus,
                       total: t < days.count ? days[t] : 0,
                       days: days,
                       isMe: me,
                       current: current)
        }
        .sorted { $0.total > $1.total }
    }

    private func rankingCard(_ g: CloudGroup) -> some View {
        let list = rows(for: g)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L("ترتيب اليوم"))
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(L("اضغط على أي واحد تشوف أسبوعه"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
            .padding(.bottom, 4)

            ForEach(Array(list.enumerated()), id: \.element.id) { i, r in
                rankRow(r, place: i + 1, king: i == 0 && list.count > 1 && r.total > 0, role: r.member.role)
                if i < list.count - 1 {
                    Divider().overlay(Color.white.opacity(0.06))
                }
            }

            if list.count == 1 {
                Text(L("باقي ما دخل أحد. أرسل الكود لأخوياك من زر ⋯ فوق"))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .padding(.top, 6)
            }

            Text(syncText)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text3)
                .padding(.top, 8)
        }
        .padding(16)
        .glassCard()
    }

    private func rankRow(_ r: Row, place: Int, king: Bool, role: String?) -> some View {
        HStack(spacing: 12) {
            Text(Fmt.num(place))
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(place == 1 ? Palette.gold : Palette.text3)
                .frame(width: 18)
            MemberAvatar(name: r.name, level: r.level, plus: r.plus, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(r.isMe ? L("%1$@ (أنت)", "\(r.name)") : r.name)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(r.isMe ? Palette.cyan : .white)
                        .lineLimit(1)
                    if king {
                        Text("👑").font(.system(size: 13))
                    }
                    if let n = r.isMe ? CommunityStore.shared.pioneer : r.member.pioneer {
                        PioneerTag(number: n)
                            .onTapGesture {
                                Haptics.tap()
                                pioneerOpen = PioneerOpen(number: n, name: r.name, isMe: r.isMe)
                            }
                    }
                    StreakBadge(days: r.isMe ? StreakStore.shared.current : (r.member.streak ?? 0))
                    if role == "owner" {
                        tag(L("المالك"), Palette.gold)
                    } else if role == "admin" {
                        tag(L("مشرف"), Palette.cyan)
                    }
                }
                Text(L("%1$@ · مستوى %2$@", "\(Rank.of(level: r.level).title)", "\(Fmt.num(r.level))"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
                if !r.isMe && !(r.member.hidden ?? false) && r.member.updated > 0 {
                    Text(lastSeen(r.member.updatedAt))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Date().timeIntervalSince(r.member.updatedAt) < 3 * 3600 ? Palette.green.opacity(0.85) : Palette.orange.opacity(0.85))
                }
            }
            Spacer(minLength: 4)
            Text(Fmt.num(r.total))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(r.isMe ? Palette.cyan : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, r.isMe ? 8 : 0)
        .background(r.isMe ? Palette.cyan.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, r.isMe ? -8 : 0)
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.tap()
            weekMember = WeekSheet(id: r.id, name: r.name, level: r.level, plus: r.plus, days: r.days,
                                   member: r.isMe ? nil : r.member, group: friends.selectedGroup)
        }
    }

    /// «آخر تحديث قبل ٥ د»
    private func lastSeen(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 120 { return L("● متصل الحين") }
        return L("آخر تحديث %1$@", "\(Self.relative.localizedString(for: d, relativeTo: Date()))")
    }

    private func tag(_ t: String, _ c: Color) -> some View {
        Text(t)
            .font(.system(size: 9, weight: .heavy, design: .rounded))
            .foregroundStyle(c)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(c.opacity(0.14), in: Capsule())
    }

    private var syncText: String {
        guard let last = friends.lastSync else { return L("يتحدث كل دقيقة") }
        return L("يتحدث كل دقيقة · آخر تحديث %1$@", "\(Self.relative.localizedString(for: last, relativeTo: Date()))")
    }

    private func nudgeAction(_ m: WeekSheet) -> (() -> Void)? {
        guard let mem = m.member, let g = m.group else { return nil }
        let store = friends
        return { Task { await store.nudge(mem, in: g) } }
    }

    // MARK: - البروفايل

    private var profileEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("عرّف بنفسك"))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            NameEditor()
            Text(L("تقدر تغيّره بعدين من الإعدادات"))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            if editingProfile && friends.hasName {
                Button(L("تم")) {
                    hideKeyboard()
                    editingProfile = false
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
            }
        }
        .padding(16)
        .glassCard()
    }

    /// موافقة على المشاركة (قبل أي إرسال للسيرفر)
    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("قبل ما تدخل القروب"), systemImage: "hand.raised.fill")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(L("عشان تتنافس مع أخوياك، خطوتك يرسل لسيرفر القروبات:"))
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.text2)
            consentRow("person.fill", L("اسمك ومستواك"))
            consentRow("figure.walk", L("مجموع خطواتك وطوابقك ومسافتك لكل يوم"))
            Text(L("ما يشوفها إلا أعضاء قروباتك. وما ينرسل أي شي ثاني من «صحتي»، ولا موقعك ولا رقمك ولا إيميلك. وتقدر تحذف حسابك وبياناتك أي وقت من الإعدادات."))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    friends.consented = true
                    Task { await friends.sync(force: true) }
                } label: {
                    Label(L("أوافق"), systemImage: "checkmark")
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                Link(destination: AppLinks.privacy) {
                    Text(L("سياسة الخصوصية"))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                        .underline()
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: Palette.cyan)
    }

    private func consentRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.cyan)
                .frame(width: 20)
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.8))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 18, tint: Palette.orange)
    }

    @ViewBuilder
    private var toastView: some View {
        if let t = friends.toast {
            ToastBubble(text: t) { friends.toast = nil }
        }
    }
}

struct ToastBubble: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Palette.card.opacity(0.95), in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.cyan.opacity(0.5), lineWidth: 1))
            .shadow(color: Palette.cyan.opacity(0.3), radius: 10)
            .padding(.top, 8)
            .padding(.horizontal, 20)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onTapGesture(perform: dismiss)
            .task(id: text) {
                try? await Task.sleep(nanoseconds: 3_200_000_000)
                dismiss()
            }
    }
}

// MARK: - خانات الكود

struct CodeEntry: View {
    @Binding var code: String
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: Binding(get: { code }, set: { code = FriendStore.cleanCode($0) }))
                .focused($focused)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .opacity(0.02)
            HStack(spacing: 6) {
                ForEach(0..<8, id: \.self) { i in
                    let chars = Array(code)
                    let has = i < chars.count
                    Text(has ? String(chars[i]) : "•")
                        .font(.system(size: 20, weight: .heavy, design: .monospaced))
                        .foregroundStyle(has ? Palette.cyan : Color.white.opacity(0.2))
                        .frame(maxWidth: 40, minHeight: 48)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(focused && i == min(chars.count, 7) ? Palette.cyan : Color.white.opacity(0.12), lineWidth: 1))
                }
            }
            .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .environment(\.layoutDirection, .leftToRight)
    }
}

extension FriendStore {
    static func cleanCode(_ s: String) -> String {
        String(s.uppercased().filter { ($0.isLetter || $0.isNumber) && $0.isASCII }.suffix(8))
    }
}

// MARK: - صفحة الدخول والإنشاء (تطلع من تحت)

struct GroupSheet: View {
    @EnvironmentObject var friends: FriendStore
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.dismiss) private var dismiss
    let openPlus: () -> Void

    @State private var tab: Int
    @State private var code = ""
    @State private var name = ""
    @State private var isPrivate = false

    init(startOnCreate: Bool, openPlus: @escaping () -> Void) {
        _tab = State(initialValue: startOnCreate ? 1 : 0)
        self.openPlus = openPlus
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L("قروب جديد"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.top, 22)

                    Picker("", selection: $tab) {
                        Text(L("ادخل بكود")).tag(0)
                        Text(L("أنشئ قروب 👑")).tag(1)
                    }
                    .pickerStyle(.segmented)

                    if tab == 0 { joinTab } else { createTab }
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

    private var joinTab: some View {
        VStack(spacing: 14) {
            Text(L("اطلب الكود من مالك القروب"))
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.text2)
            CodeEntry(code: $code)
            HStack(spacing: 8) {
                Button {
                    hideKeyboard()
                    Task {
                        if await friends.joinGroup(code: code) { dismiss() }
                    }
                } label: {
                    Text(L("ادخل القروب"))
                }
                .buttonStyle(NeonButtonStyle())
                Button {
                    if let s = UIPasteboard.general.string { code = FriendStore.cleanCode(s) }
                } label: {
                    Text(L("لصق"))
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
            }
            .disabled(friends.busy)
            if friends.busy { ProgressView().tint(.white) }
        }
    }

    @ViewBuilder
    private var createTab: some View {
        if !plus.paidActive {
            VStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Palette.goldLight, Palette.goldDeep], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Palette.gold.opacity(0.6), radius: 12)
                Text(L("إنشاء القروبات لمشتركين خطوتك بلس"))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("تنشئ لين ٣ قروبات، وكل قروب لين ٥٠ شخص، وتسوي تحديات. وأخوياك يدخلون مجاناً."))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .multilineTextAlignment(.center)
                Button {
                    openPlus()
                } label: {
                    Label(L("شوف خطوتك بلس"), systemImage: "crown.fill")
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .glassCard(tint: Palette.gold)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                InputField(title: L("اسم القروب"), text: $name, placeholder: L("مثلا: قروب الاستراحة"))
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("مين يقدر يدخل؟"))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Picker("", selection: $isPrivate) {
                        Text(L("عام: بالكود على طول")).tag(false)
                        Text(L("خاص: أوافق أنا")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(isPrivate ? L("أي أحد يحط الكود يوصلك طلب، وتقبله أو ترفضه.")
                                   : L("أي أحد عنده الكود يدخل على طول."))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                counter
                Button {
                    hideKeyboard()
                    Task {
                        if await friends.createGroup(named: name, isPrivate: isPrivate) { dismiss() }
                    }
                } label: {
                    Label(L("أنشئ القروب"), systemImage: "plus.circle.fill")
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
                .disabled(friends.busy || friends.ownedCount >= PlusStore.maxGroups)
                if friends.busy { ProgressView().tint(.white).frame(maxWidth: .infinity) }
            }
        }
    }

    private var counter: some View {
        let n = friends.ownedCount
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("قروباتك"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(L("%1$@ من %2$@", "\(Fmt.num(n))", "\(Fmt.num(PlusStore.maxGroups))"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            HStack(spacing: 6) {
                ForEach(0..<PlusStore.maxGroups, id: \.self) { i in
                    Capsule()
                        .fill(i < n ? AnyShapeStyle(LinearGradient(colors: [Palette.goldLight, Palette.goldDeep], startPoint: .leading, endPoint: .trailing))
                                    : AnyShapeStyle(Color.white.opacity(0.08)))
                        .frame(height: 8)
                }
            }
            if n >= PlusStore.maxGroups {
                Text(L("وصلت الحد. احذف قروب عشان تنشئ واحد جديد."))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
        }
        .padding(14)
        .background(Palette.gold.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.gold.opacity(0.3), lineWidth: 1))
    }
}

// MARK: - أسبوع الشخص (لما تضغط عليه)

struct MemberWeekView: View {
    let name: String
    let level: Int
    let plus: Bool
    let days: [Int]
    var onNudge: (() -> Void)? = nil
    var memberID: String? = nil
    var groupCode: String? = nil
    @State private var nudged = false
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        let dates = health.week(offset: 0)
        let top = max(days.max() ?? 0, settings.goal, 1)
        ZStack {
            AppBackground()
            VStack(spacing: 12) {
                MemberAvatar(name: name, level: level, plus: plus, size: 64)
                    .padding(.top, 30)
                Text(name)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L("%1$@ · مستوى %2$@ · الأسبوع %3$@ خطوة", "\(Rank.of(level: level).title)", "\(Fmt.num(level))", "\(Fmt.num(days.reduce(0, +)))"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)

                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        let v = i < days.count ? days[i] : 0
                        let future = i < dates.count ? dates[i].isFuture : false
                        let colors = BadgeTier.highest(for: v)?.colors ?? [Palette.cyan, Palette.blue]
                        VStack(spacing: 6) {
                            Text(future ? "–" : Fmt.thousands(v))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Capsule()
                                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                                .frame(height: max(6, 120 * CGFloat(v) / CGFloat(top)))
                            Text(i < dates.count ? Fmt.weekday(dates[i].date) : "")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(Palette.text2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity)
                        .opacity(future ? 0.3 : 1)
                    }
                }
                .frame(height: 170, alignment: .bottom)
                .padding(16)
                .glassCard()

                if let onNudge {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let left = memberID.flatMap { NudgeClock.remaining($0, now: ctx.date) }
                        VStack(spacing: 6) {
                            if let left {
                                Label(L("تقدر تنكزه مرة ثانية بعد %1$@", "\(NudgeClock.text(left))"), systemImage: "hourglass")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.orange)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Palette.orange.opacity(0.1), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Palette.orange.opacity(0.35), lineWidth: 1))
                            } else {
                                Button {
                                    Haptics.success()
                                    nudged = true
                                    onNudge()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { nudged = false }
                                } label: {
                                    Label(nudged ? L("جاري الإرسال…") : L("خله يمشي 👊"), systemImage: "figure.walk.motion")
                                }
                                .buttonStyle(NeonButtonStyle(colors: [Palette.orange, Palette.pink]))
                                .disabled(nudged)
                            }
                            Text(PlusStore.shared.paidActive ? L("يوصله تنبيه: «قم امشِ» · مرة كل ٦ ساعات") : L("لمشتركين خطوتك بلس 👑"))
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Palette.text3)
                        }
                    }
                }

                if let memberID {
                    ReportBlockBar(id: memberID, name: name, group: groupCode)
                        .padding(.top, 6)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .screenWidth()
        }
    }
}
