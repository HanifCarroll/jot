import Foundation

public enum PromptLanguage: String, Codable, Sendable, CaseIterable {
    case en
    case es

    public var displayLabel: String {
        switch self {
        case .en: return "EN"
        case .es: return "ES"
        }
    }
}

public enum PromptSource: String, Codable, Sendable, CaseIterable {
    case external
    case curated
    case custom
}

public struct PromptItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let language: PromptLanguage
    public let category: String
    public let generatedAt: Date?
    public let source: PromptSource

    enum CodingKeys: String, CodingKey {
        case id
        case text
        case language
        case category
        case generatedAt = "generated_at"
        case source
    }

    public init(
        id: String,
        text: String,
        language: PromptLanguage,
        category: String,
        generatedAt: Date? = nil,
        source: PromptSource
    ) {
        self.id = id
        self.text = text
        self.language = language
        self.category = category
        self.generatedAt = generatedAt
        self.source = source
    }
}

public struct PromptQueue: Codable, Equatable, Sendable {
    public let updatedAt: Date
    public let prompts: [PromptItem]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case prompts
    }

    public init(updatedAt: Date = Date(), prompts: [PromptItem]) {
        self.updatedAt = updatedAt
        self.prompts = prompts
    }
}
