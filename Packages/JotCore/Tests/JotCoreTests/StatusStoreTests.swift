import Foundation
import XCTest
@testable import JotCore

final class StatusStoreTests: XCTestCase {
    private var tempRoot: URL!
    private var captureStore: CaptureStore!
    private var statusStore: StatusStore!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-status-tests-\(UUID().uuidString)", isDirectory: true)
        try ContainerLocator.ensureSubdirectories(at: tempRoot)
        captureStore = CaptureStore(rootURL: tempRoot)
        statusStore = StatusStore(rootURL: tempRoot)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testCaptureRecordDefaultsToPendingWithoutStatusSidecar() throws {
        let capture = try captureStore.saveTextCapture(text: "Quick note")
        let record = CaptureRecord(capture: capture, status: statusStore.loadStatus(id: capture.id))
        XCTAssertEqual(record.effectiveState, .pending)
        XCTAssertEqual(record.displayTitle, "Quick note")
    }

    func testWriteAndLoadImportedStatusOverridesDisplayTitle() throws {
        let capture = try captureStore.saveTextCapture(text: "Longer raw note")
        let status = ImportStatus(
            id: capture.id,
            state: .imported,
            importedAt: Date(),
            vaultPath: "journal/2026/12/2026-12-13 - Morning Walk.md",
            title: "Morning Walk",
            thingsTasksAdded: 2,
            needsAudioCheckCount: 1,
            error: nil
        )
        try statusStore.writeStatus(status)

        let all = statusStore.loadAllStatuses()
        let loaded = try XCTUnwrap(all[capture.id])
        XCTAssertEqual(loaded.state, .imported)
        XCTAssertEqual(loaded.thingsTasksAdded, 2)
        XCTAssertEqual(loaded.needsAudioCheckCount, 1)

        let record = CaptureRecord(capture: capture, status: loaded)
        XCTAssertEqual(record.effectiveState, .imported)
        XCTAssertEqual(record.displayTitle, "Morning Walk")
    }

    func testClearFailedStatusRemovesOnlyFailedSidecar() throws {
        let capture = try captureStore.saveTextCapture(text: "Retryable entry")
        let failed = ImportStatus(id: capture.id, state: .failed, error: "Transcription timeout")
        try statusStore.writeStatus(failed)

        try statusStore.clearFailedStatus(id: capture.id)
        XCTAssertNil(statusStore.loadStatus(id: capture.id))
        XCTAssertNotNil(try captureStore.loadCapture(id: capture.id))

        let imported = ImportStatus(id: capture.id, state: .imported, title: "Done")
        try statusStore.writeStatus(imported)
        try statusStore.clearFailedStatus(id: capture.id)
        XCTAssertEqual(statusStore.loadStatus(id: capture.id)?.state, .imported)
    }
}
