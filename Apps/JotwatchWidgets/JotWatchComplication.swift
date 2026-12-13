import JotCore
import SwiftUI
import WidgetKit

struct WatchComplicationEntry: TimelineEntry, Sendable {
    let date: Date
}

struct WatchComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchComplicationEntry {
        WatchComplicationEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchComplicationEntry) -> Void) {
        completion(WatchComplicationEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchComplicationEntry>) -> Void) {
        completion(Timeline(entries: [WatchComplicationEntry(date: Date())], policy: .never))
    }
}

@main
struct JotWatchComplication: Widget {
    let kind = "JotWatchComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchComplicationProvider()) { _ in
            JotWatchComplicationView()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Record Jot")
        .description("Open Jot on Apple Watch and start recording immediately.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryCorner,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

private struct JotWatchComplicationView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular, .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "mic.fill")
                        .font(.title3.weight(.semibold))
                }
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    Image(systemName: "mic.fill")
                        .font(.title3)
                    VStack(alignment: .leading) {
                        Text("Jot")
                            .font(.headline)
                        Text("Record voice")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            case .accessoryInline:
                Label("Record Jot", systemImage: "mic.fill")
            default:
                Image(systemName: "mic.fill")
            }
        }
        .widgetURL(JotDeepLink.capture(mode: .voice, autoStart: true).url)
    }
}
