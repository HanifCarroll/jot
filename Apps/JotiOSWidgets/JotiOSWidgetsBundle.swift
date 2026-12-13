import AppIntents
import JotCore
import SwiftUI
import WidgetKit

@main
struct JotiOSWidgetsBundle: WidgetBundle {
    var body: some Widget {
        JotLockScreenWidget()
        JotVoiceControlWidget()
        JotTextControlWidget()
    }
}

struct JotWidgetEntry: TimelineEntry, Sendable {
    let date: Date
}

struct JotWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> JotWidgetEntry {
        JotWidgetEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (JotWidgetEntry) -> Void) {
        completion(JotWidgetEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JotWidgetEntry>) -> Void) {
        let timeline = Timeline(entries: [JotWidgetEntry(date: Date())], policy: .never)
        completion(timeline)
    }
}

struct JotLockScreenWidget: Widget {
    let kind = "JotLockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: JotWidgetProvider()) { _ in
            JotLockScreenWidgetView()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Quick Jot")
        .description("Jump straight into recording a voice note or writing a thought.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
            .systemSmall
        ])
    }
}

private struct JotLockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "mic.fill")
                    .font(.title3.weight(.semibold))
            }
            .widgetURL(JotDeepLink.capture(mode: .voice, autoStart: true).url)

        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: "mic.fill")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Jot")
                        .font(.headline)
                    Text("Tap to record")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .widgetURL(JotDeepLink.capture(mode: .voice, autoStart: true).url)

        case .accessoryInline:
            Label("Record Jot", systemImage: "mic.fill")
                .widgetURL(JotDeepLink.capture(mode: .voice, autoStart: true).url)

        default:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "waveform.circle.fill")
                        .foregroundStyle(.red)
                    Text("Jot")
                        .font(.headline)
                }

                Spacer()

                HStack(spacing: 8) {
                    Link(destination: JotDeepLink.capture(mode: .voice, autoStart: true).url) {
                        Label("Voice", systemImage: "mic.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.red)
                    }

                    Link(destination: JotDeepLink.capture(mode: .text, autoStart: false).url) {
                        Label("Text", systemImage: "text.alignleft")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .padding(4)
        }
    }
}

struct JotVoiceControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "JotVoiceControlWidget") {
            ControlWidgetButton(action: RecordVoiceJotIntent()) {
                Label("Record Jot", systemImage: "mic.fill")
            }
        }
        .displayName("Record Voice Jot")
        .description("Start recording a voice journal entry immediately.")
    }
}

struct JotTextControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "JotTextControlWidget") {
            ControlWidgetButton(action: CaptureTextJotIntent()) {
                Label("Write Jot", systemImage: "text.alignleft")
            }
        }
        .displayName("Write Text Jot")
        .description("Open Jot ready to type a journal entry.")
    }
}
