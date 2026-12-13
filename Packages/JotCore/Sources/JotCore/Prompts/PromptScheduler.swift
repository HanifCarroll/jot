import Foundation

public struct PromptScheduler: Sendable {
    public let promptStore: PromptStore
    public let provider: PromptProvider

    public init(promptStore: PromptStore) {
        self.promptStore = promptStore
        self.provider = PromptProvider(promptStore: promptStore)
    }

    public static func dayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public func ensureTodaySchedule(
        settings: JotSettings,
        now: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> PromptSchedule {
        var rng = SystemRandomNumberGenerator()
        return try ensureTodaySchedule(settings: settings, now: now, timeZone: timeZone, using: &rng)
    }

    public func ensureTodaySchedule<R: RandomNumberGenerator>(
        settings: JotSettings,
        now: Date = Date(),
        timeZone: TimeZone = .current,
        using rng: inout R
    ) throws -> PromptSchedule {
        let key = Self.dayKey(for: now, timeZone: timeZone)
        if let existing = promptStore.loadSchedule(), existing.dayKey == key {
            return existing
        }

        let schedule = generateSchedule(
            for: now,
            settings: settings,
            timeZone: timeZone,
            using: &rng
        )
        try promptStore.saveSchedule(schedule, timeZone: timeZone)
        return schedule
    }

    public func generateSchedule<R: RandomNumberGenerator>(
        for date: Date,
        settings: JotSettings,
        timeZone: TimeZone = .current,
        using rng: inout R
    ) -> PromptSchedule {
        let key = Self.dayKey(for: date, timeZone: timeZone)
        let targetCount = max(0, settings.promptsPerDay)
        guard targetCount > 0 else {
            return PromptSchedule(dayKey: key, updatedAt: date, slots: [])
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let startOfDay = calendar.startOfDay(for: date)

        let startHour = max(0, min(23, settings.activeWindowStartHour))
        let endHour = max(startHour + 1, min(24, settings.activeWindowEndHour))
        let windowStartMinute = startHour * 60
        let windowEndMinute = endHour * 60
        let totalSpan = max(1, windowEndMinute - windowStartMinute)
        let minGap = max(1, settings.minimumGapMinutes)

        // Generate sorted random timestamps satisfying the minimum spacing.
        let maxPossibleCount = max(1, (totalSpan / minGap) + 1)
        let actualCount = min(targetCount, maxPossibleCount)
        let times = pickSpacedMinutes(
            count: actualCount,
            startMinute: windowStartMinute,
            endMinute: windowEndMinute,
            minimumGap: minGap,
            using: &rng
        )

        var usedIDs: Set<String> = []
        var slots: [ScheduledPromptSlot] = []
        for (index, minuteOfDay) in times.enumerated() {
            guard let scheduledAt = calendar.date(byAdding: .minute, value: minuteOfDay, to: startOfDay) else {
                continue
            }
            guard let prompt = provider.randomPrompt(settings: settings, excludingIDs: usedIDs, using: &rng) else {
                continue
            }
            usedIDs.insert(prompt.id)
            slots.append(
                ScheduledPromptSlot(
                    id: String(format: "%@-slot-%02d", key, index + 1),
                    prompt: prompt,
                    scheduledAt: scheduledAt
                )
            )
        }

        return PromptSchedule(dayKey: key, updatedAt: date, slots: slots)
    }

    public func markAnswered(
        slotID: String,
        at date: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> PromptSchedule? {
        guard var schedule = promptStore.loadSchedule(),
              let index = schedule.slots.firstIndex(where: { $0.id == slotID }) else {
            return nil
        }
        schedule.slots[index].answeredAt = date
        schedule.updatedAt = date
        try promptStore.saveSchedule(schedule, timeZone: timeZone)
        return schedule
    }

    public func dismiss(
        slotID: String,
        at date: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> PromptSchedule? {
        guard var schedule = promptStore.loadSchedule(),
              let index = schedule.slots.firstIndex(where: { $0.id == slotID }) else {
            return nil
        }
        schedule.slots[index].dismissedAt = date
        schedule.updatedAt = date
        try promptStore.saveSchedule(schedule, timeZone: timeZone)
        return schedule
    }

    public func snooze(
        slotID: String,
        byMinutes minutes: Int,
        at date: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> PromptSchedule? {
        guard var schedule = promptStore.loadSchedule(),
              let index = schedule.slots.firstIndex(where: { $0.id == slotID }) else {
            return nil
        }
        schedule.slots[index].snoozedUntil = date.addingTimeInterval(TimeInterval(minutes * 60))
        schedule.updatedAt = date
        try promptStore.saveSchedule(schedule, timeZone: timeZone)
        return schedule
    }

    public func shuffle(
        slotID: String,
        settings: JotSettings,
        at date: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> PromptSchedule? {
        var rng = SystemRandomNumberGenerator()
        return try shuffle(slotID: slotID, settings: settings, at: date, timeZone: timeZone, using: &rng)
    }

    public func shuffle<R: RandomNumberGenerator>(
        slotID: String,
        settings: JotSettings,
        at date: Date = Date(),
        timeZone: TimeZone = .current,
        using rng: inout R
    ) throws -> PromptSchedule? {
        guard var schedule = promptStore.loadSchedule(),
              let index = schedule.slots.firstIndex(where: { $0.id == slotID }) else {
            return nil
        }
        let excluded = Set(schedule.slots.map(\.prompt.id))
        if let replacement = provider.randomPrompt(settings: settings, excludingIDs: excluded, using: &rng) {
            schedule.slots[index].prompt = replacement
            schedule.updatedAt = date
            try promptStore.saveSchedule(schedule, timeZone: timeZone)
        }
        return schedule
    }

    private func pickSpacedMinutes<R: RandomNumberGenerator>(
        count: Int,
        startMinute: Int,
        endMinute: Int,
        minimumGap: Int,
        using rng: inout R
    ) -> [Int] {
        guard count > 0 else { return [] }
        let span = endMinute - startMinute
        let requiredSlack = span - (count - 1) * minimumGap
        if requiredSlack <= 0 {
            return (0..<count).map { startMinute + $0 * minimumGap }
        }

        // Draw `count` sorted offsets in [0, requiredSlack], then expand by index * minimumGap.
        // This guarantees both uniform coverage and exact minimum spacing in one pass.
        var offsets = (0..<count).map { _ in Int.random(in: 0...requiredSlack, using: &rng) }
        offsets.sort()
        return offsets.enumerated().map { idx, offset in
            startMinute + offset + idx * minimumGap
        }
    }
}
