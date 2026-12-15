import AVFoundation
import Foundation

public struct ActiveRecordingMetadata: Codable, Equatable, Sendable {
    public let id: UUID
    public let audioFilename: String
    public let startedAt: Date
    public let device: String
    public let timezone: String
    public let prompt: PromptItem?
    public let promptSlotID: String?

    public init(
        id: UUID,
        audioFilename: String,
        startedAt: Date,
        device: String,
        timezone: String,
        prompt: PromptItem?,
        promptSlotID: String?
    ) {
        self.id = id
        self.audioFilename = audioFilename
        self.startedAt = startedAt
        self.device = device
        self.timezone = timezone
        self.prompt = prompt
        self.promptSlotID = promptSlotID
    }
}

public struct RecoveredRecording: Sendable {
    public let id: UUID
    public let audioURL: URL
    public let durationSeconds: TimeInterval
    public let createdAt: Date
    public let device: String
    public let timezone: String
    public let prompt: PromptItem?
    public let promptSlotID: String?
    public let sourceCAFURL: URL
    public let metadataURL: URL

    public init(
        id: UUID,
        audioURL: URL,
        durationSeconds: TimeInterval,
        createdAt: Date,
        device: String,
        timezone: String,
        prompt: PromptItem?,
        promptSlotID: String?,
        sourceCAFURL: URL,
        metadataURL: URL
    ) {
        self.id = id
        self.audioURL = audioURL
        self.durationSeconds = durationSeconds
        self.createdAt = createdAt
        self.device = device
        self.timezone = timezone
        self.prompt = prompt
        self.promptSlotID = promptSlotID
        self.sourceCAFURL = sourceCAFURL
        self.metadataURL = metadataURL
    }

    public func cleanupFiles() {
        let fm = FileManager.default
        try? fm.removeItem(at: audioURL)
        try? fm.removeItem(at: sourceCAFURL)
        try? fm.removeItem(at: metadataURL)
    }
}

public enum AudioRecoveryError: Error, LocalizedError, Sendable {
    case emptyAudio(URL)

    public var errorDescription: String? {
        switch self {
        case .emptyAudio(let url):
            return "No decodable audio frames found in \(url.lastPathComponent)."
        }
    }
}

public enum AudioRecordingStorage {
    public static func activeRecordingsDirectory(fileManager: FileManager = .default) -> URL {
        if let appSupport = try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            let dir = appSupport
                .appendingPathComponent("Jot", isDirectory: true)
                .appendingPathComponent("ActiveRecordings", isDirectory: true)
            if (try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)) != nil {
                return dir
            }
        }
        let fallback = fileManager.temporaryDirectory
            .appendingPathComponent("JotActiveRecordings", isDirectory: true)
        try? fileManager.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    public static func metadataURL(forAudioURL audioURL: URL) -> URL {
        audioURL.deletingPathExtension().appendingPathExtension("meta.json")
    }

    public static func finalizedM4AURL(forAudioURL audioURL: URL) -> URL {
        let stem = audioURL.deletingPathExtension().lastPathComponent
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("\(stem)-\(UUID().uuidString).recovered.m4a")
    }
}

public enum AudioFinalizer {
    public static func finalizeCAFToM4A(from cafURL: URL, to m4aURL: URL) throws -> TimeInterval {
        let fm = FileManager.default
        let parentDir = m4aURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: parentDir.path) {
            try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
        }
        if fm.fileExists(atPath: m4aURL.path) {
            try fm.removeItem(at: m4aURL)
        }

