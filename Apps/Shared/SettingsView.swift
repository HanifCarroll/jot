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
        Form {
            Section("Prompt Source") {
                Picker("Source Mode", selection: $model.settings.promptMode) {
                    ForEach(PromptMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                Picker("Prompt Language", selection: $model.settings.languagePreference) {
                    ForEach(PromptLanguagePreference.allCases, id: \.self) { pref in
                        Text(pref.label).tag(pref)
                    }
                }
            }

            Section("Schedule") {
                Stepper(
                    "Prompts per day: \(model.settings.promptsPerDay)",
                    value: $model.settings.promptsPerDay,
                    in: 0...8
                )

                Stepper(
                    "Start hour: \(formatHour(model.settings.activeWindowStartHour))",
                    value: $model.settings.activeWindowStartHour,
                    in: 5...20
                )

                Stepper(
                    "End hour: \(formatHour(model.settings.activeWindowEndHour))",
                    value: $model.settings.activeWindowEndHour,
                    in: max(model.settings.activeWindowStartHour + 1, 8)...23
                )

                Stepper(
                    "Minimum gap: \(model.settings.minimumGapMinutes) min",
                    value: $model.settings.minimumGapMinutes,
                    in: 30...360,
                    step: 30
                )

                Toggle("Mute prompt notifications on this device", isOn: $model.settings.notificationsMutedOnThisDevice)

                HStack {
                    Text("Notifications")
                    Spacer()
                    if model.notificationPermissionGranted {
                        Label("Enabled", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Button("Enable Notifications") {
                            model.requestNotificationPermission()
                        }
                    }
                }

                Button("Regenerate Today's Schedule") {
                    model.regenerateTodaySchedule()
                }
            }

            if let slots = model.schedule?.slots, !slots.isEmpty {
                Section("Today's Scheduled Prompts") {
                    ForEach(slots) { slot in
                        HStack(alignment: .top, spacing: 10) {
                            Text(formatSlotTime(slot.effectiveFireDate))
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(slot.prompt.text)
                                    .font(.caption)
                                    .lineLimit(2)
                                Text(slotStatusLabel(slot))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section("Custom Prompts") {
                HStack {
                    TextField("Add a custom prompt...", text: $newPromptText)
                    Picker("", selection: $newPromptLanguage) {
                        Text("EN").tag(PromptLanguage.en)
                        Text("ES").tag(PromptLanguage.es)
                    }
                    .labelsHidden()
                    .frame(width: 72)

                    Button("Add") {
                        model.addCustomPrompt(text: newPromptText, language: newPromptLanguage)
                        newPromptText = ""
                    }
                    .disabled(newPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                ForEach(model.customPrompts) { item in
                    HStack {
                        Text(item.language.displayLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(item.text)
                        Spacer()
                        Button(role: .destructive) {
                            model.removeCustomPrompt(id: item.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Section("Storage") {
                LabeledContent("Sync Mode") {
                    Text(model.containerLocation.isICloud ? "iCloud Drive" : "Local Application Support")
                }
                LabeledContent("Container Path") {
                    Text(model.containerLocation.rootURL.path)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
                #if os(macOS)
                Button("Reveal Container in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([model.containerLocation.rootURL])
                }
                #endif
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private func formatHour(_ hour: Int) -> String {
        let clamped = max(0, min(23, hour))
        return String(format: "%02d:00", clamped)
    }

    private func formatSlotTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }

    private func slotStatusLabel(_ slot: ScheduledPromptSlot) -> String {
        if slot.answeredAt != nil {
            return "Answered"
        }
        if slot.dismissedAt != nil {
            return "Dismissed"
        }
        if let snoozed = slot.snoozedUntil, snoozed > slot.scheduledAt {
            return "Snoozed until \(formatSlotTime(snoozed))"
        }
        return slot.effectiveFireDate <= Date() ? "Active / Delivered" : "Scheduled"
    }
}
