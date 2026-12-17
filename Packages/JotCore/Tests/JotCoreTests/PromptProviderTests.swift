import Foundation
import XCTest
@testable import JotCore

final class PromptProviderTests: XCTestCase {
    private var tempRoot: URL!
    private var promptStore: PromptStore!
    private var provider: PromptProvider!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-prompt-provider-tests-\(UUID().uuidString)", isDirectory: true)
        try ContainerLocator.ensureSubdirectories(at: tempRoot)
        promptStore = PromptStore(rootURL: tempRoot)
        provider = PromptProvider(promptStore: promptStore)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testExternalFirstUsesExternalQueueThenFallsBackToCurated() throws {
        let external = [
            PromptItem(id: "ext-1", text: "External EN", language: .en, category: "life", source: .external),
            PromptItem(id: "ext-2", text: "External ES", language: .es, category: "life", source: .external)
        ]
        try promptStore.saveExternalQueue(PromptQueue(prompts: external))

        let mixedSettings = JotSettings(promptMode: .externalFirst, languagePreference: .mixedEnglishSpanish)
        let pool = provider.availablePrompts(settings: mixedSettings)
        XCTAssertEqual(Set(pool.map(\.id)), ["ext-1", "ext-2"])

        let enOnly = JotSettings(promptMode: .externalFirst, languagePreference: .englishOnly)
        XCTAssertEqual(provider.availablePrompts(settings: enOnly).map(\.id), ["ext-1"])

        // Exclude all external prompts -> falls back automatically to curated + custom
        let fallback = provider.availablePrompts(settings: mixedSettings, excludingIDs: ["ext-1", "ext-2"])
        XCTAssertFalse(fallback.isEmpty)
        XCTAssertTrue(fallback.allSatisfy { $0.source == .curated })
    }

    func testCuratedOnlyIgnoresExternalAndRespectsCategoriesAndCustomPrompts() throws {
        let external = [
            PromptItem(id: "ext-1", text: "Should be ignored", language: .en, category: "life", source: .external)
        ]
        try promptStore.saveExternalQueue(PromptQueue(prompts: external))

        let custom = [
            PromptItem(id: "custom-1", text: "My custom question", language: .en, category: "custom", source: .custom)
        ]
        try promptStore.saveCustomPrompts(custom)

        let settings = JotSettings(
            promptMode: .curatedOnly,
            languagePreference: .englishOnly,
            enabledCategories: ["tensions"]
        )
        let pool = provider.availablePrompts(settings: settings)

        XCTAssertFalse(pool.contains(where: { $0.id == "ext-1" }))
        XCTAssertTrue(pool.contains(where: { $0.id == "custom-1" }))
        XCTAssertTrue(pool.allSatisfy { $0.language == .en })
        XCTAssertTrue(pool.filter { $0.source == .curated }.allSatisfy { $0.category == "tensions" })
    }

    func testBrowseablePromptsCombinesExternalCustomAndCuratedAndExcludesReservedIDs() throws {
        let external = [
            PromptItem(id: "ext-1", text: "External EN", language: .en, category: "life", source: .external),
            PromptItem(id: "ext-2", text: "External ES", language: .es, category: "life", source: .external),
            PromptItem(id: "dup-1", text: "External Duplicate", language: .en, category: "life", source: .external)
        ]
        try promptStore.saveExternalQueue(PromptQueue(prompts: external))

        let custom = [
            PromptItem(id: "custom-1", text: "Custom Question", language: .en, category: "custom", source: .custom),
            PromptItem(id: "dup-1", text: "Custom Duplicate", language: .en, category: "custom", source: .custom)
        ]
        try promptStore.saveCustomPrompts(custom)

        let settings = JotSettings(
            promptMode: .externalFirst,
            languagePreference: .englishOnly,
            enabledCategories: ["tensions"]
        )
        let reserved: Set<String> = ["ext-1", "curated-en-01"]
        let prompts = provider.browseablePrompts(settings: settings, excludingIDs: reserved)

        XCTAssertEqual(prompts.first?.id, "dup-1")
        XCTAssertEqual(prompts.first?.source, .external)
        XCTAssertEqual(prompts.filter { $0.id == "dup-1" }.count, 1)
        XCTAssertTrue(prompts.contains(where: { $0.id == "custom-1" }))
        XCTAssertTrue(prompts.contains(where: { $0.id == "curated-en-02" }))
        XCTAssertFalse(prompts.contains(where: { $0.id == "ext-2" }))
        XCTAssertFalse(prompts.contains(where: { reserved.contains($0.id) }))
        XCTAssertTrue(prompts.filter { $0.source == .curated }.allSatisfy { $0.category == "tensions" })

        let curatedOnly = JotSettings(promptMode: .curatedOnly, languagePreference: .mixedEnglishSpanish)
        let curatedOnlyPrompts = provider.browseablePrompts(settings: curatedOnly)
        XCTAssertFalse(curatedOnlyPrompts.contains(where: { $0.source == .external }))
        XCTAssertTrue(curatedOnlyPrompts.contains(where: { $0.id == "custom-1" }))
    }

    func testLegacyEnabledCategoriesMigrateToDefaults() throws {
        let legacyJSON = """
        {
          "promptMode": "externalFirst",
          "languagePreference": "mixedEnglishSpanish",
          "activeWindowStartHour": 9,
          "activeWindowEndHour": 21,
          "promptsPerDay": 3,
          "minimumGapMinutes": 120,
          "notificationsMutedOnThisDevice": false,
          "enabledCategories": ["reflection", "life", "curiosity", "gratitude", "creativity", "relationships"]
        }
        """
        let decoded = try JSONDecoder().decode(JotSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.enabledCategories, JotSettings.defaultCategories)
    }
}
