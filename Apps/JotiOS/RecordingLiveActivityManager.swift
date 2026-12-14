#if os(iOS)
import ActivityKit
import Foundation
import JotCore

@MainActor
final class RecordingLiveActivityManager {
    static let shared = RecordingLiveActivityManager()

    private init() {}

    func start(promptText: String?, startedAt: Date) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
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
        _ = try? Activity<JotRecordingAttributes>.request(
            attributes: attributes,
            content: ActivityContent(state: state, staleDate: nil),
            pushType: nil
        )
    }

    func update(isPaused: Bool, startedAt: Date, accumulatedSeconds: TimeInterval) async {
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

    func end() async {
        for activity in Activity<JotRecordingAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
