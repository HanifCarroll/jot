#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import JotCore
import SwiftUI

public struct HistoryListView: View {
    @Bindable var model: JotAppModel
    @State private var selectedRecord: CaptureRecord?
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
                            onOpen: { selectedRecord = record },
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
        .navigationDestination(item: $selectedRecord) { record in
            CaptureDetailView(model: model, initialRecord: record)
        }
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
    let onOpen: () -> Void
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
                        Text(formatHistoryDate(record.capture.createdAt))
                        Text("·")
                        Text(record.capture.device)
                        if let duration = record.capture.durationSeconds {
                            Text("·")
                            Text(formatHistoryDuration(duration))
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

                    if let preview = record.readableContent {
                        Text(preview)
                            .font(.subheadline)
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
                HistoryStatusBadge(state: record.effectiveState)

                if let taskCount = record.status?.thingsTasksAdded, taskCount > 0 {
                    Label("\(taskCount) \(taskCount == 1 ? "task" : "tasks")", systemImage: "checklist")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.blue.opacity(0.12), in: Capsule())
                        .foregroundStyle(.blue)
                }

                Spacer()

                if record.readableContent != nil {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                        Text("Transcript")
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                if record.effectiveState == .failed {
                    Button("Retry", action: onRetry)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            if record.effectiveState == .failed, let error = record.status?.error, !error.isEmpty {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive, action: onDelete)
        }
        .contextMenu {
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}

private struct CaptureDetailView: View {
    @Bindable var model: JotAppModel
    let initialRecord: CaptureRecord
    @State private var didCopy = false
    @State private var copyResetTask: Task<Void, Never>?
    @State private var copiedPromptTaskTitle: String?
    @State private var promptCopyResetTask: Task<Void, Never>?

    private var record: CaptureRecord {
        model.records.first(where: { $0.id == initialRecord.id }) ?? initialRecord
    }

    private var isPlaying: Bool {
        model.player.playingCaptureID == record.id && model.player.isPlaying
    }

    private var currentPlaybackTime: TimeInterval {
        model.player.playingCaptureID == record.id ? model.player.currentTime : 0
    }

    private var totalPlaybackDuration: TimeInterval {
        if model.player.playingCaptureID == record.id, model.player.duration > 0 {
            return model.player.duration
        }
        return record.capture.durationSeconds ?? 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: record.capture.kind == .voice ? "mic.fill" : "text.alignleft")
                            .font(.title3)
                            .foregroundStyle(record.capture.kind == .voice ? Color.red : Color.accentColor)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.displayTitle)
                                .font(.title3.weight(.semibold))

                            HStack(spacing: 8) {
                                Text(formatHistoryDate(record.capture.createdAt))
                                Text("·")
                                Text(record.capture.device)
                                if let duration = record.capture.durationSeconds {
                                    Text("·")
                                    Text(formatHistoryDuration(duration))
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 8) {
                        HistoryStatusBadge(state: record.effectiveState)

                        if let taskCount = record.status?.thingsTasksAdded, taskCount > 0 {
                            Label("\(taskCount) \(taskCount == 1 ? "task" : "tasks")", systemImage: "checklist")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.blue.opacity(0.12), in: Capsule())
                                .foregroundStyle(.blue)
                        }

                        Spacer()

                        if record.effectiveState == .failed {
                            Button("Retry") {
                                model.retryImport(for: record)
                            }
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

                if let prompt = record.capture.promptText,
                   !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Prompt")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(prompt)
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                }

                if record.capture.kind == .voice {
                    HStack(spacing: 12) {
                        Button {
                            model.togglePlayback(for: record)
                        } label: {
                            Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.largeTitle)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(isPlaying ? "Pause playback" : "Play recording")

                        VStack(alignment: .leading, spacing: 2) {
                            Text(isPlaying ? "Playing Audio" : "Audio Recording")
                                .font(.subheadline.weight(.medium))
                            Text("\(formatHistoryDuration(currentPlaybackTime)) / \(formatHistoryDuration(totalPlaybackDuration))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                }

                if !record.createdTasks.isEmpty || (record.status?.thingsTasksAdded ?? 0) > 0 {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Tasks Added to Things", systemImage: "checklist")
                            .font(.headline)

                        if !record.createdTasks.isEmpty {
                            ForEach(record.createdTasks) { task in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "circle")
                                            .font(.caption)
                                            .foregroundStyle(.blue)
                                            .padding(.top, 3)

                                        Text(task.title)
                                            .font(.subheadline.weight(.medium))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .textSelection(.enabled)
                                    }

                                    if let neonPrompt = task.neonPrompt,
                                       !neonPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text("Neon prompt")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(.secondary)
                                                Spacer()
                                                Button {
                                                    copyNeonPrompt(neonPrompt, taskTitle: task.title)
                                                } label: {
                                                    Label(
                                                        copiedPromptTaskTitle == task.title ? "Copied" : "Copy",
                                                        systemImage: copiedPromptTaskTitle == task.title ? "checkmark" : "doc.on.doc"
                                                    )
                                                    .font(.caption2)
                                                }
                                                .buttonStyle(.borderless)
                                            }

                                            Text(neonPrompt)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .textSelection(.enabled)
                                        }
                                        .padding(8)
                                        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                                        .padding(.leading, 20)
                                    }
                                }
                            }
                        } else if let count = record.status?.thingsTasksAdded, count > 0 {
                            Text("\(count) \(count == 1 ? "task" : "tasks") added to Things.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(record.capture.kind == .voice ? "Transcript" : "Note")
                        .font(.headline)

                    if let content = record.readableContent {
                        Text(content)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    } else if record.effectiveState == .imported {
                        Text("No transcript was saved for this capture.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Transcript will appear here once this recording finishes importing.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding()
        }
        .navigationTitle(record.capture.kind == .voice ? "Voice Note" : "Text Note")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let content = record.readableContent {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        copyToClipboard(content)
                    } label: {
                        Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                    }
                }
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            promptCopyResetTask?.cancel()
        }
    }

    private func writePasteboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }

    private func copyToClipboard(_ text: String) {
        writePasteboard(text)
        didCopy = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            didCopy = false
        }
    }

    private func copyNeonPrompt(_ text: String, taskTitle: String) {
        writePasteboard(text)
        copiedPromptTaskTitle = taskTitle
        promptCopyResetTask?.cancel()
        promptCopyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            if copiedPromptTaskTitle == taskTitle {
                copiedPromptTaskTitle = nil
            }
        }
    }
}

private struct HistoryStatusBadge: View {
    let state: ImportState

    var body: some View {
        let (label, color): (String, Color) = switch state {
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
}

private func formatHistoryDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter.string(from: date)
}

private func formatHistoryDuration(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded(.down)))
    let mins = total / 60
    let secs = total % 60
    return String(format: "%d:%02d", mins, secs)
}
