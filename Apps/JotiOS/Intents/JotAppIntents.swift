import AppIntents
import JotCore

public struct RecordVoiceJotIntent: AppIntent {
    public static let title: LocalizedStringResource = "Record Voice Jot"
    public static let description = IntentDescription("Opens Jot and starts recording a voice journal entry.")
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        JotDeepLinkRouter.shared.open(.capture(mode: .voice, autoStart: true))
        return .result()
    }
}

public struct CaptureTextJotIntent: AppIntent {
    public static let title: LocalizedStringResource = "Write Text Jot"
    public static let description = IntentDescription("Opens Jot ready to write a text journal entry.")
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        JotDeepLinkRouter.shared.open(.capture(mode: .text, autoStart: false))
        return .result()
    }
}

public struct JotShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordVoiceJotIntent(),
            phrases: [
                "Record a voice note in \(.applicationName)",
                "Start a voice journal in \(.applicationName)"
            ],
            shortTitle: "Record Voice Jot",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: CaptureTextJotIntent(),
            phrases: [
                "Write a note in \(.applicationName)",
                "Write a journal entry in \(.applicationName)"
            ],
            shortTitle: "Write Text Jot",
            systemImageName: "text.alignleft"
        )
    }
}
