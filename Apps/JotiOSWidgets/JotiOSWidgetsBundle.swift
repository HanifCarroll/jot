import ActivityKit
import AppIntents
import JotCore
import SwiftUI
import WidgetKit

struct JotiOSWidgetsIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [JotCoreIntentsPackage.self]
    }
}

@main
struct JotiOSWidgetsBundle: WidgetBundle {
    var body: some Widget {
        JotLockScreenWidget()
        JotRecordingLiveActivity()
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
        .description("Record a voice note directly from the Lock Screen or jump into text.")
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
                Button(intent: RecordVoiceJotIntent()) {
                    Image(systemName: "mic.fill")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .widgetURL(JotDeepLink.capture(mode: .voice, autoStart: true).url)

        case .accessoryRectangular:
            Button(intent: RecordVoiceJotIntent()) {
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
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
                    Button(intent: RecordVoiceJotIntent()) {
                        Label("Voice", systemImage: "mic.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)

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

struct JotRecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: JotRecordingAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                if let prompt = context.attributes.promptText, !prompt.isEmpty {
                    Text(prompt)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 12) {
                    Image(systemName: context.state.isPaused ? "pause.circle.fill" : "waveform.circle.fill")
                        .font(.title2)
                        .foregroundStyle(context.state.isPaused ? .orange : .red)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.isPaused ? "Paused" : "Recording Jot")
                            .font(.subheadline.weight(.semibold))

                        recordingTimerText(state: context.state)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(intent: DiscardJotRecordingIntent()) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .frame(width: 32, height: 32)
                            .background(.quaternary, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button(intent: TogglePauseJotRecordingIntent()) {
                        Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                            .font(.caption.weight(.bold))
                            .frame(width: 32, height: 32)
                            .background(.quaternary, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button(intent: StopVoiceJotIntent()) {
                        Image(systemName: "stop.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(Color.red, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.85))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(
                        context.state.isPaused ? "Paused" : "Recording",
                        systemImage: context.state.isPaused ? "pause.fill" : "mic.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(context.state.isPaused ? .orange : .red)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    recordingTimerText(state: context.state)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        Button(intent: DiscardJotRecordingIntent()) {
                            Label("Discard", systemImage: "xmark")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.bordered)

                        Button(intent: TogglePauseJotRecordingIntent()) {
                            Label(
                                context.state.isPaused ? "Resume" : "Pause",
                                systemImage: context.state.isPaused ? "play.fill" : "pause.fill"
                            )
                            .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.bordered)

                        Button(intent: StopVoiceJotIntent()) {
                            Label("Save", systemImage: "stop.fill")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "mic.fill")
                    .foregroundStyle(context.state.isPaused ? .orange : .red)
            } compactTrailing: {
                recordingTimerText(state: context.state)
                    .font(.caption2.monospacedDigit())
                    .frame(width: 44)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "mic.fill")
                    .foregroundStyle(context.state.isPaused ? .orange : .red)
            }
        }
    }

    @ViewBuilder
    private func recordingTimerText(state: JotRecordingAttributes.ContentState) -> some View {
        if state.isPaused {
            Text(Self.formatDuration(state.accumulatedSeconds))
        } else {
            Text(timerInterval: state.startedAt...Date.distantFuture, countsDown: false)
        }
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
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
        .description("Start recording a voice journal entry immediately from the Lock Screen.")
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
