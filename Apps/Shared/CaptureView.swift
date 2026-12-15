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
                VStack(spacing: isCompact ? 12 : 16) {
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
                                .font(.system(size: 13, weight: .medium))
                            Text(toast)
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(JotTheme.success)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(JotTheme.successSoft, in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(JotTheme.success.opacity(0.20), lineWidth: 0.75)
                        )
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    if model.recorder.state == .idle && !model.browseablePrompts.isEmpty {
                        promptsListSection(proxy: proxy)
                    }
                }
                .padding(isCompact ? 14 : 20)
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
                RoundedRectangle(cornerRadius: 2)
                    .fill(JotTheme.accent)
                    .frame(width: 3)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        JotMetaChip(selected.language.displayLabel, tint: JotTheme.accent)
                        JotMetaChip(selected.category.capitalized)

                        Spacer()

                        Button("Clear") {
                            selectedPrompt = nil
                        }
                        .font(.system(size: 12, weight: .medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(JotTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(JotTheme.border, lineWidth: 0.75)
                        )
                        .disabled(model.recorder.state != .idle)
                    }

                    Text(selected.text)
                        .font(isCompact ? .system(size: 14, weight: .medium) : .system(size: 16, weight: .medium))
                        .foregroundStyle(JotTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .jotCard(padding: 14)
        } else if let slot = pinnedSlot {
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(JotTheme.accent)
                    .frame(width: 3)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        JotMetaChip(slot.prompt.language.displayLabel, tint: JotTheme.accent)
                        JotMetaChip(slot.prompt.category.capitalized)

                        Spacer()

                        Button {
                            model.snoozeActivePrompt(minutes: 30)
                        } label: {
                            Image(systemName: "clock")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(JotTheme.textSecondary)
                                .frame(width: 26, height: 24)
                                .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(JotTheme.border, lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Snooze 30 minutes")

                        Button {
                            model.shuffleActivePrompt()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(JotTheme.textSecondary)
                                .frame(width: 26, height: 24)
                                .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(JotTheme.border, lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Try another prompt")

                        Button("Unprompted") {
                            model.clearEngagedPromptSlot()
                        }
                        .font(.system(size: 12, weight: .medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(JotTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(JotTheme.border, lineWidth: 0.75)
                        )
                        .disabled(model.recorder.state != .idle)
                    }

                    Text(slot.prompt.text)
                        .font(isCompact ? .system(size: 14, weight: .medium) : .system(size: 16, weight: .medium))
                        .foregroundStyle(JotTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .jotCard(padding: 14)
        }
    }

    private var voiceCaptureArea: some View {
        VStack(spacing: isCompact ? 14 : 18) {
            HStack {
                recorderStatePill
                Spacer()
                Text(activePromptSelection == nil ? "Unprompted" : "Responding to Prompt")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
            }

            Text(formatDuration(model.recorder.elapsedSeconds))
                .font(.system(size: isCompact ? 32 : 40, weight: .light, design: .monospaced))
                .foregroundStyle(model.recorder.state == .recording ? JotTheme.textPrimary : JotTheme.textSecondary)

            AudioLevelMeter(
                level: model.recorder.normalizedPower,
                isActive: model.recorder.state == .recording
            )
            .frame(height: 30)

            HStack(spacing: 18) {
                if model.recorder.state != .idle {
                    Button(role: .destructive) {
                        model.discardVoiceRecording()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(JotTheme.textSecondary)
                            .frame(width: 44, height: 44)
                            .background(JotTheme.surfaceSubtle, in: Circle())
                            .overlay(
                                Circle()
                                    .strokeBorder(JotTheme.border, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Discard recording")
                }

                Button {
                    handlePrimaryVoiceAction()
                } label: {
                    ZStack {
                        Circle()
                            .fill(JotTheme.recording)
                            .frame(width: isCompact ? 58 : 66, height: isCompact ? 58 : 66)
                            .shadow(color: JotTheme.recording.opacity(0.24), radius: 8, x: 0, y: 3)

                        if model.recorder.state == .idle {
                            Image(systemName: "mic.fill")
                                .font(.system(size: isCompact ? 22 : 24, weight: .semibold))
                                .foregroundStyle(.white)
                        } else {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(.white)
                                .frame(width: 20, height: 20)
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
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(JotTheme.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(JotTheme.surfaceSubtle, in: Circle())
                            .overlay(
                                Circle()
                                    .strokeBorder(JotTheme.border, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(model.recorder.state == .recording ? "Pause recording" : "Resume recording")
                }
            }
            .padding(.top, 2)

            Text(voiceHintText)
                .font(.system(size: 12))
                .foregroundStyle(JotTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .jotCard(padding: isCompact ? 16 : 20, cornerRadius: 12)
    }

    @ViewBuilder
    private var recorderStatePill: some View {
        let (label, dotColor, bgColor): (String, Color, Color) = switch model.recorder.state {
        case .idle: ("Ready", JotTheme.textTertiary, JotTheme.surfaceSubtle)
        case .recording: ("Recording", JotTheme.recording, JotTheme.recordingSoft)
        case .paused: ("Paused", JotTheme.warning, JotTheme.warningSoft)
        }

        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(dotColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(bgColor, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(dotColor.opacity(0.18), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func promptsListSection(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                JotSectionLabel("Prompts")
                Spacer()
                Text("Tap to respond")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
            }
            .padding(.horizontal, 2)

            VStack(spacing: 0) {
                ForEach(Array(model.browseablePrompts.enumerated()), id: \.element.id) { index, item in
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
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    JotMetaChip(item.language.displayLabel, tint: JotTheme.accent)
                                    Text(item.category.capitalized)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(JotTheme.textTertiary)
                                }

                                Text(item.text)
                                    .font(.system(size: 13.5, weight: .regular))
                                    .foregroundStyle(JotTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(JotTheme.accent)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(JotTheme.textTertiary)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isSelected ? JotTheme.accentSoft : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < model.browseablePrompts.count - 1 {
                        JotHairlineDivider()
                    }
                }
            }
            .jotCard(padding: 0, cornerRadius: 10)
        }
    }

    private var textCaptureArea: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $textDraft)
                    .focused($textEditorFocused)
                    .font(.system(size: 15))
                    .foregroundStyle(JotTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .frame(minHeight: isCompact ? 130 : 210)

                if textDraft.isEmpty {
                    Text("Write what is on your mind...")
                        .font(.system(size: 15))
                        .foregroundStyle(JotTheme.textTertiary)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 20)
                        .allowsHitTesting(false)
                }
            }

            JotHairlineDivider()

            HStack {
                #if os(macOS)
                Text("⌘↵ to save")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
                #else
                Text(activePromptSelection == nil ? "Unprompted note" : "Prompted note")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(JotTheme.textTertiary)
                #endif

                Spacer()

                Button {
                    submitText()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("Save Entry")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? JotTheme.borderStrong
                            : JotTheme.accent,
                        in: RoundedRectangle(cornerRadius: 7)
                    )
                }
                .buttonStyle(.plain)
                .disabled(textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(JotTheme.surfaceSubtle.opacity(0.6))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .jotCard(padding: 0, cornerRadius: 10)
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

    private let barCount = 28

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
        guard isActive else { return 5 }
        let center = Double(barCount - 1) / 2.0
        let distance = abs(Double(index) - center) / center
        let weight = max(0.2, 1.0 - distance * 0.75)
        let scaled = Double(level) * weight
        return CGFloat(5 + scaled * 24)
    }
}
