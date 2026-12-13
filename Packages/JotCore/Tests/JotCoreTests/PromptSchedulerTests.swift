import Foundation
import XCTest
@testable import JotCore

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 1 : seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

final class PromptSchedulerTests: XCTestCase {
    private var tempRoot: URL!
    private var promptStore: PromptStore!
    private var scheduler: PromptScheduler!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-scheduler-tests-\(UUID().uuidString)", isDirectory: true)
        try ContainerLocator.ensureSubdirectories(at: tempRoot)
        promptStore = PromptStore(rootURL: tempRoot)
        scheduler = PromptScheduler(promptStore: promptStore)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testScheduleRespectsWindowCountAndMinimumGap() throws {
        let tz = TimeZone(secondsFromGMT: -3 * 3600)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 8, minute: 0))!

        let settings = JotSettings(
            promptMode: .curatedOnly,
            activeWindowStartHour: 9,
            activeWindowEndHour: 21,
            promptsPerDay: 3,
            minimumGapMinutes: 120
        )

        var rng = SeededGenerator(seed: 42)
        let schedule = try scheduler.ensureTodaySchedule(
            settings: settings,
            now: morning,
            timeZone: tz,
            using: &rng
        )

        XCTAssertEqual(schedule.dayKey, "2026-12-13")
        XCTAssertEqual(schedule.slots.count, 3)

        let times = schedule.slots.map(\.scheduledAt)
        XCTAssertEqual(times, times.sorted())

        for time in times {
            let hour = calendar.component(.hour, from: time)
            XCTAssertGreaterThanOrEqual(hour, 9)
            XCTAssertLessThanOrEqual(hour, 21)
        }

        for idx in 1..<times.count {
            let gap = times[idx].timeIntervalSince(times[idx - 1])
            XCTAssertGreaterThanOrEqual(gap, 120 * 60)
        }
    }

    func testActiveSlotSupersedesOlderUnansweredSlotsAndHandlesSnoozeAndShuffle() throws {
        let base = Date(timeIntervalSince1970: 1_797_150_000)
        let p1 = PromptItem(id: "p1", text: "First prompt", language: .en, category: "life", source: .curated)
        let p2 = PromptItem(id: "p2", text: "Second prompt", language: .en, category: "life", source: .curated)

        let slot1 = ScheduledPromptSlot(id: "s1", prompt: p1, scheduledAt: base.addingTimeInterval(3600))
        let slot2 = ScheduledPromptSlot(id: "s2", prompt: p2, scheduledAt: base.addingTimeInterval(3600 * 4))
        let schedule = PromptSchedule(dayKey: "2026-12-13", updatedAt: base, slots: [slot1, slot2])
        try promptStore.saveSchedule(schedule)

        // Before first slot
        XCTAssertNil(schedule.activeSlot(at: base))

        // After slot1, before slot2 -> slot1 active
        XCTAssertEqual(schedule.activeSlot(at: base.addingTimeInterval(3600 + 60))?.id, "s1")

        // Snooze slot1 by 30 minutes -> hidden until snooze elapses
        let snoozed = try XCTUnwrap(scheduler.snooze(slotID: "s1", byMinutes: 30, at: base.addingTimeInterval(3600 + 60)))
        XCTAssertNil(snoozed.activeSlot(at: base.addingTimeInterval(3600 + 120)))
        XCTAssertEqual(snoozed.activeSlot(at: base.addingTimeInterval(3600 + 60 + 1800))?.id, "s1")

        // Once slot2 is due, unanswered slot1 is superseded with no backlog
        XCTAssertEqual(snoozed.activeSlot(at: base.addingTimeInterval(3600 * 4 + 60))?.id, "s2")

        // Shuffle slot2 replaces its prompt
        var rng = SeededGenerator(seed: 99)
        let shuffled = try XCTUnwrap(scheduler.shuffle(slotID: "s2", settings: JotSettings(promptMode: .curatedOnly), using: &rng))
        XCTAssertNotEqual(shuffled.slots[1].prompt.id, "p2")

        // Answering slot2 clears activeSlot
        let answered = try XCTUnwrap(scheduler.markAnswered(slotID: "s2", at: base.addingTimeInterval(3600 * 4 + 120)))
        XCTAssertNil(answered.activeSlot(at: base.addingTimeInterval(3600 * 4 + 120)))
    }
}
