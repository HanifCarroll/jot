#if os(macOS)
import AppKit
#endif
import JotCore
import SwiftUI

public struct SettingsView: View {
    @Bindable var model: JotAppModel
    @State private var newPromptText: String = ""
    @State private var newPromptLanguage: PromptLanguage = .en

    public init(model: JotAppModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Prompt Source")
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        settingsRow("Source Mode") {
                            Picker("", selection: $model.settings.promptMode) {
                                ForEach(PromptMode.allCases, id: \.self) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        settingsRow("Prompt Language") {
                            Picker("", selection: $model.settings.languagePreference) {
                                ForEach(PromptLanguagePreference.allCases, id: \.self) { pref in
                                    Text(pref.label).tag(pref)
                                }
                            }
                            .labelsHidden()
                        }
                    }
                    .jotCard(padding: 0, cornerRadius: 16)
                }

                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Schedule")
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        settingsRow("Prompts per day") {
                            Stepper(
                                "\(model.settings.promptsPerDay)",
                                value: $model.settings.promptsPerDay,
                                in: 0...8
                            )
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        settingsRow("Start hour") {
                            Stepper(
                                formatHour(model.settings.activeWindowStartHour),
                                value: $model.settings.activeWindowStartHour,
                                in: 5...20
                            )
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        settingsRow("End hour") {
                            Stepper(
                                formatHour(model.settings.activeWindowEndHour),
                                value: $model.settings.activeWindowEndHour,
                                in: max(model.settings.activeWindowStartHour + 1, 8)...23
                            )
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        settingsRow("Minimum gap") {
                            Stepper(
                                "\(model.settings.minimumGapMinutes) min",
                                value: $model.settings.minimumGapMinutes,
                                in: 30...360,
                                step: 30
                            )
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        settingsRow("Mute notifications on this device") {
                            Toggle("", isOn: $model.settings.notificationsMutedOnThisDevice)
                                .labelsHidden()
                                .tint(JotTheme.accent)
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        settingsRow("Notifications") {
                            if model.notificationPermissionGranted {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(JotTheme.successDot)
                                        .frame(width: 6, height: 6)
                                    Text("Enabled")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(JotTheme.success)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(JotTheme.successSoft, in: Capsule())
                            } else {
                                Button("Enable Notifications") {
                                    model.requestNotificationPermission()
                                }
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(JotTheme.accent)
                                .buttonStyle(.plain)
                            }
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        HStack {
                            Button("Regenerate Today's Schedule") {
                                model.regenerateTodaySchedule()
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(JotTheme.accent)
                            .buttonStyle(.plain)

                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .jotCard(padding: 0, cornerRadius: 16)
                }

                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Custom Prompts")
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            TextField("Add a custom prompt...", text: $newPromptText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 14.5))
                                .foregroundStyle(JotTheme.textPrimary)

                            Picker("", selection: $newPromptLanguage) {
                                Text("EN").tag(PromptLanguage.en)
                                Text("ES").tag(PromptLanguage.es)
                            }
                            .labelsHidden()
                            .frame(width: 66)

                            Button {
                                model.addCustomPrompt(text: newPromptText, language: newPromptLanguage)
                                newPromptText = ""
                            } label: {
                                Text("Add")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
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
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)

                        ForEach(model.customPrompts) { item in
                            JotHairlineDivider()
                                .padding(.leading, 16)

                            HStack(spacing: 10) {
                                JotMetaChip(item.language.displayLabel, tint: JotTheme.indigo)
                                Text(item.text)
                                    .font(.system(size: 14.5))
                                    .foregroundStyle(JotTheme.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button(role: .destructive) {
                                    model.removeCustomPrompt(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13))
                                        .foregroundStyle(JotTheme.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                        }
                    }
                    .jotCard(padding: 0, cornerRadius: 16)
                }

                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Storage")
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        settingsRow("Sync Mode") {
                            JotMetaChip(
                                model.containerLocation.isICloud ? "iCloud Drive" : "Local Application Support",
                                systemImage: model.containerLocation.isICloud ? "icloud" : "internaldrive",
                                tint: model.containerLocation.isICloud ? JotTheme.accent : nil
                            )
                        }

                        JotHairlineDivider()
                            .padding(.leading, 16)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Container Path")
                                .font(.system(size: 14.5))
                                .foregroundStyle(JotTheme.textPrimary)
                            Text(model.containerLocation.rootURL.path)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(JotTheme.textSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)

                        #if os(macOS)
                        JotHairlineDivider()
                            .padding(.leading, 16)

                        HStack {
                            Button("Reveal Container in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([model.containerLocation.rootURL])
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(JotTheme.accent)
                            .buttonStyle(.plain)

                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        #endif
                    }
                    .jotCard(padding: 0, cornerRadius: 16)
                }
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(JotTheme.canvas.ignoresSafeArea())
        .navigationTitle("Settings")
    }

    private func settingsRow<Content: View>(_ title: String, @ViewBuilder trailing: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 14.5))
                .foregroundStyle(JotTheme.textPrimary)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func formatHour(_ hour: Int) -> String {
        let clamped = max(0, min(23, hour))
        return String(format: "%02d:00", clamped)
    }
}
