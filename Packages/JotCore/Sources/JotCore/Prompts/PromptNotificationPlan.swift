import Foundation

public enum PromptNotificationIdentifiers {
    public static let categoryID = "JOT_PROMPT_CATEGORY"
    public static let requestPrefix = "jot-prompt-"
    public static let slotIDUserInfoKey = "slot_id"

    public static let recordVoiceActionID = "JOT_RECORD_VOICE"
    public static let writeTextActionID = "JOT_WRITE_TEXT"
    public static let snoozeActionID = "JOT_SNOOZE_30"
    public static let shuffleActionID = "JOT_SHUFFLE"
    public static let dismissActionID = "JOT_DISMISS"

    public static func requestIdentifier(for slotID: String) -> String {
        "\(requestPrefix)\(slotID)"
    }
}

public struct PlannedPromptNotification: Equatable, Sendable {
    public let identifier: String
    public let slotID: String
    public let promptID: String
    public let title: String
    public let body: String
    public let language: PromptLanguage
    public let fireDate: Date

    public init(
        identifier: String,
        slotID: String,
        promptID: String,
        title: String,
        body: String,
        language: PromptLanguage,
        fireDate: Date
    ) {
        self.identifier = identifier
        self.slotID = slotID
        self.promptID = promptID
        self.title = title
        self.body = body
        self.language = language
        self.fireDate = fireDate
    }
}

public enum PromptNotificationPlan {
    public static func build(
        schedule: PromptSchedule?,
        settings: JotSettings,
        now: Date = Date()
    ) -> [PlannedPromptNotification] {
        guard !settings.notificationsMutedOnThisDevice, let schedule else {
            return []
        }

        return schedule.slots
            .filter { !$0.isResolved && $0.effectiveFireDate > now }
            .sorted { $0.effectiveFireDate < $1.effectiveFireDate }
            .map { slot in
                let title = slot.prompt.language == .es ? "Pregunta de Jot" : "Jot Prompt"
                return PlannedPromptNotification(
                    identifier: PromptNotificationIdentifiers.requestIdentifier(for: slot.id),
                    slotID: slot.id,
                    promptID: slot.prompt.id,
                    title: title,
                    body: slot.prompt.text,
                    language: slot.prompt.language,
                    fireDate: slot.effectiveFireDate
                )
            }
    }

    public static func resolvedSlotIdentifiers(in schedule: PromptSchedule?) -> [String] {
        guard let schedule else { return [] }
        return schedule.slots
            .filter(\.isResolved)
            .map { PromptNotificationIdentifiers.requestIdentifier(for: $0.id) }
    }
}
