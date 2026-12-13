import Foundation

public struct ScheduledPromptSlot: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var prompt: PromptItem
    public let scheduledAt: Date
    public var snoozedUntil: Date?
    public var answeredAt: Date?
    public var dismissedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case prompt
        case scheduledAt = "scheduled_at"
        case snoozedUntil = "snoozed_until"
        case answeredAt = "answered_at"
        case dismissedAt = "dismissed_at"
    }

    public var effectiveFireDate: Date {
        if let snoozedUntil, snoozedUntil > scheduledAt {
            return snoozedUntil
        }
        return scheduledAt
    }

    public var isResolved: Bool {
        answeredAt != nil || dismissedAt != nil
    }

    public init(
        id: String,
        prompt: PromptItem,
        scheduledAt: Date,
        snoozedUntil: Date? = nil,
        answeredAt: Date? = nil,
        dismissedAt: Date? = nil
    ) {
        self.id = id
        self.prompt = prompt
        self.scheduledAt = scheduledAt
        self.snoozedUntil = snoozedUntil
        self.answeredAt = answeredAt
        self.dismissedAt = dismissedAt
    }
}

public struct PromptSchedule: Codable, Equatable, Sendable {
    public let dayKey: String
    public var updatedAt: Date
    public var slots: [ScheduledPromptSlot]

    enum CodingKeys: String, CodingKey {
        case dayKey = "day_key"
        case updatedAt = "updated_at"
        case slots
    }

    public init(dayKey: String, updatedAt: Date = Date(), slots: [ScheduledPromptSlot]) {
        self.dayKey = dayKey
        self.updatedAt = updatedAt
        self.slots = slots
    }

    /// Returns the latest due slot that has not been answered or dismissed.
    /// Older unanswered slots are superseded once a newer slot becomes due.
    public func activeSlot(at now: Date = Date()) -> ScheduledPromptSlot? {
        let sorted = slots.sorted { $0.scheduledAt < $1.scheduledAt }
        guard let latestDue = sorted.last(where: { $0.scheduledAt <= now }) else {
            return nil
        }
        if latestDue.isResolved {
            return nil
        }
        if latestDue.effectiveFireDate > now {
            return nil
        }
        return latestDue
    }
}
