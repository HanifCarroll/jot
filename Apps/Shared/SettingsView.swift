#if os(macOS)
import AppKit
import ServiceManagement
#endif
import JotCore
import SwiftUI

public struct SettingsView: View {
    @Bindable var model: JotAppModel
    @State private var newPromptText: String = ""
    @State private var newPromptLanguage: PromptLanguage = .en
    @State private var showStorageDetails = false
    @State private var didRefreshSchedule = false
    @State private var refreshResetTask: Task<Void, Never>?
    #if os(macOS)
    @State private var launchAtLoginStatus: SMAppService.Status = SMAppService.mainApp.status
    @State private var launchAtLoginError: String?
    #endif

    private static let gapOptionsMinutes: [Int] = [30, 60, 90, 120, 180, 240, 360]

    public init(model: JotAppModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                #if os(macOS)
                generalSection
                #endif
                promptsSection
                scheduleSection
                customPromptsSection
                syncSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(JotTheme.canvas.ignoresSafeArea())
        .navigationTitle("Settings")
        .onAppear {
            #if os(macOS)
            launchAtLoginStatus = SMAppService.mainApp.status
            #endif
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLoginStatus = SMAppService.mainApp.status
        }
        #endif
        .onDisappear {
            refreshResetTask?.cancel()
        }
    }

    #if os(macOS)
    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            JotSectionLabel("General")
                .padding(.horizontal, 6)

