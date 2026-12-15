import AVFoundation
import Foundation
import XCTest
@testable import JotCore

final class AudioRecoveryTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-audio-recovery-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testFinalizeValidCAFToM4A() throws {
        let cafURL = tempDir.appendingPathComponent("valid.caf")
        let m4aURL = tempDir.appendingPathComponent("valid.m4a")
        try writeValidPCMCAF(to: cafURL, durationSeconds: 1.0)

        let duration = try AudioFinalizer.finalizeCAFToM4A(from: cafURL, to: m4aURL)
        XCTAssertEqual(duration, 1.0, accuracy: 0.05)
        XCTAssertTrue(FileManager.default.fileExists(atPath: m4aURL.path))

        let reader = try AVAudioFile(forReading: m4aURL)
        XCTAssertGreaterThan(reader.length, 20_000)
    }

    func testRecoverCrashTruncatedCAFWithMinusOneChunkSize() throws {
        let recordingID = UUID()
        let cafURL = tempDir.appendingPathComponent("jot-rec-\(recordingID.uuidString).caf")
        let metaURL = AudioRecordingStorage.metadataURL(forAudioURL: cafURL)

        try writeCrashTruncatedPCMCAF(to: cafURL, sampleCount: 24_000)

        let prompt = PromptItem(
            id: "prompt-recovery-test",
            text: "What mattered today?",
            language: .en,
            category: "reflection",
            source: .curated
        )
        let startedAt = Date(timeIntervalSince1970: 1_797_300_000)
        let metadata = ActiveRecordingMetadata(
            id: recordingID,
            audioFilename: cafURL.lastPathComponent,
            startedAt: startedAt,
            device: "Mac",
            timezone: "America/Argentina/Buenos_Aires",
            prompt: prompt,
            promptSlotID: "slot-42"
        )
        let metaData = try JotJSONCodec.encode(metadata, timeZone: TimeZone(identifier: "America/Argentina/Buenos_Aires")!)
        try metaData.write(to: metaURL, options: .atomic)

        let recovered = AudioRecoveryManager.recoverInterruptedRecordings(directory: tempDir)
        XCTAssertEqual(recovered.count, 1)

        let item = try XCTUnwrap(recovered.first)
        XCTAssertEqual(item.id, recordingID)
        XCTAssertEqual(item.durationSeconds, 1.0, accuracy: 0.05)
        XCTAssertEqual(item.device, "Mac")
        XCTAssertEqual(item.prompt, prompt)
        XCTAssertEqual(item.promptSlotID, "slot-42")
        XCTAssertEqual(Int(item.createdAt.timeIntervalSince1970), Int(startedAt.timeIntervalSince1970))

        let m4aReader = try AVAudioFile(forReading: item.audioURL)
        XCTAssertGreaterThan(m4aReader.length, 20_000)

        item.cleanupFiles()
        XCTAssertFalse(FileManager.default.fileExists(atPath: cafURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: metaURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: item.audioURL.path))
    }

    func testRecoverySkipsActiveURLAndDeletesTinyFiles() throws {
        let activeURL = tempDir.appendingPathComponent("jot-rec-\(UUID().uuidString).caf")
        try writeValidPCMCAF(to: activeURL, durationSeconds: 1.0)

        let tinyURL = tempDir.appendingPathComponent("jot-rec-\(UUID().uuidString).caf")
        try Data(repeating: 0, count: 128).write(to: tinyURL)

        let recovered = AudioRecoveryManager.recoverInterruptedRecordings(excluding: activeURL, directory: tempDir)
        XCTAssertTrue(recovered.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: activeURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: tinyURL.path))
    }

    private func writeValidPCMCAF(to url: URL, durationSeconds: Double) throws {
        let sampleRate: Double = 24_000
        let totalFrames = AVAudioFrameCount(sampleRate * durationSeconds)
        let format = try XCTUnwrap(AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: true
        ))
        let file = try AVAudioFile(
            forWriting: url,
            settings: format.settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames))
        buffer.frameLength = totalFrames
        let samples = try XCTUnwrap(buffer.int16ChannelData?[0])
        for i in 0..<Int(totalFrames) {
            samples[i] = Int16(sin(2.0 * Double.pi * 440.0 * Double(i) / sampleRate) * 12_000.0)
        }
        try file.write(from: buffer)
    }

    private func writeCrashTruncatedPCMCAF(to url: URL, sampleCount: Int) throws {
        var data = Data()
        // caff header: type("caff"), version(1), flags(0)
        data.append(contentsOf: Array("caff".utf8))
        appendBigEndian(&data, UInt16(1))
        appendBigEndian(&data, UInt16(0))

        // desc chunk (32 bytes)
        data.append(contentsOf: Array("desc".utf8))
        appendBigEndian(&data, Int64(32))
        appendBigEndian(&data, Double(24_000.0).bitPattern)
        data.append(contentsOf: Array("lpcm".utf8))
        appendBigEndian(&data, UInt32(2)) // kCAFLinearPCMFormatFlagIsLittleEndian
        appendBigEndian(&data, UInt32(2)) // bytesPerPacket
        appendBigEndian(&data, UInt32(1)) // framesPerPacket
        appendBigEndian(&data, UInt32(1)) // channelsPerFrame
        appendBigEndian(&data, UInt32(16)) // bitsPerChannel

        // data chunk with mChunkSize = -1 (unfinalized crash state) + mEditCount = 0
        data.append(contentsOf: Array("data".utf8))
        appendBigEndian(&data, Int64(-1))
        appendBigEndian(&data, UInt32(0))

        for i in 0..<sampleCount {
            let sample = Int16(sin(2.0 * Double.pi * 440.0 * Double(i) / 24_000.0) * 12_000.0)
            var le = sample.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        try data.write(to: url)
    }

    private func appendBigEndian<T: FixedWidthInteger>(_ data: inout Data, _ value: T) {
        var be = value.bigEndian
        withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
    }
}
