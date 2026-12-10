// خطوتك — © 0xF8D
// كومبلكيشن الساعة: الخطوات ونسبة الهدف والسلسلة

import SwiftUI
import WidgetKit

struct WatchEntry: TimelineEntry {
    let date: Date
    let snap: WatchSnapshot
}

struct WatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchEntry { WatchEntry(date: Date(), snap: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (WatchEntry) -> Void) {
        completion(WatchEntry(date: Date(), snap: context.isPreview ? .placeholder : WatchSnapshot.load().current()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchEntry>) -> Void) {
        let now = Date()
        var entries = [WatchEntry(date: now, snap: WatchSnapshot.load().current(at: now))]
        // نص الليل: تتصفر
        if let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) {
            entries.append(WatchEntry(date: midnight, snap: WatchSnapshot.load().current(at: midnight)))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(20 * 60))))
    }
}

struct WatchComplicationView: View {
    @Environment(\.widgetFamily) var family
    let entry: WatchEntry

    var body: some View {
        let s = entry.snap
        let a = WTheme.accents(s.theme)
        switch family {
        case .accessoryCircular:
            Gauge(value: min(s.progress, 1)) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text(WFmt.thousands(s.steps))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircular)
            .tint(Gradient(colors: a))
            .widgetLabel { Text(WFmt.percent(s.progress)) }

        case .accessoryCorner:
            Text(WFmt.thousands(s.steps))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .widgetCurvesContent()
                .widgetLabel {
                    Gauge(value: min(s.progress, 1)) { Text("") }
                        .tint(Gradient(colors: a))
                }

        case .accessoryInline:
            if s.streak > 0 {
                Text("🔥\(WFmt.num(s.streak)) · \(WFmt.num(s.steps)) \(WL("خطوة"))")
            } else {
                Text("\(WFmt.num(s.steps)) \(WL("خطوة")) · \(WFmt.percent(s.progress))")
            }

        default:
            HStack(spacing: 8) {
                Gauge(value: min(s.progress, 1)) {
                    Text("")
                } currentValueLabel: {
                    Text(WFmt.percent(s.progress))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.5)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(a[0])
                VStack(alignment: .leading, spacing: 1) {
                    Text(WL("خطوتك"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(a[0])
                        .widgetAccentable()
                    Text(WFmt.num(s.steps))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(s.streak > 0 ? "🔥 \(WFmt.num(s.streak)) · \(WL("من %1$@", WFmt.num(s.goal)))"
                                      : WL("من %1$@", WFmt.num(s.goal)))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct KhatwatakComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KhatwatakWatchSteps", provider: WatchProvider()) { entry in
            WatchComplicationView(entry: entry)
                .environment(\.layoutDirection, WLang.direction)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(WL("خطوتك"))
        .description(WL("خطواتك ونسبة هدفك وسلسلتك"))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

@main
struct KhatwatakWatchWidgets: WidgetBundle {
    var body: some Widget {
        KhatwatakComplication()
    }
}
