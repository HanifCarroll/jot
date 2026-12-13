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
            enabledCategories: ["reflection"]
        )
        let pool = provider.availablePrompts(settings: settings)

        XCTAssertFalse(pool.contains(where: { $0.id == "ext-1" }))
        XCTAssertTrue(pool.contains(where: { $0.id == "custom-1" }))
        XCTAssertTrue(pool.allSatisfy { $0.language == .en })
        XCTAssertTrue(pool.filter { $0.source == .curated }.allSatisfy { $0.category == "reflection" })
    }
}
