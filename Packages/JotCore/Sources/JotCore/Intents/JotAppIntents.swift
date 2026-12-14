#if os(iOS)
import AppIntents
import Foundation

public struct JotCoreIntentsPackage: AppIntentsPackage {
    public init() {}
}

public struct RecordVoiceJotIntent: AudioRecordingIntent, LiveActivityIntent, ForegroundContinuableIntent {
    public static let title: LocalizedStringResource = "Record Voice Jot"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    @available(iOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public static let description = IntentDescription("Starts or stops recording a voice journal entry from the Lock Screen.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        do {
            try await JotBackgroundRecordingController.shared.toggleBackgroundRecording()
            return .result()
        } catch {
            if #available(iOS 26.0, *), systemContext.currentMode.canContinueInForeground {
                try await continueInForeground(alwaysConfirm: false)
                JotDeepLinkRouter.shared.open(.capture(mode: .voice, autoStart: true))
                return .result()
            }
            throw error
        }
    }
}

public struct StopVoiceJotIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Stop Voice Jot"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    @available(iOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public static let description = IntentDescription("Stops and saves the active voice journal recording.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        await JotBackgroundRecordingController.shared.stopAndSave()
        return .result()
    }
}

public struct TogglePauseJotRecordingIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Pause or Resume Jot Recording"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    @available(iOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public static let description = IntentDescription("Pauses or resumes the active voice journal recording.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        JotBackgroundRecordingController.shared.togglePauseRecording()
        return .result()
    }
}

public struct DiscardJotRecordingIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Discard Jot Recording"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .background }
    @available(iOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public static let description = IntentDescription("Discards the active voice journal recording.")
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        JotBackgroundRecordingController.shared.discardRecording()
        return .result()
    }
}

public struct CaptureTextJotIntent: AppIntent {
    public static let title: LocalizedStringResource = "Write Text Jot"
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { .foreground(.immediate) }
    @available(iOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public static let description = IntentDescription("Opens Jot ready to write a text journal entry.")
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        JotDeepLinkRouter.shared.open(.capture(mode: .text, autoStart: false))
        return .result()
    }
}
#endif
