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
        XCTAssertEqual(record.readableContent, "Quick note")
        XCTAssertEqual(record.createdTasks, [])
    }

    func testWriteAndLoadImportedStatusOverridesDisplayTitleTranscriptAndCreatedTasks() throws {
        let fixedDate = Date(timeIntervalSince1970: 1_765_800_000)
        let capture = Capture(
            kind: .voice,
            createdAt: fixedDate,
            device: "iPhone",
            audioFilename: "demo.m4a",
            durationSeconds: 42.0
        )
        let tasks = [
            CreatedTask(title: "Draft a sitemap", neonPrompt: "Review the current homepage first."),
            CreatedTask(title: "Buy coffee"),
        ]
        let status = ImportStatus(
            id: capture.id,
            state: .imported,
            importedAt: fixedDate,
            vaultPath: "journal/2026/12/2026-12-13 - Morning Walk.md",
            title: "Morning Walk",
            thingsTasksAdded: 2,
            needsAudioCheckCount: 1,
            transcript: "Went for a long walk before breakfast.",
            createdTasks: tasks,
            error: nil
        )
        try statusStore.writeStatus(status)

        let all = statusStore.loadAllStatuses()
        let loaded = try XCTUnwrap(all[capture.id])
        XCTAssertEqual(loaded.state, .imported)
        XCTAssertEqual(loaded.thingsTasksAdded, 2)
        XCTAssertEqual(loaded.needsAudioCheckCount, 1)
        XCTAssertEqual(loaded.transcript, "Went for a long walk before breakfast.")
        XCTAssertEqual(loaded.createdTasks, tasks)

        let record = CaptureRecord(capture: capture, status: loaded)
        XCTAssertEqual(record.effectiveState, .imported)
        XCTAssertEqual(record.displayTitle, "Morning Walk")
        XCTAssertEqual(record.readableContent, "Went for a long walk before breakfast.")
        XCTAssertEqual(record.createdTasks, tasks)

        let encodedRecords = try JotJSONCodec.encode([record])
        let decodedRecords = try JotJSONCodec.decode([CaptureRecord].self, from: encodedRecords)
        XCTAssertEqual(decodedRecords, [record])

        let watchEntry = WatchHistoryEntry(record: record)
        let encoded = try JotJSONCodec.encode([watchEntry])
        let decoded = try JotJSONCodec.decode([WatchHistoryEntry].self, from: encoded)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.id, capture.id)
        XCTAssertEqual(decoded.first?.title, "Morning Walk")
        XCTAssertEqual(decoded.first?.transcript, "Went for a long walk before breakfast.")
        XCTAssertEqual(decoded.first?.createdTasks, tasks)
    }

    func testLegacyStatusWithoutTranscriptOrCreatedTasksDecodesAsNil() throws {
        let id = UUID()
        let legacyJSON = """
        {
          "id": "\(id.uuidString)",
          "state": "imported",
          "title": "Legacy Note"
        }
        """
        let decoded = try JotJSONCodec.decode(ImportStatus.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.title, "Legacy Note")
        XCTAssertNil(decoded.transcript)
        XCTAssertNil(decoded.createdTasks)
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