        let inputFile = try AVAudioFile(forReading: cafURL)
        let sampleRate = inputFile.fileFormat.sampleRate > 0 ? inputFile.fileFormat.sampleRate : 24_000
        let channels = max(1, Int(inputFile.fileFormat.channelCount))
        let outputSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: 64_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        var totalFrames: Int64 = 0
        do {
            // Keep outputFile inside an explicit scope so deinit flushes the M4A moov atom before returning.
            let outputFile = try AVAudioFile(
                forWriting: m4aURL,
                settings: outputSettings,
                commonFormat: inputFile.processingFormat.commonFormat,
                interleaved: inputFile.processingFormat.isInterleaved
            )
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: inputFile.processingFormat,
                frameCapacity: 4096
            ) else {
                throw AudioRecoveryError.emptyAudio(cafURL)
            }

            while true {
                buffer.frameLength = 0
                do {
                    try inputFile.read(into: buffer)
                } catch {
                    break
                }
                guard buffer.frameLength > 0 else {
                    break
                }
                try outputFile.write(from: buffer)
                totalFrames += Int64(buffer.frameLength)
            }
        }

        guard totalFrames > 0 else {
            try? fm.removeItem(at: m4aURL)
            throw AudioRecoveryError.emptyAudio(cafURL)
        }

        return Double(totalFrames) / sampleRate
    }
}

public enum AudioRecoveryManager {
    public static func recoverInterruptedRecordings(
        excluding activeURL: URL? = nil,
        directory: URL? = nil,
        minimumDuration: TimeInterval = 0.4,
        fileManager: FileManager = .default
    ) -> [RecoveredRecording] {
        let dir = directory ?? AudioRecordingStorage.activeRecordingsDirectory(fileManager: fileManager)
        guard fileManager.fileExists(atPath: dir.path),
              let contents = try? fileManager.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        let excludedPath = activeURL?.standardizedFileURL.path
        let cafFiles = contents
            .filter { $0.pathExtension.lowercased() == "caf" }
            .sorted { lhs, rhs in
                let lDate = (try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let rDate = (try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return lDate < rDate
            }

        var recovered: [RecoveredRecording] = []

        for cafURL in cafFiles {
            if let excludedPath, cafURL.standardizedFileURL.path == excludedPath {
                continue
            }

            let metaURL = AudioRecordingStorage.metadataURL(forAudioURL: cafURL)
            let metadata: ActiveRecordingMetadata? = {
                guard let data = try? Data(contentsOf: metaURL) else { return nil }
                return try? JotJSONCodec.decode(ActiveRecordingMetadata.self, from: data)
            }()

            let fileSize = (try? cafURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if fileSize <= 4096 {
                try? fileManager.removeItem(at: cafURL)
                try? fileManager.removeItem(at: metaURL)
                continue
            }

            let tempM4AURL = AudioRecordingStorage.finalizedM4AURL(forAudioURL: cafURL)
            do {
                let duration = try AudioFinalizer.finalizeCAFToM4A(from: cafURL, to: tempM4AURL)
                if duration < minimumDuration {
                    try? fileManager.removeItem(at: tempM4AURL)
                    try? fileManager.removeItem(at: cafURL)
                    try? fileManager.removeItem(at: metaURL)
                    continue
                }

                let fallbackDate =
                    (try? cafURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                    ?? (try? cafURL.resourceValues(forKeys: [.creationDateKey]).creationDate)
                    ?? Date()

                recovered.append(
                    RecoveredRecording(
                        id: metadata?.id ?? UUID(),
                        audioURL: tempM4AURL,
                        durationSeconds: duration,
                        createdAt: metadata?.startedAt ?? fallbackDate,
                        device: metadata?.device ?? DeviceContext.currentDeviceName(),
                        timezone: metadata?.timezone ?? TimeZone.current.identifier,
                        prompt: metadata?.prompt,
                        promptSlotID: metadata?.promptSlotID,
                        sourceCAFURL: cafURL,
                        metadataURL: metaURL
                    )
                )
            } catch {
                try? fileManager.removeItem(at: tempM4AURL)
                try? fileManager.removeItem(at: cafURL)
                try? fileManager.removeItem(at: metaURL)
            }
        }

        return recovered
    }
}