            VStack(spacing: 0) {
                settingsIconRow("Start at Login", icon: "power", iconColor: JotTheme.accent) {
                    Toggle("", isOn: Binding(
                        get: {
                            launchAtLoginStatus == .enabled || launchAtLoginStatus == .requiresApproval
                        },
                        set: { newValue in
                            setLaunchAtLogin(enabled: newValue)
                        }
                    ))
                    .labelsHidden()
                    .tint(JotTheme.accent)
                    .fixedSize()
                }

                if launchAtLoginStatus == .requiresApproval {
                    insetDivider

                    Button {
                        SMAppService.openSystemSettingsLoginItems()
                    } label: {
                        HStack(spacing: 12) {
                            settingsIconTile("gearshape.fill", color: JotTheme.textSecondary)
                            Text("Open Login Items Settings")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(JotTheme.accent)
                            Spacer()
                            Image(systemName: "arrow.up.forward")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(JotTheme.textTertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .jotCard(padding: 0, cornerRadius: 16)

            if let launchAtLoginError {
                Text(launchAtLoginError)
                    .font(.system(size: 12.5))
                    .foregroundStyle(JotTheme.recording)
                    .padding(.horizontal, 8)
            } else if launchAtLoginStatus == .requiresApproval {
                Text("Approve Jot in System Settings > General > Login Items & Extensions to finish enabling this.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(JotTheme.textSecondary)
                    .padding(.horizontal, 8)
            } else {
                Text("Starts Jot automatically in the menu bar when you sign in to your Mac.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(JotTheme.textSecondary)
                    .padding(.horizontal, 8)
            }
        }
    }

    private func setLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        launchAtLoginStatus = SMAppService.mainApp.status
    }
    #endif

    private var promptsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            JotSectionLabel("Prompts")
                .padding(.horizontal, 6)

            VStack(spacing: 0) {
                settingsIconRow("Source", icon: "sparkles", iconColor: JotTheme.indigo) {
                    Menu {
                        ForEach(PromptMode.allCases, id: \.self) { mode in
                            Button {
                                model.settings.promptMode = mode
                            } label: {
                                if model.settings.promptMode == mode {
                                    Label(shortPromptModeLabel(mode), systemImage: "checkmark")
                                } else {
                                    Text(shortPromptModeLabel(mode))
                                }
                            }
                        }
                    } label: {
                        menuPillLabel(shortPromptModeLabel(model.settings.promptMode))
                    }
                    .buttonStyle(.plain)
                }

                insetDivider

                settingsIconRow("Language", icon: "globe", iconColor: JotTheme.accent) {
                    Menu {
                        ForEach(PromptLanguagePreference.allCases, id: \.self) { pref in
                            Button {
                                model.settings.languagePreference = pref
                            } label: {
                                if model.settings.languagePreference == pref {
                                    Label(shortLanguagePrefLabel(pref), systemImage: "checkmark")
                                } else {
                                    Text(shortLanguagePrefLabel(pref))
                                }
                            }
                        }
                    } label: {
                        menuPillLabel(shortLanguagePrefLabel(model.settings.languagePreference))
                    }
                    .buttonStyle(.plain)
                }
            }
            .jotCard(padding: 0, cornerRadius: 16)

            Text(promptModeFooter)
                .font(.system(size: 12.5))
                .foregroundStyle(JotTheme.textSecondary)
                .padding(.horizontal, 8)
        }
    }

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            JotSectionLabel("Schedule & Notifications")
                .padding(.horizontal, 6)

            VStack(spacing: 0) {
                settingsIconRow("Notifications", icon: "bell.badge.fill", iconColor: JotTheme.recording) {
                    if model.notificationPermissionGranted {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(JotTheme.successDot)
                                .frame(width: 6, height: 6)
                            Text("Enabled")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(JotTheme.success)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(JotTheme.successSoft, in: Capsule())
                    } else {
                        Button {
                            model.requestNotificationPermission()
                        } label: {
                            Text("Enable")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(JotTheme.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                insetDivider

                settingsIconRow("Mute This Device", icon: "bell.slash.fill", iconColor: JotTheme.textSecondary) {
                    Toggle("", isOn: $model.settings.notificationsMutedOnThisDevice)
                        .labelsHidden()
                        .tint(JotTheme.accent)
                        .fixedSize()
                }

                insetDivider

                settingsIconRow("Daily Prompts", icon: "calendar.badge.clock", iconColor: JotTheme.accent) {
                    HStack(spacing: 10) {
                        Text("\(model.settings.promptsPerDay)")
                            .font(.system(size: 15, weight: .medium).monospacedDigit())
                            .foregroundStyle(JotTheme.textSecondary)
                            .frame(minWidth: 16, alignment: .trailing)

                        Stepper("", value: $model.settings.promptsPerDay, in: 0...8)
                            .labelsHidden()
                            .fixedSize()
                    }
                }

                insetDivider

                settingsIconRow("Start Time", icon: "sunrise.fill", iconColor: JotTheme.warning) {
                    Menu {
                        ForEach(5...20, id: \.self) { hour in
                            Button {
                                model.settings.activeWindowStartHour = hour
                                if model.settings.activeWindowEndHour <= hour {
                                    model.settings.activeWindowEndHour = min(23, hour + 1)
                                }
                            } label: {
                                if model.settings.activeWindowStartHour == hour {
                                    Label(formatHour(hour), systemImage: "checkmark")
                                } else {
                                    Text(formatHour(hour))
                                }
                            }
                        }
                    } label: {
                        menuPillLabel(formatHour(model.settings.activeWindowStartHour))
                    }
                    .buttonStyle(.plain)
                }

                insetDivider

                settingsIconRow("End Time", icon: "moon.fill", iconColor: JotTheme.indigo) {
                    Menu {
                        let minEnd = max(model.settings.activeWindowStartHour + 1, 8)
                        ForEach(minEnd...23, id: \.self) { hour in
                            Button {
                                model.settings.activeWindowEndHour = hour
                            } label: {
                                if model.settings.activeWindowEndHour == hour {
                                    Label(formatHour(hour), systemImage: "checkmark")
                                } else {
                                    Text(formatHour(hour))
                                }
                            }
                        }
                    } label: {
                        menuPillLabel(formatHour(model.settings.activeWindowEndHour))
                    }
                    .buttonStyle(.plain)
                }

                insetDivider

                settingsIconRow("Minimum Gap", icon: "hourglass", iconColor: JotTheme.indigo) {
                    Menu {
                        ForEach(Self.gapOptionsMinutes, id: \.self) { mins in
                            Button {
                                model.settings.minimumGapMinutes = mins
                            } label: {
                                if model.settings.minimumGapMinutes == mins {
                                    Label(formatGap(mins), systemImage: "checkmark")
                                } else {
                                    Text(formatGap(mins))
                                }
                            }
                        }
                    } label: {
                        menuPillLabel(formatGap(model.settings.minimumGapMinutes))
                    }
                    .buttonStyle(.plain)
                }

                insetDivider

                Button {
                    model.regenerateTodaySchedule()
                    triggerScheduleRefreshedFeedback()
                } label: {
                    HStack(spacing: 12) {
                        settingsIconTile("arrow.clockwise", color: JotTheme.accent)

                        Text("Refresh Today's Schedule")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(JotTheme.accent)
                            .lineLimit(1)

                        Spacer()

                        if didRefreshSchedule {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                Text("Updated")
                            }
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(JotTheme.success)
                            .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .jotCard(padding: 0, cornerRadius: 16)
        }
    }

    private var customPromptsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                JotSectionLabel("Custom Prompts")
                Spacer()
                if !model.customPrompts.isEmpty {
                    Text("\(model.customPrompts.count)")
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(JotTheme.textTertiary)
                }
            }
            .padding(.horizontal, 6)

            VStack(spacing: 0) {
                TextField("Write a custom prompt…", text: $newPromptText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .foregroundStyle(JotTheme.textPrimary)
                    .lineLimit(1...3)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)

                JotHairlineDivider()

                HStack(spacing: 10) {
                    HStack(spacing: 2) {
                        languageCapsuleButton(.en, label: "EN")
                        languageCapsuleButton(.es, label: "ES")
                    }
                    .padding(2)
                    .background(JotTheme.surfaceTrack, in: Capsule())

                    Spacer()

                    Button {
                        model.addCustomPrompt(text: newPromptText, language: newPromptLanguage)
                        newPromptText = ""
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.circle.fill")
                            Text("Add Prompt")
                        }
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6.5)
                        .background(
                            newPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? JotTheme.borderStrong
                                : JotTheme.accent,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(newPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(JotTheme.surfaceSubtle.opacity(0.6))

                ForEach(model.customPrompts) { item in
                    JotHairlineDivider()

                    HStack(spacing: 10) {
                        JotMetaChip(item.language.displayLabel, tint: JotTheme.indigo)

                        Text(item.text)
                            .font(.system(size: 14.5))
                            .foregroundStyle(JotTheme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Button(role: .destructive) {
                            model.removeCustomPrompt(id: item.id)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(JotTheme.recording.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete prompt")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .jotCard(padding: 0, cornerRadius: 16)
        }
    }

    private var syncSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            JotSectionLabel("Sync")
                .padding(.horizontal, 6)

            VStack(spacing: 0) {
                settingsIconRow(
                    "iCloud Drive",
                    icon: model.containerLocation.isICloud ? "icloud.fill" : "internaldrive.fill",
                    iconColor: model.containerLocation.isICloud ? JotTheme.accent : JotTheme.textSecondary
                ) {
                    if model.containerLocation.isICloud {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(JotTheme.successDot)
                                .frame(width: 6, height: 6)
                            Text("Connected")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(JotTheme.success)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(JotTheme.successSoft, in: Capsule())
                    } else {
                        JotMetaChip("Local Only")
                    }
                }

                #if os(macOS)
                insetDivider

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([model.containerLocation.rootURL])
                } label: {
                    HStack(spacing: 12) {
                        settingsIconTile("folder.fill", color: JotTheme.accent)
                        Text("Reveal Folder in Finder")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(JotTheme.accent)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(JotTheme.textTertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                #endif

                insetDivider

                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showStorageDetails.toggle()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            settingsIconTile("externaldrive.fill", color: JotTheme.textSecondary)
                            Text("Storage Details")
                                .font(.system(size: 15))
                                .foregroundStyle(JotTheme.textPrimary)
                            Spacer()
                            Image(systemName: showStorageDetails ? "chevron.up" : "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(JotTheme.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showStorageDetails {
                        Text(model.containerLocation.rootURL.path)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(JotTheme.textSecondary)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                JotTheme.surfaceSubtle,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .padding(.leading, 40)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 46)
            }
            .jotCard(padding: 0, cornerRadius: 16)
        }
    }

    private var insetDivider: some View {
        JotHairlineDivider()
            .padding(.leading, 56)
    }

    private var promptModeFooter: String {
        switch model.settings.promptMode {
        case .externalFirst:
            return "Uses prompts synced from your iCloud folder first, with built-in prompts as backup."
        case .curatedOnly:
            return "Uses only Jot's built-in prompts and your custom prompts."
        }
    }

    private func settingsIconTile(_ symbol: String, color: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color)
                .frame(width: 28, height: 28)

            Image(systemName: symbol)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private func settingsIconRow<Content: View>(
        _ title: String,
        icon: String,
        iconColor: Color,
        @ViewBuilder trailing: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            settingsIconTile(icon, color: iconColor)

            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(JotTheme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 8)

            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(minHeight: 46)
    }

    private func menuPillLabel(_ text: String) -> some View {
        HStack(spacing: 5) {
            Text(text)
                .font(.system(size: 14, weight: .medium).monospacedDigit())
                .foregroundStyle(JotTheme.textSecondary)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(JotTheme.textTertiary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(
            JotTheme.surfaceSubtle,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
    }

    private func languageCapsuleButton(_ language: PromptLanguage, label: String) -> some View {
        let isSelected = newPromptLanguage == language
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                newPromptLanguage = language
            }
        } label: {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? JotTheme.textPrimary : JotTheme.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(JotTheme.surface)
                            .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func triggerScheduleRefreshedFeedback() {
        withAnimation(.easeInOut(duration: 0.16)) {
            didRefreshSchedule = true
        }
        refreshResetTask?.cancel()
        refreshResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                didRefreshSchedule = false
            }
        }
    }

    private func shortPromptModeLabel(_ mode: PromptMode) -> String {
        switch mode {
        case .externalFirst:
            return "Synced + Built-In"
        case .curatedOnly:
            return "Built-In Only"
        }
    }

    private func shortLanguagePrefLabel(_ pref: PromptLanguagePreference) -> String {
        switch pref {
        case .mixedEnglishSpanish:
            return "English & Spanish"
        case .englishOnly:
            return "English Only"
        }
    }

    private func formatGap(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes) min"
        }
        if minutes % 60 == 0 {
            let hrs = minutes / 60
            return "\(hrs) hr"
        }
        let hrs = Double(minutes) / 60.0
        return String(format: "%.1f hr", hrs)
    }

    private func formatHour(_ hour: Int) -> String {
        let clamped = max(0, min(23, hour))
        return String(format: "%02d:00", clamped)
    }
}
