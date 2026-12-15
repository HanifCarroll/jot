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
            if model.records.isEmpty && !model.hasCompletedInitialLoad {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Loading History…")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(JotTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(JotTheme.canvas.ignoresSafeArea())
            } else if model.records.isEmpty {
                ContentUnavailableView(
                    "No Captures Yet",
                    systemImage: "waveform",
                    description: Text("Voice recordings and text notes you capture appear here with their import status.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(JotTheme.canvas.ignoresSafeArea())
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
                        .listRowBackground(JotTheme.surface)
                        .listRowSeparatorTint(JotTheme.border)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(JotTheme.canvas.ignoresSafeArea())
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
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(record.capture.kind == .voice ? JotTheme.recordingSoft : JotTheme.accentSoft)
                        .frame(width: 28, height: 28)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(
                                    (record.capture.kind == .voice ? JotTheme.recording : JotTheme.accent).opacity(0.18),
                                    lineWidth: 0.75
                                )
                        )

                    Image(systemName: record.capture.kind == .voice ? "mic.fill" : "text.alignleft")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(record.capture.kind == .voice ? JotTheme.recording : JotTheme.accent)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(record.displayTitle)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(JotTheme.textPrimary)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        Text(formatHistoryDate(record.capture.createdAt))
                        Text("·")
                        Text(record.capture.device)
                        if let duration = record.capture.durationSeconds {
                            Text("·")
                            Text(formatHistoryDuration(duration))
                        }
                    }
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(JotTheme.textTertiary)

                    if let prompt = record.capture.promptText, !prompt.isEmpty {
                        Text("Prompt: \(prompt)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(JotTheme.textSecondary)
                            .lineLimit(2)
                    }

                    if let preview = record.readableContent {
                        Text(preview)
                            .font(.system(size: 13))
                            .foregroundStyle(JotTheme.textSecondary)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 8)

                if record.capture.kind == .voice {
                    Button(action: onTogglePlay) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isPlaying ? JotTheme.accent : JotTheme.textSecondary)
                            .frame(width: 30, height: 30)
                            .background(isPlaying ? JotTheme.accentSoft : JotTheme.surfaceSubtle, in: Circle())
                            .overlay(
                                Circle()
                                    .strokeBorder(isPlaying ? JotTheme.accentBorder : JotTheme.border, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.borderless)
                    .help(isPlaying ? "Pause playback" : "Play recording")
                }
            }

            HStack(spacing: 7) {
                JotStatusPill(state: record.effectiveState)

                if let taskCount = record.status?.thingsTasksAdded, taskCount > 0 {
                    JotMetaChip(
                        "\(taskCount) \(taskCount == 1 ? "task" : "tasks")",
                        systemImage: "checklist",
                        tint: JotTheme.accent
                    )
                }

                Spacer()

                if record.readableContent != nil {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.text")
                        Text("Transcript")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
                }

                if record.effectiveState == .failed {
                    Button("Retry", action: onRetry)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(JotTheme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(JotTheme.accentSoft, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(JotTheme.accentBorder, lineWidth: 0.75)
                        )
                        .buttonStyle(.borderless)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(JotTheme.textTertiary)
            }
            .padding(.leading, 39)

            if record.effectiveState == .failed, let error = record.status?.error, !error.isEmpty {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(JotTheme.recording)
                    .padding(.leading, 39)
            }
        }
        .padding(.vertical, 2)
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

    private var playbackProgress: Double {
        guard totalPlaybackDuration > 0 else { return 0 }
        return min(1, max(0, currentPlaybackTime / totalPlaybackDuration))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(record.displayTitle)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(JotTheme.textPrimary)

                    HStack(spacing: 6) {
                        JotStatusPill(state: record.effectiveState)
                        JotMetaChip(formatHistoryDate(record.capture.createdAt))
                        JotMetaChip(record.capture.device)
                        if let duration = record.capture.durationSeconds {
                            JotMetaChip(formatHistoryDuration(duration))
                        }

                        Spacer()

                        if record.effectiveState == .failed {
                            Button("Retry") {
                                model.retryImport(for: record)
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(JotTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(JotTheme.accentSoft, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(JotTheme.accentBorder, lineWidth: 0.75)
                            )
                            .buttonStyle(.plain)
                        }
                    }

                    if record.effectiveState == .failed, let error = record.status?.error, !error.isEmpty {
                        Text(error)
                            .font(.system(size: 12.5))
                            .foregroundStyle(JotTheme.recording)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(JotTheme.recordingSoft, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(.bottom, 2)

                if let prompt = record.capture.promptText,
                   !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(alignment: .top, spacing: 12) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(JotTheme.accent)
                            .frame(width: 3)

                        VStack(alignment: .leading, spacing: 4) {
                            JotSectionLabel("Prompt")
                            Text(prompt)
                                .font(.system(size: 14))
                                .foregroundStyle(JotTheme.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .jotCard(padding: 14)
                }

                if record.capture.kind == .voice {
                    HStack(spacing: 12) {
                        Button {
                            model.togglePlayback(for: record)
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(JotTheme.accent, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isPlaying ? "Pause playback" : "Play recording")

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(isPlaying ? "Playing Audio" : "Audio Recording")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(JotTheme.textPrimary)
                                Spacer()
                                Text("\(formatHistoryDuration(currentPlaybackTime)) / \(formatHistoryDuration(totalPlaybackDuration))")
                                    .font(.system(size: 11.5).monospacedDigit())
                                    .foregroundStyle(JotTheme.textTertiary)
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(JotTheme.border)
                                    Capsule()
                                        .fill(JotTheme.accent)
                                        .frame(width: geo.size.width * playbackProgress)
                                }
                            }
                            .frame(height: 3.5)
                        }
                    }
                    .jotCard(padding: 14)
                }

                if !record.createdTasks.isEmpty || (record.status?.thingsTasksAdded ?? 0) > 0 {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            JotSectionLabel("Tasks Added to Things", systemImage: "checklist")
                            Spacer()
                            if !record.createdTasks.isEmpty {
                                Text("\(record.createdTasks.count)")
                                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(JotTheme.textTertiary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        JotHairlineDivider()

                        if !record.createdTasks.isEmpty {
                            ForEach(Array(record.createdTasks.enumerated()), id: \.element.id) { index, task in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(alignment: .top, spacing: 9) {
                                        Image(systemName: "circle")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(JotTheme.accent)
                                            .padding(.top, 2.5)

                                        Text(task.title)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundStyle(JotTheme.textPrimary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .textSelection(.enabled)
                                    }

                                    if let neonPrompt = task.neonPrompt,
                                       !neonPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack {
                                                JotSectionLabel("Neon prompt")
                                                Spacer()
                                                Button {
                                                    copyNeonPrompt(neonPrompt, taskTitle: task.title)
                                                } label: {
                                                    Label(
                                                        copiedPromptTaskTitle == task.title ? "Copied" : "Copy",
                                                        systemImage: copiedPromptTaskTitle == task.title ? "checkmark" : "doc.on.doc"
                                                    )
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(copiedPromptTaskTitle == task.title ? JotTheme.success : JotTheme.textSecondary)
                                                }
                                                .buttonStyle(.plain)
                                            }

                                            Text(neonPrompt)
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(JotTheme.textSecondary)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .textSelection(.enabled)
                                        }
                                        .padding(10)
                                        .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 8))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(JotTheme.border, lineWidth: 0.75)
                                        )
                                        .padding(.leading, 21)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)

                                if index < record.createdTasks.count - 1 {
                                    JotHairlineDivider()
                                }
                            }
                        } else if let count = record.status?.thingsTasksAdded, count > 0 {
                            Text("\(count) \(count == 1 ? "task" : "tasks") added to Things.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(JotTheme.textSecondary)
                                .padding(14)
                        }
                    }
                    .jotCard(padding: 0, cornerRadius: 10)
                }

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        JotSectionLabel(record.capture.kind == .voice ? "Transcript" : "Note")
                        Spacer()
                        if let content = record.readableContent {
                            Button {
                                copyToClipboard(content)
                            } label: {
                                Label(
                                    didCopy ? "Copied" : "Copy",
                                    systemImage: didCopy ? "checkmark" : "doc.on.doc"
                                )
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(didCopy ? JotTheme.success : JotTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    JotHairlineDivider()

                    Group {
                        if let content = record.readableContent {
                            Text(content)
                                .font(.system(size: 15))
                                .lineSpacing(5)
                                .foregroundStyle(JotTheme.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        } else if record.effectiveState == .imported {
                            Text("No transcript was saved for this capture.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(JotTheme.textSecondary)
                        } else {
                            Text("Transcript will appear here once this recording finishes importing.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(JotTheme.textSecondary)
                        }
                    }
                    .padding(14)
                }
                .jotCard(padding: 0, cornerRadius: 10)
            }
            .padding(20)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(JotTheme.canvas.ignoresSafeArea())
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
