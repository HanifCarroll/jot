import Foundation

public struct PromptProvider: Sendable {
    public let promptStore: PromptStore

    public init(promptStore: PromptStore) {
        self.promptStore = promptStore
    }

    public func availablePrompts(
        settings: JotSettings,
        excludingIDs: Set<String> = []
    ) -> [PromptItem] {
        let externalPrompts = settings.promptMode == .externalFirst
            ? (promptStore.loadExternalQueue()?.prompts ?? [])
            : []

        let filteredExternal = filter(externalPrompts, settings: settings, excludingIDs: excludingIDs, applyCategoryFilter: false)
        if !filteredExternal.isEmpty {
            return filteredExternal
        }

        let custom = promptStore.loadCustomPrompts()
        let combined = custom + CuratedPromptBank.all
        let filteredFallback = filter(combined, settings: settings, excludingIDs: excludingIDs, applyCategoryFilter: true)
        if !filteredFallback.isEmpty {
            return filteredFallback
        }

        // If excludingIDs exhausted everything, ignore exclusions rather than returning zero prompts.
        return filter(combined, settings: settings, excludingIDs: [], applyCategoryFilter: false)
    }

    public func browseablePrompts(
        settings: JotSettings,
        excludingIDs: Set<String> = []
    ) -> [PromptItem] {
        let externalPrompts = settings.promptMode == .externalFirst
            ? filter(promptStore.loadExternalQueue()?.prompts ?? [], settings: settings, excludingIDs: excludingIDs, applyCategoryFilter: false)
            : []
        let customAndCurated = filter(
            promptStore.loadCustomPrompts() + CuratedPromptBank.all,
            settings: settings,
            excludingIDs: excludingIDs,
            applyCategoryFilter: true
        )

        var seenIDs = Set<String>()
        var result: [PromptItem] = []
        for item in externalPrompts + customAndCurated where seenIDs.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }

    public func randomPrompt(
        settings: JotSettings,
        excludingIDs: Set<String> = []
    ) -> PromptItem? {
        var rng = SystemRandomNumberGenerator()
        return randomPrompt(settings: settings, excludingIDs: excludingIDs, using: &rng)
    }

    public func randomPrompt<R: RandomNumberGenerator>(
        settings: JotSettings,
        excludingIDs: Set<String> = [],
        using rng: inout R
    ) -> PromptItem? {
        let pool = availablePrompts(settings: settings, excludingIDs: excludingIDs)
        return pool.randomElement(using: &rng)
    }

    private func filter(
        _ prompts: [PromptItem],
        settings: JotSettings,
        excludingIDs: Set<String>,
        applyCategoryFilter: Bool
    ) -> [PromptItem] {
        prompts.filter { item in
            if excludingIDs.contains(item.id) {
                return false
            }
            if settings.languagePreference == .englishOnly && item.language != .en {
                return false
            }
            if applyCategoryFilter && item.source == .curated && !settings.enabledCategories.isEmpty {
                return settings.enabledCategories.contains(item.category)
            }
            return true
        }
    }
}
