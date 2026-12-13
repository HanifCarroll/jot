import Foundation

public enum WatchTransferError: Error, LocalizedError, Equatable {
    case missingMetadata
    case invalidMetadata

    public var errorDescription: String? {
        switch self {
        case .missingMetadata:
            return "Watch transfer metadata is missing."
        case .invalidMetadata:
            return "Watch transfer metadata could not be decoded."
        }
    }
}

public struct WatchTransferPayload: Codable, Equatable, Sendable {
    public static let metadataKey = "jot_capture_json"

    public let capture: Capture

    public init(capture: Capture) {
        self.capture = capture
    }

    public func toTransferMetadata() throws -> [String: Any] {
        let data = try JotJSONCodec.encodeCapture(capture)
        guard let json = String(data: data, encoding: .utf8) else {
            throw WatchTransferError.invalidMetadata
        }
        return [Self.metadataKey: json]
    }

    public init(transferMetadata: [String: Any]) throws {
        guard let json = transferMetadata[Self.metadataKey] as? String else {
            throw WatchTransferError.missingMetadata
        }
        guard let data = json.data(using: .utf8) else {
            throw WatchTransferError.invalidMetadata
        }
        let capture = try JotJSONCodec.decodeCapture(from: data)
        self.init(capture: capture)
    }
}

public struct WatchPendingQueue: Sendable {
    public let directoryURL: URL

    public init(directoryURL: URL = WatchPendingQueue.defaultDirectoryURL()) {
        self.directoryURL = directoryURL
    }

    public static func defaultDirectoryURL(fileManager: FileManager = .default) -> URL {
        let appSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.temporaryDirectory
        return appSupport
            .appendingPathComponent("Jot", isDirectory: true)
            .appendingPathComponent("pending_watch_transfers", isDirectory: true)
    }

    @discardableResult
    public func enqueueVoiceCapture(
        tempAudioURL: URL,
        durationSeconds: Double,
        prompt: PromptItem? = nil,
        createdAt: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> (capture: Capture, audioURL: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: tempAudioURL.path) else {
            throw CaptureStoreError.missingAudioFile(tempAudioURL)
        }

        try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let id = UUID()
        let audioFilename = "\(id.uuidString).m4a"
        let destinationAudioURL = directoryURL.appendingPathComponent(audioFilename)
        if fm.fileExists(atPath: destinationAudioURL.path) {
            try fm.removeItem(at: destinationAudioURL)
        }
        try fm.copyItem(at: tempAudioURL, to: destinationAudioURL)

        let capture = Capture(
            id: id,
            kind: .voice,
            createdAt: createdAt,
            timezone: timeZone.identifier,
            device: "Apple Watch",
            promptID: prompt?.id,
            promptText: prompt?.text,
            promptLanguage: prompt?.language,
            audioFilename: audioFilename,
            durationSeconds: durationSeconds,
            textBody: nil
        )
        let data = try JotJSONCodec.encodeCapture(capture)
        try data.write(to: metadataURL(for: id), options: [.atomic])
        return (capture, destinationAudioURL)
    }

    public func listPending() -> [(capture: Capture, audioURL: URL)] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directoryURL.path),
              let urls = try? fm.contentsOfDirectory(
                  at: directoryURL,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        var items: [(capture: Capture, audioURL: URL)] = []
        for url in urls where url.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: url),
                  let capture = try? JotJSONCodec.decodeCapture(from: data),
                  let filename = capture.audioFilename else {
                continue
            }
            let audioURL = directoryURL.appendingPathComponent(filename)
            guard fm.fileExists(atPath: audioURL.path) else {
                continue
            }
            items.append((capture, audioURL))
        }

        return items.sorted { $0.capture.createdAt < $1.capture.createdAt }
    }

    public func markTransferred(id: UUID) throws {
        let fm = FileManager.default
        let audioURL = directoryURL.appendingPathComponent("\(id.uuidString).m4a")
        let jsonURL = metadataURL(for: id)
        if fm.fileExists(atPath: audioURL.path) {
            try fm.removeItem(at: audioURL)
        }
        if fm.fileExists(atPath: jsonURL.path) {
            try fm.removeItem(at: jsonURL)
        }
    }

    private func metadataURL(for id: UUID) -> URL {
        directoryURL.appendingPathComponent("\(id.uuidString).json")
    }
}
