import JotCore
import SwiftUI

struct WatchCaptureView: View {
    @Bindable var sender: WatchSyncSender
    @Binding var autoStartRequested: Bool
    @Binding var selectedPrompt: PromptItem?
    var onOpenHistory: () -> Void = {}
    var onOpenPrompts: () -> Void = {}
    @State private var useUnprompted = false

    private var activePrompt: PromptItem? {
        if let selectedPrompt {
            return selectedPrompt
        }
        guard !useUnprompted else { return nil }
        return sender.syncedPrompt
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let prompt = activePrompt {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(prompt.language.displayLabel)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                            Button(selectedPrompt != nil ? "Clear" : "Skip") {
                                if selectedPrompt != nil {
                                    selectedPrompt = nil
                                } else {
                                    useUnprompted = true
                                }
                            }
                            .font(.caption2)
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .disabled(sender.recorder.state != .idle)
                        }
                        Text(prompt.text)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                }

                Text(formatDuration(sender.recorder.elapsedSeconds))
                    .font(.system(.title3, design: .monospaced))
                    .foregroundStyle(sender.recorder.state == .recording ? .primary : .secondary)

                if sender.recorder.state == .paused {
                    Text("Paused")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    if sender.recorder.state != .idle {
                        Button(role: .destructive) {
                            sender.recorder.discardRecording()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.bordered)
                        .clipShape(Circle())
                        .accessibilityLabel("Discard recording")
                    }

                    Button {
                        handleRecordTap()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 54, height: 54)
                            if sender.recorder.state == .idle {
                                Image(systemName: "mic.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            } else {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(.white)
                                    .frame(width: 18, height: 18)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(sender.recorder.state == .idle ? "Start recording" : "Stop and save")

                    if sender.recorder.state != .idle {
                        Button {
                            if sender.recorder.state == .recording {
                                sender.recorder.pauseRecording()
                            } else {
                                sender.recorder.resumeRecording()
                            }
                        } label: {
                            Image(systemName: sender.recorder.state == .recording ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.bordered)
                        .clipShape(Circle())
                        .accessibilityLabel(sender.recorder.state == .recording ? "Pause recording" : "Resume recording")
                    }
                }

                if let toast = sender.lastSavedMessage {
                    Text(toast)
                        .font(.caption2)
                        .foregroundStyle(.green)
                } else if sender.pendingCount > 0 {
                    Text("\(sender.pendingCount) queued for iPhone")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onOpenPrompts) {
                    Image(systemName: "sparkles")
                }
                .accessibilityLabel("Prompts")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenHistory) {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel("History")
            }
        }
        .onAppear {
            triggerAutoStartIfNeeded()
        }
        .onChange(of: autoStartRequested) { _, _ in
            triggerAutoStartIfNeeded()
        }
        .alert("Notice", isPresented: Binding(
            get: { sender.errorMessage != nil },
            set: { if !$0 { sender.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { sender.errorMessage = nil }
        } message: {
            Text(sender.errorMessage ?? "")
        }
    }

    private func handleRecordTap() {
        if sender.recorder.state == .idle {
            Task {
                do {
                    try await sender.recorder.startRecording(prompt: activePrompt)
                } catch {
                    sender.errorMessage = error.localizedDescription
                }
            }
        } else {
            sender.stopAndQueueRecording(prompt: activePrompt)
            selectedPrompt = nil
            useUnprompted = false
        }
    }

    private func triggerAutoStartIfNeeded() {
        guard autoStartRequested else { return }
        autoStartRequested = false
        guard sender.recorder.state == .idle else { return }
        Task {
            do {
                try await sender.recorder.startRecording(prompt: activePrompt)
            } catch {
                sender.errorMessage = error.localizedDescription
            }
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
