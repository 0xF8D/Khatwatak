// خطوتك — © 0xF8D
//
// ويدجت السلسلة 🔥 لشاشة القفل (وصغير للشاشة الرئيسية).

import WidgetKit
import SwiftUI

struct StreakEntry: TimelineEntry {
    let date: Date
    let days: Int
    let reachedToday: Bool
}

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry { StreakEntry(date: Date(), days: 12, reachedToday: true) }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        let now = Date()
        var entries = [entry(at: now)]
        let cal = AppCalendar.local
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            entries.append(entry(at: midnight))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }

    private func entry(at date: Date) -> StreakEntry {
        guard let s = StreakSnapshot.load() else { return StreakEntry(date: date, days: 0, reachedToday: false) }
        let today = AppCalendar.local.startOfDay(for: date)
        return StreakEntry(date: date, days: s.days(at: date), reachedToday: s.day == today && s.reachedToday)
    }
}

struct StreakWidget: Widget {
    let kind = "DarbakStreak"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName(L("سلسلتك 🔥"))
        .description(L("كم يوم ورا بعض وصلت هدفك"))
        .supportedFamilies([.accessoryCircular, .accessoryInline, .accessoryRectangular, .systemSmall])
    }
}

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: StreakEntry

    private var background: some View {
        LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom)
            .overlay(Circle().fill(Palette.orange.opacity(0.3)).blur(radius: 40).offset(y: -30))
    }

    var body: some View {
        if #available(iOS 17.0, *) {
            content
                .environment(\.layoutDirection, AppLang.direction)
                .containerBackground(for: .widget) { background }
        } else if family != .systemSmall {
            content
                .environment(\.layoutDirection, AppLang.direction)
        } else {
            ZStack {
                background
                content.padding(12)
            }
            .environment(\.layoutDirection, AppLang.direction)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            Text("🔥 " + Fmt.streakDays(entry.days))
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(Fmt.num(entry.days))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.5)
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("🔥 " + Fmt.num(entry.days))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                Text(entry.reachedToday ? L("وصلت هدفك اليوم ✓") : Fmt.streakUnit(entry.days))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(spacing: 4) {
                Text("🔥").font(.system(size: 40))
                Text(Fmt.num(entry.days))
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(Fmt.streakUnit(entry.days))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
        }
    }
}
