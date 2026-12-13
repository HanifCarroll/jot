import Foundation

public enum PromptMode: String, Codable, Sendable, CaseIterable {
    case externalFirst
    case curatedOnly

    public var label: String {
        switch self {
        case .externalFirst:
            return "External Feed (fallback to Curated)"
        case .curatedOnly:
            return "Curated Bank Only"
        }
    }
}

public enum PromptLanguagePreference: String, Codable, Sendable, CaseIterable {
    case mixedEnglishSpanish
    case englishOnly

    public var label: String {
        switch self {
        case .mixedEnglishSpanish:
            return "English + Spanish"
        case .englishOnly:
            return "English Only"
        }
    }
}

public struct JotSettings: Codable, Equatable, Sendable {
    public static let defaultCategories: Set<String> = [
        "reflection",
        "life",
        "curiosity",
        "gratitude",
        "creativity",
        "relationships"
    ]

    public var promptMode: PromptMode
    public var languagePreference: PromptLanguagePreference
    public var activeWindowStartHour: Int
    public var activeWindowEndHour: Int
    public var promptsPerDay: Int
    public var minimumGapMinutes: Int
    public var notificationsMutedOnThisDevice: Bool
    public var enabledCategories: Set<String>

    public init(
        promptMode: PromptMode = .externalFirst,
        languagePreference: PromptLanguagePreference = .mixedEnglishSpanish,
        activeWindowStartHour: Int = 9,
        activeWindowEndHour: Int = 21,
        promptsPerDay: Int = 3,
        minimumGapMinutes: Int = 120,
        notificationsMutedOnThisDevice: Bool = false,
        enabledCategories: Set<String> = JotSettings.defaultCategories
    ) {
        self.promptMode = promptMode
        self.languagePreference = languagePreference
        self.activeWindowStartHour = activeWindowStartHour
        self.activeWindowEndHour = activeWindowEndHour
        self.promptsPerDay = promptsPerDay
        self.minimumGapMinutes = minimumGapMinutes
        self.notificationsMutedOnThisDevice = notificationsMutedOnThisDevice
        self.enabledCategories = enabledCategories
    }
}
