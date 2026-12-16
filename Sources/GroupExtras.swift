// خطوتك — © 0xF8D
//
// مميزات بلس في القروب:
// - «تعداك فلان»: تنبيه لو أحد سبقك اليوم أو في التحدي
// - «خله يمشي»: نكزة توصل للشخص «قم امشِ 👊»
// - ويدجت القروب: ترتيبك وكم باقي لك على اللي قدامك
// - سجل الأبطال: التحديات اللي خلصت ومين فاز

import Foundation
import UserNotifications
import WidgetKit

struct Nudge: Codable {
    let id: Int
    let from: String
    let group: String
}

struct HistoryItem: Codable, Identifiable, Equatable {
    let id: Int
    let metric: String
    let kind: String
    let target: Int
    let start: String
    let end: String
    let winner: String?
    let winnerName: String?
    let winnerLevel: Int?
    let winnerPlus: Bool?
    let total: Int?
}

extension FriendStore {
    static var nudgesSupported = true
    private static let memoryKey = "rankMemory2"
    private static let notifiedKey = "overtakeNotified"

    // MARK: تنبيه أكيد (محلي)

    static func notify(_ title: String, _ body: String, id: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        c.threadIdentifier = "darbak.group"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    // MARK: بعد كل تحديث للقروبات

    func afterRefresh(_ list: [CloudGroup]) {
        let plus = PlusStore.shared.paidActive
        writeWidget(list, plus: plus)
        notifyRequests(list)
        guard plus else { return }

        let d = UserDefaults.standard
        var memory = (d.dictionary(forKey: Self.memoryKey) as? [String: [String: Int]]) ?? [:]
        var notified = (d.dictionary(forKey: Self.notifiedKey) as? [String: Double]) ?? [:]
        let now = Date().timeIntervalSince1970

        for g in list where g.members.count > 1 {
            // ترتيب اليوم
            let today = todayTotals(g)
            check(g, scope: "d", totals: today, title: L("تعداك \u{2068}%@\u{2069} اليوم 🏃"),
                  memory: &memory, notified: &notified, now: now)
            // التحدي الشغال
            if let c = g.challenge, !c.ended {
                var totals: [String: Int] = [:]
                for s in c.standings { totals[s.id.lowercased()] = s.total }
                check(g, scope: "c\(c.id)", totals: totals, title: L("تعداك \u{2068}%@\u{2069} في التحدي ⚡"),
                      memory: &memory, notified: &notified, now: now)
            }
        }
        d.set(memory, forKey: Self.memoryKey)
        d.set(notified, forKey: Self.notifiedKey)
    }

    /// خطوات اليوم لكل عضو (أنت من جوالك مباشرة)
    private func todayTotals(_ g: CloudGroup) -> [String: Int] {
        let cal = AppCalendar.local
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? AppCalendar.startOfToday()
        let idx = min(max(cal.dateComponents([.day], from: start, to: AppCalendar.startOfToday()).day ?? 0, 0), 6)
        let week = Self.weekKey
        var out: [String: Int] = [:]
        for m in g.members {
            if isMe(m) {
                out[m.id.lowercased()] = HealthStore.shared.todaySteps
            } else {
                out[m.id.lowercased()] = (m.week == week && idx < m.days.count) ? m.days[idx] : 0
            }
        }
        return out
    }

    /// يقارن مين كان وراك وصار قدامك
    private func check(_ g: CloudGroup, scope: String, totals: [String: Int], title: String,
                       memory: inout [String: [String: Int]], notified: inout [String: Double], now: Double) {
        let key = "\(g.code)-\(scope)"
        let me = myID
        guard let mine = totals[me] else { return }
        let before = memory[key]
        memory[key] = totals
        guard let before, let mineBefore = before[me] else { return }
        // اللي كانوا وراك أو معك، والحين قدامك
        let passed = g.members.filter { m in
            let id = m.id.lowercased()
            guard id != me, let then = before[id], let now = totals[id] else { return false }
            return then <= mineBefore && now > mine && now > 0
        }
        guard let who = passed.first else { return }
        // تنبيه وحد كل ٢٠ دقيقة لكل قروب
        if let last = notified[key], now - last < 20 * 60 { return }
        notified[key] = now
        // السيرفر يرسل «تعداك» بنفسه
        if PushManager.shared.serverActive { return }
        let name = passed.count > 1 ? L("%1$@ و%2$@ غيره", "\(who.name)", "\(Fmt.num(passed.count - 1))") : who.name
        Self.notify(String(format: title, name), L("في «%1$@». قم امشِ ورجّع مركزك 💪", "\(g.name)"), id: "overtake-\(key)-\(Int(now))")
    }

    // MARK: الويدجت

    private func writeWidget(_ list: [CloudGroup], plus: Bool) {
        guard let g = list.first(where: { $0.code == selectedCode }) ?? list.first else {
            GroupSnapshot(plus: plus, groupName: "", myRank: 0, count: 0, mySteps: 0, aheadName: nil, gap: 0,
                          behindName: nil, behindGap: 0, updated: Date()).save()
            WatchSync.shared.setGroup(name: "", ranks: [])
            return
        }
        let totals = todayTotals(g)
        let ranked = g.members
            .map { m in (name: isMe(m) ? trimmedName : m.name, id: m.id.lowercased(), total: totals[m.id.lowercased()] ?? 0) }
            .sorted { $0.total > $1.total }
        let idx = ranked.firstIndex { $0.id == myID } ?? 0
        let mine = ranked.indices.contains(idx) ? ranked[idx].total : 0
        let ahead = idx > 0 ? ranked[idx - 1] : nil
        let behind = idx + 1 < ranked.count ? ranked[idx + 1] : nil
        let snap = GroupSnapshot(plus: plus, groupName: g.name, myRank: idx + 1, count: ranked.count, mySteps: mine,
                                 aheadName: ahead?.name, gap: max((ahead?.total ?? mine) - mine + 1, 0),
                                 behindName: behind?.name, behindGap: max(mine - (behind?.total ?? mine), 0),
                                 updated: Date())
        WatchSync.shared.setGroup(name: g.name, ranks: ranked.prefix(10).enumerated().map { i, r in
            WatchRankItem(name: r.name, steps: r.total, me: r.id == myID, rank: i + 1)
        })
        let old = GroupSnapshot.load()
        snap.save()
        if old?.myRank != snap.myRank || old?.gap != snap.gap || old?.plus != snap.plus || old?.groupName != snap.groupName {
            WidgetCenter.shared.reloadTimelines(ofKind: "DarbakGroup")
        }
    }

    // MARK: طلبات الدخول (للمالك والمشرف)

    private static let seenRequestsKey = "seenJoinRequests"

    /// أحد طلب يدخل قروبك الخاص: نرسل إشعار (مرة وحدة لكل طلب)
    func notifyRequests(_ list: [CloudGroup]) {
        let d = UserDefaults.standard
        let current = Set(list.filter { canManage($0) }.flatMap { g in g.pendingRequests.map { "\(g.code):\($0.id.lowercased())" } })
        guard let saved = d.stringArray(forKey: Self.seenRequestsKey) else {
            d.set(Array(current), forKey: Self.seenRequestsKey)
            return
        }
        let seen = Set(saved)
        for g in list where canManage(g) {
            for r in g.pendingRequests where !seen.contains("\(g.code):\(r.id.lowercased())") && !PushManager.shared.serverActive {
                Self.notify(L("🙋 %1$@ يبي يدخل «%2$@»", "\(r.name)", "\(g.name)"),
                            L("افتح القروب واقبله أو ارفضه"),
                            id: "request-\(g.code)-\(r.id)")
            }
        }
        // نحفظ الطلبات الحالية بس (اللي انقبلت أو انرفضت تنشال)
        if current != seen { d.set(Array(current), forKey: Self.seenRequestsKey) }
    }

    // MARK: خله يمشي

    func nudge(_ m: GroupMember, in g: CloudGroup) async {
        guard PlusStore.shared.paidActive else {
            await show(L("«خله يمشي» لمشتركين خطوتك بلس 👑"))
            return
        }
        let ok = await run {
            let params = self.auth().merging(["p_code": g.code, "p_member": m.id]) { _, n in n }
            _ = try await self.callV2("darbak_nudge", params)
            return L("وصلت «قم امشِ» لـ%1$@ 👊", "\(m.name)")
        }
        if ok { NudgeClock.mark(m.id) }
    }

    /// النكزات اللي وصلتك
    func checkNudges() async {
        guard Self.nudgesSupported else { return }
        do {
            let data = try await Cloud.call("darbak_my_nudges", auth())
            let list = (try? JSONDecoder().decode([Nudge].self, from: data)) ?? []
            for n in list where !PushManager.shared.serverActive {
                Self.notify(L("👊 %1$@ يقول: قم امشِ!", "\(n.from)"), L("من «%1$@». يلا حرّك رجولك 🚶", "\(n.group)"), id: "nudge-\(n.id)")
            }
            if let last = list.last {
                await MainActor.run { self.toast = L("👊 %1$@ يقول: قم امشِ!", "\(last.from)") }
            }
        } catch let e as Cloud.Failure where e.code.contains("Could not find the function") {
            Self.nudgesSupported = false
        } catch {}
    }

    // MARK: سجل الأبطال

    func history(for g: CloudGroup) async -> [HistoryItem]? {
        do {
            let data = try await callV2("darbak_group_history", auth().merging(["p_code": g.code]) { _, n in n })
            return try JSONDecoder().decode([HistoryItem].self, from: data)
        } catch {
            await show(Cloud.message(for: error))
            return nil
        }
    }
}


// MARK: - تايمر «خله يمشي» (مرة كل ٦ ساعات لنفس الشخص)

enum NudgeClock {
    static let interval: TimeInterval = 6 * 3600
    private static let key = "nudgedAt"

    static func mark(_ id: String) {
        var m = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        let now = Date().timeIntervalSince1970
        m = m.filter { now - $0.value < interval }
        m[id.lowercased()] = now
        UserDefaults.standard.set(m, forKey: key)
    }

    /// كم باقي لين تقدر تنكزه مرة ثانية (nil = تقدر الحين)
    static func remaining(_ id: String, now: Date = Date()) -> TimeInterval? {
        let m = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        guard let t = m[id.lowercased()] else { return nil }
        let left = interval - (now.timeIntervalSince1970 - t)
        return left > 0 ? left : nil
    }

    static func text(_ s: TimeInterval) -> String {
        let n = Int(s)
        return String(format: "%d:%02d:%02d", n / 3600, (n % 3600) / 60, n % 60)
    }
}
