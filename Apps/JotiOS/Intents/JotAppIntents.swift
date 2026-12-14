import AppIntents
import JotCore

public struct RecordVoiceJotIntent: AudioRecordingIntent, LiveActivityIntent {
    public static let title: LocalizedStringResource = "Record Voice Jot"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    public static let description = IntentDescription("Starts or stops recording a voice journal entry from the Lock Screen.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        #if JOT_MAIN_APP
        try await JotAppModel.shared.toggleBackgroundVoiceRecording()
        #endif
        return .result()
    }
}

public struct StopVoiceJotIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Stop Voice Jot"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    public static let description = IntentDescription("Stops and saves the active voice journal recording.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        #if JOT_MAIN_APP
        let model = JotAppModel.shared
        await model.stopAndSaveVoiceCaptureAsync(
            prompt: model.engagedPromptSlot?.prompt,
            slotID: model.engagedPromptSlot?.id
        )
        #endif
        return .result()
    }
}

public struct TogglePauseJotRecordingIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Pause or Resume Jot Recording"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    public static let description = IntentDescription("Pauses or resumes the active voice journal recording.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        #if JOT_MAIN_APP
        JotAppModel.shared.togglePauseVoiceRecording()
        #endif
        return .result()
    }
}

public struct DiscardJotRecordingIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Discard Jot Recording"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    public static let description = IntentDescription("Discards the active voice journal recording.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        #if JOT_MAIN_APP
        JotAppModel.shared.discardVoiceRecording()
        #endif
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
