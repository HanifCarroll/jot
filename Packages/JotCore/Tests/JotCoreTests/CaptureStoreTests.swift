import Foundation
import XCTest
@testable import JotCore

final class CaptureStoreTests: XCTestCase {
    private var tempRoot: URL!
    private var store: CaptureStore!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-capture-tests-\(UUID().uuidString)", isDirectory: true)
        try ContainerLocator.ensureSubdirectories(at: tempRoot)
        store = CaptureStore(rootURL: tempRoot)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testSaveTextCapturePreservesVerbatimBodyAndLocalOffset() throws {
        let nyZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let fixedDate = Date(timeIntervalSince1970: 1_797_182_530) // 2026-12-13T17:22:10Z -> 12:22:10-05:00
        let prompt = PromptItem(
            id: "prompt-01",
            text: "What gave you energy today?",
            language: .en,
            category: "reflection",
            source: .curated
        )
        let body = "  Keep exact whitespace.\nSecond line!  "

        let saved = try store.saveTextCapture(
            text: body,
            device: "Mac",
            prompt: prompt,
            createdAt: fixedDate,
            timeZone: nyZone
        )

        XCTAssertEqual(saved.kind, .text)
        XCTAssertEqual(saved.textBody, body)
        XCTAssertEqual(saved.promptID, "prompt-01")
        XCTAssertEqual(saved.promptLanguage, .en)
        XCTAssertNil(saved.audioFilename)

        let rawJSON = try String(contentsOf: store.metadataURL(for: saved.id), encoding: .utf8)
        XCTAssertTrue(rawJSON.contains("\"created_at\" : \"2026-12-13T12:22:10-05:00\"") || rawJSON.contains("\"created_at\":\"2026-12-13T12:22:10-05:00\""))
        XCTAssertTrue(rawJSON.contains("\"text_body\""))

        let loaded = try store.loadCapture(id: saved.id)
        XCTAssertEqual(loaded, saved)
    }

    func testEmptyTextCaptureThrows() throws {
        XCTAssertThrowsError(try store.saveTextCapture(text: "   \n\t  ")) { error in
            XCTAssertEqual(error as? CaptureStoreError, .emptyText)
        }
    }

    func testSaveVoiceCaptureCopiesAudioBeforeMetadataAndDeletesBoth() throws {
        let tempAudio = tempRoot.appendingPathComponent("raw-recording.m4a")
        let audioBytes = Data("fake-m4a-audio-bytes".utf8)
        try audioBytes.write(to: tempAudio)

        let saved = try store.saveVoiceCapture(
            tempAudioURL: tempAudio,
            durationSeconds: 42.5,
            device: "iPhone"
        )

        XCTAssertEqual(saved.kind, .voice)
        XCTAssertEqual(saved.durationSeconds, 42.5)
        let savedAudioURL = try XCTUnwrap(store.audioURL(for: saved))
        XCTAssertTrue(FileManager.default.fileExists(atPath: savedAudioURL.path))
        XCTAssertEqual(try Data(contentsOf: savedAudioURL), audioBytes)

        try store.deleteCapture(id: saved.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: savedAudioURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.metadataURL(for: saved.id).path))
    }

    func testLoadAllCapturesSortsNewestFirstAndSkipsInvalidFiles() throws {
        let t1 = Date(timeIntervalSince1970: 1_797_100_000)
        let t2 = Date(timeIntervalSince1970: 1_797_200_000)
        let first = try store.saveTextCapture(text: "Older entry", createdAt: t1)
        let second = try store.saveTextCapture(text: "Newer entry", createdAt: t2)

        // Write an unrelated/invalid file inside captures/
        try Data("not json".utf8).write(to: store.capturesDirectory.appendingPathComponent("corrupt.json"))

        let loaded = try store.loadAllCaptures()
        XCTAssertEqual(loaded.map(\.id), [second.id, first.id])
    }
}
