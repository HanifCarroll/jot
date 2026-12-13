import Foundation
import XCTest
@testable import JotCore

final class PromptNotificationPlanTests: XCTestCase {
    private func makePrompt(id: String, text: String, language: PromptLanguage) -> PromptItem {
        PromptItem(id: id, text: text, language: language, category: "life", source: .curated)
    }

    func testMutedDeviceReturnsEmptyPlan() {
        let now = Date(timeIntervalSince1970: 1_797_150_000)
        let slot = ScheduledPromptSlot(
            id: "slot-1",
            prompt: makePrompt(id: "p1", text: "Hello?", language: .en),
            scheduledAt: now.addingTimeInterval(3600)
        )
        let schedule = PromptSchedule(dayKey: "2026-12-13", updatedAt: now, slots: [slot])
        let settings = JotSettings(notificationsMutedOnThisDevice: true)

        XCTAssertTrue(PromptNotificationPlan.build(schedule: schedule, settings: settings, now: now).isEmpty)
    }

    func testBuildFiltersResolvedAndPastSlotsAndPreservesSnoozedFireDateAndLanguageTitle() {
        let now = Date(timeIntervalSince1970: 1_797_150_000)
        let pastSlot = ScheduledPromptSlot(
            id: "past",
            prompt: makePrompt(id: "p0", text: "Past", language: .en),
            scheduledAt: now.addingTimeInterval(-60)
        )
        let answeredSlot = ScheduledPromptSlot(
            id: "answered",
            prompt: makePrompt(id: "p1", text: "Answered", language: .en),
            scheduledAt: now.addingTimeInterval(1800),
            answeredAt: now
        )
        let dismissedSlot = ScheduledPromptSlot(
            id: "dismissed",
            prompt: makePrompt(id: "p2", text: "Dismissed", language: .en),
            scheduledAt: now.addingTimeInterval(2400),
            dismissedAt: now
        )
        let snoozedSlot = ScheduledPromptSlot(
            id: "snoozed",
            prompt: makePrompt(id: "p3", text: "¿Cómo estuvo tu mañana?", language: .es),
            scheduledAt: now.addingTimeInterval(-300),
            snoozedUntil: now.addingTimeInterval(1800)
        )
        let futureSlot = ScheduledPromptSlot(
            id: "future",
            prompt: makePrompt(id: "p4", text: "What energized you?", language: .en),
            scheduledAt: now.addingTimeInterval(7200)
        )

        let schedule = PromptSchedule(
            dayKey: "2026-12-13",
            updatedAt: now,
            slots: [futureSlot, pastSlot, answeredSlot, snoozedSlot, dismissedSlot]
        )

        let plan = PromptNotificationPlan.build(schedule: schedule, settings: JotSettings(), now: now)
        XCTAssertEqual(plan.map(\.slotID), ["snoozed", "future"])
        XCTAssertEqual(plan[0].title, "Pregunta de Jot")
        XCTAssertEqual(plan[0].fireDate, snoozedSlot.snoozedUntil)
        XCTAssertEqual(plan[0].identifier, "jot-prompt-snoozed")
        XCTAssertEqual(plan[1].title, "Jot Prompt")
        XCTAssertEqual(plan[1].fireDate, futureSlot.scheduledAt)

        let resolvedIDs = PromptNotificationPlan.resolvedSlotIdentifiers(in: schedule)
        XCTAssertEqual(Set(resolvedIDs), ["jot-prompt-answered", "jot-prompt-dismissed"])
    }
}
