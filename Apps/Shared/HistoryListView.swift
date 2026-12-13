import JotCore
import SwiftUI

public struct HistoryListView: View {
    @Bindable var model: JotAppModel
    @State private var recordPendingDelete: CaptureRecord?

    public init(model: JotAppModel) {
        self.model = model
    }

    public var body: some View {
        Group {
            if model.records.isEmpty {
                ContentUnavailableView(
                    "No Captures Yet",
                    systemImage: "waveform",
                    description: Text("Voice recordings and text notes you capture appear here with their import status.")
                )
            } else {
                List {
                    ForEach(model.records) { record in
                        HistoryRow(
                            record: record,
                            isPlaying: model.player.playingCaptureID == record.id && model.player.isPlaying,
                            onTogglePlay: { model.togglePlayback(for: record) },
                            onRetry: { model.retryImport(for: record) },
                            onDelete: { recordPendingDelete = record }
                        )
                    }
                }
                .refreshable {
                    model.refresh()
                }
            }
        }
        .navigationTitle("History")
        .confirmationDialog(
            "Delete this capture?",
            isPresented: Binding(
                get: { recordPendingDelete != nil },
                set: { if !$0 { recordPendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = recordPendingDelete {
                    model.deleteCapture(target)
                }
                recordPendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                recordPendingDelete = nil
            }
        } message: {
            Text("This removes the capture metadata and any associated audio file from your container.")
        }
    }
}

private struct HistoryRow: View {
    let record: CaptureRecord
    let isPlaying: Bool
    let onTogglePlay: () -> Void
    let onRetry: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: record.capture.kind == .voice ? "mic.fill" : "text.alignleft")
                    .foregroundStyle(record.capture.kind == .voice ? Color.red : Color.accentColor)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 4) {
                    Text(record.displayTitle)
                        .font(.headline)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        Text(formatDate(record.capture.createdAt))
                        Text("·")
                        Text(record.capture.device)
                        if let duration = record.capture.durationSeconds {
                            Text("·")
                            Text(formatDuration(duration))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    if let prompt = record.capture.promptText {
                        Text("Prompt: \(prompt)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Spacer()

                if record.capture.kind == .voice {
                    Button(action: onTogglePlay) {
                        Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.borderless)
                    .help(isPlaying ? "Pause playback" : "Play recording")
                }
            }

            HStack(spacing: 8) {
                statusBadge

                if let taskCount = record.status?.thingsTasksAdded, taskCount > 0 {
                    Label("\(taskCount) \(taskCount == 1 ? "task" : "tasks")", systemImage: "checklist")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.blue.opacity(0.12), in: Capsule())
                        .foregroundStyle(.blue)
                }

                if let checkCount = record.status?.needsAudioCheckCount, checkCount > 0 {
                    Label("\(checkCount) audio check", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)
                }

                Spacer()

                if record.effectiveState == .failed {
                    Button("Retry", action: onRetry)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                }
            }

            if record.effectiveState == .failed, let error = record.status?.error, !error.isEmpty {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive, action: onDelete)
        }
        .contextMenu {
            Button("Delete", role: .destructive, action: onDelete)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        let (label, color): (String, Color) = switch record.effectiveState {
        case .pending: ("Pending", .secondary)
        case .importing: ("Importing", .blue)
        case .imported: ("Imported", .green)
        case .failed: ("Failed", .red)
        }

        Text(label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}
