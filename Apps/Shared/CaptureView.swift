import JotCore
import SwiftUI

public struct CaptureView: View {
    @Bindable var model: JotAppModel
    var isCompact: Bool

    @State private var mode: CaptureKind = .voice
    @State private var textDraft: String = ""
    @State private var forceUnprompted: Bool = false
    @State private var selectedPrompt: PromptItem?
    @FocusState private var textEditorFocused: Bool
    private var router = JotDeepLinkRouter.shared

    public init(model: JotAppModel, isCompact: Bool = false) {
        self.model = model
        self.isCompact = isCompact
    }

    private var pinnedSlot: ScheduledPromptSlot? {
        guard !forceUnprompted, selectedPrompt == nil else { return nil }
        return model.activePromptSlot
    }

    private var activePromptSelection: (prompt: PromptItem, slotID: String?)? {
        if let selectedPrompt {
            return (selectedPrompt, nil)
        }
        if let slot = pinnedSlot {
            return (slot.prompt, slot.id)
        }
        return nil
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: isCompact ? 14 : 20) {
                    Color.clear
                        .frame(height: 0)
                        .id("capture-top")

                    promptSection

                    Picker("Capture Mode", selection: $mode) {
                        Label("Voice", systemImage: "mic.fill").tag(CaptureKind.voice)
                        Label("Text", systemImage: "text.alignleft").tag(CaptureKind.text)
                    }
                    .pickerStyle(.segmented)
                    .disabled(model.recorder.state != .idle)

                    if mode == .voice {
                        voiceCaptureArea
                    } else {
                        textCaptureArea
                    }

                    if let toast = model.lastSavedMessage {
                        Label(toast, systemImage: "checkmark.circle.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.green)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    if model.recorder.state == .idle && !model.browseablePrompts.isEmpty {
                        promptsListSection(proxy: proxy)
                    }
                }
                .padding(isCompact ? 16 : 24)
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.lastSavedMessage)
        .onChange(of: mode) { _, newValue in
            if newValue == .text {
                textEditorFocused = true
            }
        }
        .onAppear {
            applyPendingDeepLink()
        }
        .onChange(of: router.pendingLink) { _, _ in
            applyPendingDeepLink()
        }
        .alert("Notice", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var promptSection: some View {
        if let selected = selectedPrompt {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(selected.language.displayLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.accentColor)

                    Text(selected.category.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Clear") {
                        selectedPrompt = nil
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .disabled(model.recorder.state != .idle)
                }

                Text(selected.text)
                    .font(isCompact ? .callout.weight(.medium) : .title3.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        } else if let slot = pinnedSlot {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(slot.prompt.language.displayLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.accentColor)

                    Text(slot.prompt.category.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        model.snoozeActivePrompt(minutes: 30)
                    } label: {
                        Image(systemName: "clock")
                    }
                    .buttonStyle(.borderless)
                    .help("Snooze 30 minutes")

                    Button {
                        model.shuffleActivePrompt()
                    } label: {
                        Image(systemName: "shuffle")
                    }
                    .buttonStyle(.borderless)
                    .help("Try another prompt")

                    Button("Unprompted") {
                        forceUnprompted = true
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }

                Text(slot.prompt.text)
                    .font(isCompact ? .callout.weight(.medium) : .title3.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        } else if model.activePromptSlot != nil && forceUnprompted {
            HStack {
                Text("Unprompted capture")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Show active prompt") {
                    forceUnprompted = false
                }
                .font(.caption)
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 4)
        }
    }

    private var voiceCaptureArea: some View {
        VStack(spacing: isCompact ? 16 : 22) {
            Text(formatDuration(model.recorder.elapsedSeconds))
                .font(.system(size: isCompact ? 34 : 44, weight: .light, design: .monospaced))
                .foregroundStyle(model.recorder.state == .recording ? .primary : .secondary)

            AudioLevelMeter(
                level: model.recorder.normalizedPower,
                isActive: model.recorder.state == .recording
            )
            .frame(height: 36)

            HStack(spacing: 20) {
                if model.recorder.state != .idle {
                    Button(role: .destructive) {
                        model.recorder.discardRecording()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.title3.weight(.medium))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.bordered)
                    .clipShape(Circle())
                    .help("Discard recording")
                }

                Button {
                    handlePrimaryVoiceAction()
                } label: {
                    ZStack {
                        Circle()
                            .fill(model.recorder.state == .idle ? Color.red : Color.red.opacity(0.9))
                            .frame(width: isCompact ? 68 : 78, height: isCompact ? 68 : 78)

                        if model.recorder.state == .idle {
                            Image(systemName: "mic.fill")
                                .font(.title)
                                .foregroundStyle(.white)
                        } else {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(.white)
                                .frame(width: 24, height: 24)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help(model.recorder.state == .idle ? "Start recording" : "Stop and save")

                if model.recorder.state != .idle {
                    Button {
                        if model.recorder.state == .recording {
                            model.recorder.pauseRecording()
                        } else {
                            model.recorder.resumeRecording()
                        }
                    } label: {
                        Image(systemName: model.recorder.state == .recording ? "pause.fill" : "play.fill")
                            .font(.title3.weight(.medium))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.bordered)
                    .clipShape(Circle())
                    .help(model.recorder.state == .recording ? "Pause recording" : "Resume recording")
                }
            }

            Text(voiceHintText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, isCompact ? 4 : 10)
    }

    @ViewBuilder
    private func promptsListSection(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .padding(.vertical, 2)

            HStack {
                Text("Prompts")
                    .font(.headline)
                Spacer()
                Text("Tap to respond")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVStack(spacing: 8) {
                ForEach(model.browseablePrompts) { item in
                    let isSelected = selectedPrompt?.id == item.id
                    Button {
                        if isSelected {
                            selectedPrompt = nil
                        } else {
                            selectedPrompt = item
                            forceUnprompted = false
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo("capture-top", anchor: .top)
                            }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(item.language.displayLabel)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                                        .foregroundStyle(Color.accentColor)

                                    Text(item.category.capitalized)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Text(item.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 8)

                            Image(systemName: isSelected ? "checkmark.circle.fill" : "mic.circle")
                                .font(.title3)
                                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                .padding(.top, 2)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isSelected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var textCaptureArea: some View {
        VStack(alignment: .trailing, spacing: 12) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $textDraft)
                    .focused($textEditorFocused)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: isCompact ? 130 : 200)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))

                if textDraft.isEmpty {
                    Text("Write what is on your mind...")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 18)
                        .allowsHitTesting(false)
                }
            }

            Button {
                submitText()
            } label: {
                Label("Save Entry", systemImage: "arrow.up.circle.fill")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .disabled(textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.return, modifiers: .command)
        }
    }

    private var voiceHintText: String {
        switch model.recorder.state {
        case .idle:
            return "Tap to start recording"
        case .recording:
            return "Tap stop to save"
        case .paused:
            return "Paused — resume or tap stop to save"
        }
    }

    private func handlePrimaryVoiceAction() {
        if model.recorder.state == .idle {
            Task {
                do {
                    try await model.recorder.startRecording()
                } catch {
                    model.errorMessage = error.localizedDescription
                }
            }
        } else {
            let selection = activePromptSelection
            model.stopAndSaveVoiceCapture(prompt: selection?.prompt, slotID: selection?.slotID)
            selectedPrompt = nil
            forceUnprompted = false
        }
    }

    private func submitText() {
        let selection = activePromptSelection
        model.saveTextCapture(textDraft, prompt: selection?.prompt, slotID: selection?.slotID)
        textDraft = ""
        selectedPrompt = nil
        forceUnprompted = false
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private func applyPendingDeepLink() {
        guard case .capture(let targetMode, let autoStart) = router.pendingLink else {
            return
        }
        _ = router.consume()
        if model.recorder.state == .idle {
            mode = targetMode
        }
        if targetMode == .text {
            textEditorFocused = true
        } else if autoStart && model.recorder.state == .idle {
            Task {
                do {
                    try await model.recorder.startRecording()
                } catch {
                    model.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

private struct AudioLevelMeter: View {
    let level: Float
    let isActive: Bool

    private let barCount = 24

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<barCount, id: \.self) { index in
                let height = barHeight(for: index)
                Capsule()
                    .fill(isActive ? Color.red.opacity(0.85) : Color.secondary.opacity(0.25))
                    .frame(width: 4, height: height)
            }
        }
        .animation(.linear(duration: 0.08), value: level)
    }

    private func barHeight(for index: Int) -> CGFloat {
        guard isActive else { return 6 }
        let center = Double(barCount - 1) / 2.0
        let distance = abs(Double(index) - center) / center
        let weight = max(0.2, 1.0 - distance * 0.75)
        let scaled = Double(level) * weight
        return CGFloat(6 + scaled * 28)
    }
}
