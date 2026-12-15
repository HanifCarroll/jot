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
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Prompt Source")
                        .padding(.horizontal, 2)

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

                        settingsRow("Prompt Language") {
                            Picker("", selection: $model.settings.languagePreference) {
                                ForEach(PromptLanguagePreference.allCases, id: \.self) { pref in
                                    Text(pref.label).tag(pref)
                                }
                            }
                            .labelsHidden()
                        }
                    }
                    .jotCard(padding: 0, cornerRadius: 10)
                }

                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Schedule")
                        .padding(.horizontal, 2)

                    VStack(spacing: 0) {
                        settingsRow("Prompts per day") {
                            Stepper(
                                "\(model.settings.promptsPerDay)",
                                value: $model.settings.promptsPerDay,
                                in: 0...8
                            )
                        }

                        JotHairlineDivider()

                        settingsRow("Start hour") {
                            Stepper(
                                formatHour(model.settings.activeWindowStartHour),
                                value: $model.settings.activeWindowStartHour,
                                in: 5...20
                            )
                        }

                        JotHairlineDivider()

                        settingsRow("End hour") {
                            Stepper(
                                formatHour(model.settings.activeWindowEndHour),
                                value: $model.settings.activeWindowEndHour,
                                in: max(model.settings.activeWindowStartHour + 1, 8)...23
                            )
                        }

                        JotHairlineDivider()

                        settingsRow("Minimum gap") {
                            Stepper(
                                "\(model.settings.minimumGapMinutes) min",
                                value: $model.settings.minimumGapMinutes,
                                in: 30...360,
                                step: 30
                            )
                        }

                        JotHairlineDivider()

                        settingsRow("Mute notifications on this device") {
                            Toggle("", isOn: $model.settings.notificationsMutedOnThisDevice)
                                .labelsHidden()
                                .tint(JotTheme.accent)
                        }

                        JotHairlineDivider()

                        settingsRow("Notifications") {
                            if model.notificationPermissionGranted {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(JotTheme.success)
                                        .frame(width: 6, height: 6)
                                    Text("Enabled")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(JotTheme.success)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(JotTheme.successSoft, in: Capsule())
                            } else {
                                Button("Enable Notifications") {
                                    model.requestNotificationPermission()
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(JotTheme.accent)
                                .buttonStyle(.plain)
                            }
                        }

                        JotHairlineDivider()

                        HStack {
                            Button("Regenerate Today's Schedule") {
                                model.regenerateTodaySchedule()
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(JotTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(JotTheme.border, lineWidth: 0.75)
                            )
                            .buttonStyle(.plain)

                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .jotCard(padding: 0, cornerRadius: 10)
                }

                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Custom Prompts")
                        .padding(.horizontal, 2)

                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            TextField("Add a custom prompt...", text: $newPromptText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13.5))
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
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        newPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                            ? JotTheme.borderStrong
                                            : JotTheme.accent,
                                        in: RoundedRectangle(cornerRadius: 6)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(newPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        ForEach(model.customPrompts) { item in
                            JotHairlineDivider()

                            HStack(spacing: 10) {
                                JotMetaChip(item.language.displayLabel, tint: JotTheme.accent)
                                Text(item.text)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(JotTheme.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button(role: .destructive) {
                                    model.removeCustomPrompt(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 12))
                                        .foregroundStyle(JotTheme.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }
                    .jotCard(padding: 0, cornerRadius: 10)
                }

                VStack(alignment: .leading, spacing: 8) {
                    JotSectionLabel("Storage")
                        .padding(.horizontal, 2)

                    VStack(spacing: 0) {
                        settingsRow("Sync Mode") {
                            JotMetaChip(
                                model.containerLocation.isICloud ? "iCloud Drive" : "Local Application Support",
                                systemImage: model.containerLocation.isICloud ? "icloud" : "internaldrive",
                                tint: model.containerLocation.isICloud ? JotTheme.accent : nil
                            )
                        }

                        JotHairlineDivider()

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Container Path")
                                .font(.system(size: 13.5))
                                .foregroundStyle(JotTheme.textPrimary)
                            Text(model.containerLocation.rootURL.path)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(JotTheme.textSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        #if os(macOS)
                        JotHairlineDivider()

                        HStack {
                            Button("Reveal Container in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([model.containerLocation.rootURL])
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(JotTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(JotTheme.border, lineWidth: 0.75)
                            )
                            .buttonStyle(.plain)

                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        #endif
                    }
                    .jotCard(padding: 0, cornerRadius: 10)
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
                .font(.system(size: 13.5))
                .foregroundStyle(JotTheme.textPrimary)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func formatHour(_ hour: Int) -> String {
        let clamped = max(0, min(23, hour))
        return String(format: "%02d:00", clamped)
    }
}
