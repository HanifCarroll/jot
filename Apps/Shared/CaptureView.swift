import JotCore
import SwiftUI

public struct CaptureView: View {
    @Bindable var model: JotAppModel
    var isCompact: Bool

    @State private var mode: CaptureKind = .voice
    @State private var textDraft: String = ""
    @State private var selectedPrompt: PromptItem?
    @FocusState private var textEditorFocused: Bool
    private var router = JotDeepLinkRouter.shared

    public init(model: JotAppModel, isCompact: Bool = false) {
        self.model = model
        self.isCompact = isCompact
    }

    private var pinnedSlot: ScheduledPromptSlot? {
        guard selectedPrompt == nil else { return nil }
        return model.engagedPromptSlot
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
                VStack(spacing: isCompact ? 14 : 18) {
                    Color.clear
                        .frame(height: 0)
                        .id("capture-top")

                    promptSection

                    JotModeSwitch(mode: $mode, disabled: model.recorder.state != .idle)

                    if mode == .voice {
                        voiceCaptureArea
                    } else {
                        textCaptureArea
                    }

                    if let toast = model.lastSavedMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13.5, weight: .medium))
                            Text(toast)
                                .font(.system(size: 13.5, weight: .medium))
                        }
                        .foregroundStyle(JotTheme.success)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(JotTheme.successSoft, in: Capsule())
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    if model.recorder.state == .idle && !model.browseablePrompts.isEmpty {
                        promptsListSection(proxy: proxy)
                    }
                }
                .padding(isCompact ? 16 : 20)
                .frame(maxWidth: isCompact ? .infinity : 640, alignment: .top)
                .frame(maxWidth: .infinity)
            }
        }
        .background(JotTheme.canvas.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: model.lastSavedMessage)
        .onChange(of: mode) { _, newValue in
            if newValue == .text {
                textEditorFocused = true
            }
        }
        .onChange(of: model.recorder.state) { _, newState in
            if newState == .recording {
                mode = .voice
            }
        }
        .onAppear {
            applyPendingDeepLink()
        }
        .onChange(of: router.pendingLink) { _, _ in
            applyPendingDeepLink()
        }
        .onChange(of: model.engagedPromptSlotID) { _, newValue in
            if newValue != nil {
                selectedPrompt = nil
            }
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
            HStack(alignment: .top, spacing: 12) {
                Capsule()
                    .fill(JotTheme.accent)
                    .frame(width: 3.5)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        JotMetaChip(selected.language.displayLabel, tint: JotTheme.indigo)
                        Text(selected.category.capitalized)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(JotTheme.textSecondary)

                        Spacer()

                        Button("Clear") {
                            selectedPrompt = nil
                        }
                        .font(.system(size: 12.5, weight: .medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(JotTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(JotTheme.accentSoft, in: Capsule())
                        .disabled(model.recorder.state != .idle)
                    }

                    Text(selected.text)
                        .font(isCompact ? .system(size: 14.5, weight: .medium) : .system(size: 16.5, weight: .medium))
                        .foregroundStyle(JotTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .jotCard(padding: 15, cornerRadius: 18)
        } else if let slot = pinnedSlot {
            HStack(alignment: .top, spacing: 12) {
                Capsule()
                    .fill(JotTheme.accent)
                    .frame(width: 3.5)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        JotMetaChip(slot.prompt.language.displayLabel, tint: JotTheme.indigo)
                        Text(slot.prompt.category.capitalized)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(JotTheme.textSecondary)

                        Spacer()

                        Button {
                            model.snoozeActivePrompt(minutes: 30)
                        } label: {
                            Image(systemName: "clock")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(JotTheme.textSecondary)
                                .frame(width: 28, height: 26)
                                .background(JotTheme.surfaceSubtle, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Snooze 30 minutes")

                        Button {
                            model.shuffleActivePrompt()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(JotTheme.textSecondary)
                                .frame(width: 28, height: 26)
                                .background(JotTheme.surfaceSubtle, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Try another prompt")

                        Button("Unprompted") {
                            model.clearEngagedPromptSlot()
                        }
                        .font(.system(size: 12.5, weight: .medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(JotTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(JotTheme.accentSoft, in: Capsule())
                        .disabled(model.recorder.state != .idle)
                    }

                    Text(slot.prompt.text)
                        .font(isCompact ? .system(size: 14.5, weight: .medium) : .system(size: 16.5, weight: .medium))
                        .foregroundStyle(JotTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .jotCard(padding: 15, cornerRadius: 18)
        }
    }

    private var voiceCaptureArea: some View {
        VStack(spacing: isCompact ? 16 : 20) {
            HStack {
                recorderStatePill
                Spacer()
                Text(activePromptSelection == nil ? "Unprompted" : "Prompted")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
            }

            Text(formatDuration(model.recorder.elapsedSeconds))
                .font(.system(size: isCompact ? 38 : 48, weight: .regular).monospacedDigit())
                .foregroundStyle(JotTheme.textPrimary)

            AudioLevelMeter(
                level: model.recorder.normalizedPower,
                isActive: model.recorder.state == .recording
            )
            .frame(height: 34)

            HStack(spacing: 20) {
                if model.recorder.state != .idle {
                    Button(role: .destructive) {
                        model.discardVoiceRecording()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(JotTheme.textSecondary)
                            .frame(width: 46, height: 46)
                            .background(JotTheme.surfaceSubtle, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Discard recording")
                }

                Button {
                    handlePrimaryVoiceAction()
                } label: {
                    let coreSize: CGFloat = isCompact ? 62 : 70
                    let haloSize: CGFloat = coreSize + 14
                    ZStack {
                        Circle()
                            .fill(JotTheme.recording.opacity(0.16))
                            .frame(width: haloSize, height: haloSize)
                            .overlay(
                                Circle()
                                    .strokeBorder(JotTheme.recording.opacity(0.28), lineWidth: 1.5)
                            )

                        Circle()
                            .fill(JotTheme.recording)
                            .frame(width: coreSize, height: coreSize)
                            .shadow(color: JotTheme.recording.opacity(0.28), radius: 8, x: 0, y: 3)

                        if model.recorder.state == .idle {
                            Image(systemName: "mic.fill")
                                .font(.system(size: isCompact ? 23 : 26, weight: .semibold))
                                .foregroundStyle(.white)
                        } else {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(.white)
                                .frame(width: 22, height: 22)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help(model.recorder.state == .idle ? "Start recording" : "Stop and save")

                if model.recorder.state != .idle {
                    Button {
                        if model.recorder.state == .recording {
                            model.pauseVoiceRecording()
                        } else {
                            model.resumeVoiceRecording()
                        }
                    } label: {
                        Image(systemName: model.recorder.state == .recording ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(JotTheme.textPrimary)
                            .frame(width: 46, height: 46)
                            .background(JotTheme.surfaceSubtle, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(model.recorder.state == .recording ? "Pause recording" : "Resume recording")
                }
            }
            .padding(.top, 2)

            Text(voiceHintText)
                .font(.system(size: 13))
                .foregroundStyle(JotTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .jotCard(padding: isCompact ? 18 : 22, cornerRadius: 22)
    }

    @ViewBuilder
    private var recorderStatePill: some View {
        let (label, dotColor, textColor, bgColor): (String, Color, Color, Color) = switch model.recorder.state {
        case .idle: ("Ready", JotTheme.successDot, JotTheme.textSecondary, JotTheme.surfaceSubtle)
        case .recording: ("Recording", JotTheme.recording, JotTheme.recording, JotTheme.recordingSoft)
        case .paused: ("Paused", JotTheme.warning, JotTheme.warning, JotTheme.warningSoft)
        }

        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6.5, height: 6.5)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(textColor)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(bgColor, in: Capsule())
    }

    @ViewBuilder
    private func promptsListSection(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                JotSectionLabel("Prompts")
                Spacer()
                Text("Tap to respond")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(JotTheme.accent)
            }
            .padding(.horizontal, 4)

            LazyVStack(spacing: 10) {
                ForEach(model.browseablePrompts) { item in
                    let isSelected = selectedPrompt?.id == item.id
                    Button {
                        if isSelected {
                            selectedPrompt = nil
                        } else {
                            model.clearEngagedPromptSlot()
                            selectedPrompt = item
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo("capture-top", anchor: .top)
                            }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    JotMetaChip(item.language.displayLabel, tint: JotTheme.indigo)
                                    Text(item.category.capitalized)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(JotTheme.textTertiary)
                                }

                                Text(item.text)
                                    .font(.system(size: 14.5))
                                    .foregroundStyle(JotTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(JotTheme.accent)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(JotTheme.textTertiary)
                            }
                        }
                        .jotCard(padding: 14, cornerRadius: 16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(isSelected ? JotTheme.accent : Color.clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var textCaptureArea: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $textDraft)
                    .focused($textEditorFocused)
                    .font(.system(size: 16))
                    .foregroundStyle(JotTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(14)
                    .frame(minHeight: isCompact ? 130 : 210)

                if textDraft.isEmpty {
                    Text("Write what is on your mind...")
                        .font(.system(size: 16))
                        .foregroundStyle(JotTheme.textTertiary)
                        .padding(.horizontal, 19)
                        .padding(.vertical, 22)
                        .allowsHitTesting(false)
                }
            }

            JotHairlineDivider()

            HStack {
                #if os(macOS)
                Text("⌘↵ to save")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
                #else
                Text(activePromptSelection == nil ? "Unprompted note" : "Prompted note")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
                #endif

                Spacer()

                Button {
                    submitText()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("Save Entry")
                    }
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? JotTheme.borderStrong
                            : JotTheme.accent,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(JotTheme.surfaceSubtle.opacity(0.6))
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .jotCard(padding: 0, cornerRadius: 20)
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
                    try await model.startVoiceRecording(promptText: activePromptSelection?.prompt.text)
                } catch {
                    model.errorMessage = error.localizedDescription
                }
            }
        } else {
            let selection = activePromptSelection
            model.stopAndSaveVoiceCapture(prompt: selection?.prompt, slotID: selection?.slotID)
            selectedPrompt = nil
        }
    }

    private func submitText() {
        let selection = activePromptSelection
        model.saveTextCapture(textDraft, prompt: selection?.prompt, slotID: selection?.slotID)
        textDraft = ""
        selectedPrompt = nil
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
        if model.engagedPromptSlotID == nil {
            selectedPrompt = nil
        }
        if targetMode == .voice || model.recorder.state == .idle {
            mode = targetMode
        }
        if targetMode == .text {
            textEditorFocused = true
        } else if autoStart && model.recorder.state == .idle {
            Task {
                do {
                    try await model.startVoiceRecording(promptText: activePromptSelection?.prompt.text)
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

    private let barCount = 31
    private static let idleWeights: [Double] = [
        0.18, 0.25, 0.35, 0.50, 0.38, 0.26, 0.45, 0.72, 0.58, 0.34,
        0.65, 0.88, 0.52, 0.32, 0.76, 1.00, 0.76, 0.32, 0.52, 0.88,
        0.65, 0.34, 0.58, 0.72, 0.45, 0.26, 0.38, 0.50, 0.35, 0.25, 0.18,
    ]

    var body: some View {
        HStack(spacing: 3.5) {
            ForEach(0..<barCount, id: \.self) { index in
                let height = barHeight(for: index)
                Capsule()
                    .fill(isActive ? JotTheme.recording.opacity(0.85) : JotTheme.borderStrong)
                    .frame(width: 2.5, height: height)
            }
        }
        .animation(.linear(duration: 0.08), value: level)
    }

    private func barHeight(for index: Int) -> CGFloat {
        let weight = Self.idleWeights[index]
        guard isActive else {
            return CGFloat(5 + weight * 16)
        }
        let center = Double(barCount - 1) / 2.0
        let distance = abs(Double(index) - center) / center
        let activeEnvelope = max(0.22, 1.0 - distance * 0.68)
        let scaled = Double(level) * (0.45 + 0.55 * weight) * activeEnvelope
        return CGFloat(6 + scaled * 28)
    }
}
