#if os(iOS)
import ActivityKit
import Foundation

public struct JotRecordingAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var isPaused: Bool
        public var startedAt: Date
        public var accumulatedSeconds: TimeInterval

        public init(isPaused: Bool, startedAt: Date, accumulatedSeconds: TimeInterval = 0) {
            self.isPaused = isPaused
            self.startedAt = startedAt
            self.accumulatedSeconds = accumulatedSeconds
        }
    }

    public var promptText: String?

    public init(promptText: String? = nil) {
        self.promptText = promptText
    }
}
#endif
