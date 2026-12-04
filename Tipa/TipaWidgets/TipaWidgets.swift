import WidgetKit
import SwiftUI

struct GlanceEntry: TimelineEntry {
    let date: Date
    let model: GlanceModel
}

struct GlanceProvider: TimelineProvider {
    private static var sample: GlanceModel {
        let he = (Locale.preferredLanguages.first ?? "he").hasPrefix("he")
        let data = GlanceData(language: he ? "he" : "en", symbol: "₪", payday: 1, baseBudget: 4500, cycleBudget: 4500, reserved: 0,
                              cycleStart: BudgetEngine.cycle(containing: Date(), payday: 1).start, days: [], hideAmounts: false)
        var m = GlanceModel.make(data, at: Date())
        m.fill = 0.62
        return m
    }

    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: Date(), model: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        let data = GlanceStore.load()
        completion(GlanceEntry(date: Date(), model: data == nil && context.isPreview ? Self.sample : GlanceModel.make(data, at: Date())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let data = GlanceStore.load()
        let now = Date()
        let dates = GlanceModel.timelineDates(from: now)
        let entries = dates.map { GlanceEntry(date: $0, model: GlanceModel.make(data, at: $0)) }
        // The app reloads the timeline whenever the numbers change; this refresh only extends the midnight roll-overs.
        completion(Timeline(entries: entries, policy: .after(dates.last ?? now.addingTimeInterval(86_400))))
    }
}

struct LeftTodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            GlanceCircularView(model: entry.model).containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            GlanceRectangularView(model: entry.model).containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Text(entry.model.hasData ? "\(entry.model.title) \(entry.model.amount)" : entry.model.detail).privacySensitive()
        case .systemMedium:
            GlanceMediumView(model: entry.model, addURL: URL(string: "tipa://add"))
                .containerBackground(for: .widget) { GlancePalette.background }
        default:
            GlanceSmallView(model: entry.model)
                .containerBackground(for: .widget) { GlancePalette.background }
                .widgetURL(URL(string: "tipa://today"))
        }
    }
}

struct LeftTodayWidget: Widget {
    private static let hebrew = (Locale.preferredLanguages.first ?? "he").hasPrefix("he")

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LeftToday", provider: GlanceProvider()) { entry in
            LeftTodayWidgetView(entry: entry)
        }
        .configurationDisplayName(Self.hebrew ? "נשאר להיום" : "Left today")
        .description(Self.hebrew ? "כמה אפשר עוד להוציא היום, בלי לפתוח את האפליקציה." : "How much you can still spend today, without opening the app.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct TipaWidgetBundle: WidgetBundle {
    var body: some Widget { LeftTodayWidget() }
}
