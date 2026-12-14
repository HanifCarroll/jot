#if os(iOS)
import ActivityKit
import Foundation

public enum RecordingLiveActivityError: Error, LocalizedError {
    case disabled

    public var errorDescription: String? {
        switch self {
        case .disabled:
            return "Live Activities are disabled for Jot."
        }
    }
}

@MainActor
public final class RecordingLiveActivityManager {
    public static let shared = RecordingLiveActivityManager()

    private init() {}

    public func start(promptText: String?, startedAt: Date) async throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            throw RecordingLiveActivityError.disabled
        }

        for existing in Activity<JotRecordingAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }

        let attributes = JotRecordingAttributes(promptText: promptText)
        let state = JotRecordingAttributes.ContentState(
            isPaused: false,
            startedAt: startedAt,
            accumulatedSeconds: 0
        )
        _ = try Activity<JotRecordingAttributes>.request(
            attributes: attributes,
            content: ActivityContent(state: state, staleDate: nil),
            pushType: nil
        )
    }

    public func update(isPaused: Bool, startedAt: Date, accumulatedSeconds: TimeInterval) async {
        let state = JotRecordingAttributes.ContentState(
            isPaused: isPaused,
            startedAt: startedAt,
            accumulatedSeconds: accumulatedSeconds
        )
        let content = ActivityContent(state: state, staleDate: nil)
        for activity in Activity<JotRecordingAttributes>.activities {
            await activity.update(content)
        }
    }

    public func end() async {
        for activity in Activity<JotRecordingAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
