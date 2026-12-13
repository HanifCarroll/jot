import Foundation
import XCTest
@testable import JotCore

final class WatchTransferTests: XCTestCase {
    private var tempRoot: URL!
    private var queue: WatchPendingQueue!
    private var captureStore: CaptureStore!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-watch-tests-\(UUID().uuidString)", isDirectory: true)
        try ContainerLocator.ensureSubdirectories(at: tempRoot)
        queue = WatchPendingQueue(directoryURL: tempRoot.appendingPathComponent("pending_watch", isDirectory: true))
        captureStore = CaptureStore(rootURL: tempRoot)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testWatchQueueTransferMetadataAndIdempotentImport() throws {
        let tempAudio = tempRoot.appendingPathComponent("watch-rec.m4a")
        let audioData = Data("watch-audio-bytes".utf8)
        try audioData.write(to: tempAudio)

        let fixedDate = Date(timeIntervalSince1970: 1_797_185_000)
        let prompt = PromptItem(
            id: "watch-prompt-1",
            text: "What stood out on your walk?",
            language: .en,
            category: "life",
            source: .curated
        )

        let enqueued = try queue.enqueueVoiceCapture(
            tempAudioURL: tempAudio,
            durationSeconds: 19.2,
            prompt: prompt,
            createdAt: fixedDate
        )
        XCTAssertEqual(enqueued.capture.device, "Apple Watch")
        XCTAssertEqual(queue.listPending().count, 1)

        let metadata = try WatchTransferPayload(capture: enqueued.capture).toTransferMetadata()
        let decodedPayload = try WatchTransferPayload(transferMetadata: metadata)
        XCTAssertEqual(decodedPayload.capture, enqueued.capture)

        let imported = try captureStore.importTransferredCapture(decodedPayload.capture, audioURL: enqueued.audioURL)
        XCTAssertEqual(imported.id, enqueued.capture.id)
        XCTAssertEqual(imported.device, "Apple Watch")
        XCTAssertEqual(imported.promptID, "watch-prompt-1")
        XCTAssertEqual(imported.createdAt, fixedDate)

        let storedAudio = try XCTUnwrap(captureStore.audioURL(for: imported))
        XCTAssertEqual(try Data(contentsOf: storedAudio), audioData)

        // Idempotent second import keeps the existing record untouched.
        let duplicate = try captureStore.importTransferredCapture(decodedPayload.capture, audioURL: enqueued.audioURL)
        XCTAssertEqual(duplicate, imported)

        try queue.markTransferred(id: enqueued.capture.id)
        XCTAssertTrue(queue.listPending().isEmpty)
    }
}
