import JotCore
import SwiftUI

struct WatchHistoryView: View {
    @Bindable var sender: WatchSyncSender

    var body: some View {
        Group {
            if sender.historyEntries.isEmpty {
                ContentUnavailableView(
                    "No History Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Past recordings and their transcripts sync from your iPhone.")
                )
            } else {
                List(sender.historyEntries) { entry in
                    NavigationLink(value: entry) {
                        WatchHistoryRow(entry: entry)
                    }
                }
            }
        }
        .navigationTitle("History")
        .navigationDestination(for: WatchHistoryEntry.self) { entry in
            WatchHistoryDetailView(entry: entry)
        }
        .onAppear {
            sender.requestHistorySyncFromPhone()
        }
    }
}

private struct WatchHistoryRow: View {
    let entry: WatchHistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: entry.kind == .voice ? "mic.fill" : "text.alignleft")
                    .font(.caption2)
                    .foregroundStyle(entry.kind == .voice ? Color.red : Color.accentColor)
                    .padding(.top, 2)

                Text(entry.title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: 5) {
                Text(formatWatchDate(entry.createdAt))
                if let duration = entry.durationSeconds {
                    Text("·")
                    Text(formatWatchDuration(duration))
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                WatchHistoryStatusBadge(state: entry.state)

                if let taskCount = entry.createdTasks?.count, taskCount > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "checklist")
                        Text("\(taskCount)")
                    }
                    .font(.caption2)
                    .foregroundStyle(.blue)
                }

                Spacer()

                if entry.transcript != nil {
                    Image(systemName: "doc.text")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct WatchHistoryDetailView: View {
    let entry: WatchHistoryEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(.headline)

                    HStack(spacing: 5) {
                        Text(formatWatchDate(entry.createdAt))
                        Text("·")
                        Text(entry.device)
                        if let duration = entry.durationSeconds {
                            Text("·")
                            Text(formatWatchDuration(duration))
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                    WatchHistoryStatusBadge(state: entry.state)
                        .padding(.top, 2)
                }

                if let prompt = entry.promptText,
                   !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Prompt")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(prompt)
                            .font(.caption2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                }

                if let tasks = entry.createdTasks, !tasks.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Tasks", systemImage: "checklist")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.blue)

                        ForEach(tasks) { task in
                            Text("• \(task.title)")
                                .font(.footnote)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.blue.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.kind == .voice ? "Transcript" : "Note")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    if let transcript = entry.transcript,
                       !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(transcript)
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if entry.state == .imported {
                        Text("No transcript saved.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Transcript will appear here after iPhone imports this recording.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .navigationTitle(entry.kind == .voice ? "Voice Note" : "Note")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct WatchHistoryStatusBadge: View {
    let state: ImportState

    var body: some View {
        let (label, color): (String, Color) = switch state {
        case .pending: ("Pending", .secondary)
        case .importing: ("Importing", .blue)
        case .imported: ("Imported", .green)
        case .failed: ("Failed", .red)
        }

        Text(label)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}

private func formatWatchDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter.string(from: date)
}

private func formatWatchDuration(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded(.down)))
    let mins = total / 60
    let secs = total % 60
    return String(format: "%d:%02d", mins, secs)
}
