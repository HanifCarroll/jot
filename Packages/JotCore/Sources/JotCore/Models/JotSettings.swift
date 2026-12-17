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
        "tensions",
        "energy",
        "judgment",
        "blind spots"
    ]

    public var promptMode: PromptMode
    public var languagePreference: PromptLanguagePreference
    public var activeWindowStartHour: Int
    public var activeWindowEndHour: Int
    public var promptsPerDay: Int
    public var minimumGapMinutes: Int
    public var notificationsMutedOnThisDevice: Bool
    public var enabledCategories: Set<String>

    enum CodingKeys: String, CodingKey {
        case promptMode
        case languagePreference
        case activeWindowStartHour
        case activeWindowEndHour
        case promptsPerDay
        case minimumGapMinutes
        case notificationsMutedOnThisDevice
        case enabledCategories
    }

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

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.promptMode = try container.decodeIfPresent(PromptMode.self, forKey: .promptMode) ?? .externalFirst
        self.languagePreference = try container.decodeIfPresent(PromptLanguagePreference.self, forKey: .languagePreference) ?? .mixedEnglishSpanish
        self.activeWindowStartHour = try container.decodeIfPresent(Int.self, forKey: .activeWindowStartHour) ?? 9
        self.activeWindowEndHour = try container.decodeIfPresent(Int.self, forKey: .activeWindowEndHour) ?? 21
        self.promptsPerDay = try container.decodeIfPresent(Int.self, forKey: .promptsPerDay) ?? 3
        self.minimumGapMinutes = try container.decodeIfPresent(Int.self, forKey: .minimumGapMinutes) ?? 120
        self.notificationsMutedOnThisDevice = try container.decodeIfPresent(Bool.self, forKey: .notificationsMutedOnThisDevice) ?? false

        let decodedCategories = try container.decodeIfPresent(Set<String>.self, forKey: .enabledCategories) ?? Self.defaultCategories
        if !decodedCategories.isEmpty && decodedCategories.isDisjoint(with: Self.defaultCategories) {
            self.enabledCategories = Self.defaultCategories
        } else {
            self.enabledCategories = decodedCategories
        }
    }
}
