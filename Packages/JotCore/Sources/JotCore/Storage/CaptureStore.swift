import Foundation

public enum CaptureStoreError: Error, LocalizedError, Equatable {
    case emptyText
    case missingAudioFile(URL)

    public var errorDescription: String? {
        switch self {
        case .emptyText:
            return "Cannot save an empty text capture."
        case .missingAudioFile(let url):
            return "Recording file not found at \(url.path)."
        }
    }
}

public struct CaptureStore: Sendable {
    public let rootURL: URL

    public var capturesDirectory: URL {
        rootURL.appendingPathComponent("captures", isDirectory: true)
    }

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    @discardableResult
    public func saveTextCapture(
        text: String,
        device: String = DeviceContext.currentDeviceName(),
        prompt: PromptItem? = nil,
        createdAt: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> Capture {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CaptureStoreError.emptyText
        }

        try ensureDirectory()
        let capture = Capture(
            id: UUID(),
            kind: .text,
            createdAt: createdAt,
            timezone: timeZone.identifier,
            device: device,
            promptID: prompt?.id,
            promptText: prompt?.text,
            promptLanguage: prompt?.language,
            audioFilename: nil,
            durationSeconds: nil,
            textBody: text
        )
        let data = try JotJSONCodec.encodeCapture(capture)
        try writeAtomically(data, to: metadataURL(for: capture.id))
        return capture
    }

    @discardableResult
    public func saveVoiceCapture(
        tempAudioURL: URL,
        durationSeconds: Double,
        device: String = DeviceContext.currentDeviceName(),
        prompt: PromptItem? = nil,
        createdAt: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> Capture {
        let fm = FileManager.default
        guard fm.fileExists(atPath: tempAudioURL.path) else {
            throw CaptureStoreError.missingAudioFile(tempAudioURL)
        }

        try ensureDirectory()
        let id = UUID()
        let audioFilename = "\(id.uuidString).m4a"
        let destinationAudioURL = capturesDirectory.appendingPathComponent(audioFilename)

        if fm.fileExists(atPath: destinationAudioURL.path) {
            try fm.removeItem(at: destinationAudioURL)
        }
        try fm.copyItem(at: tempAudioURL, to: destinationAudioURL)

        let capture = Capture(
            id: id,
            kind: .voice,
            createdAt: createdAt,
            timezone: timeZone.identifier,
            device: device,
            promptID: prompt?.id,
            promptText: prompt?.text,
            promptLanguage: prompt?.language,
            audioFilename: audioFilename,
            durationSeconds: durationSeconds,
            textBody: nil
        )
        let data = try JotJSONCodec.encodeCapture(capture)
        // Write audio first, then metadata JSON atomically so watchers always see complete captures.
        try writeAtomically(data, to: metadataURL(for: id))
        return capture
    }

    @discardableResult
    public func importTransferredCapture(_ capture: Capture, audioURL sourceAudioURL: URL) throws -> Capture {
        let fm = FileManager.default
        if let existing = try loadCapture(id: capture.id) {
            return existing
        }
        guard fm.fileExists(atPath: sourceAudioURL.path) else {
            throw CaptureStoreError.missingAudioFile(sourceAudioURL)
        }

        try ensureDirectory()
        let audioFilename = capture.audioFilename ?? "\(capture.id.uuidString).m4a"
        let destinationAudioURL = capturesDirectory.appendingPathComponent(audioFilename)
        if fm.fileExists(atPath: destinationAudioURL.path) {
            try fm.removeItem(at: destinationAudioURL)
        }
        try fm.copyItem(at: sourceAudioURL, to: destinationAudioURL)

        let normalizedCapture = Capture(
            id: capture.id,
            kind: .voice,
            createdAt: capture.createdAt,
            timezone: capture.timezone,
            device: capture.device,
            promptID: capture.promptID,
            promptText: capture.promptText,
            promptLanguage: capture.promptLanguage,
            audioFilename: audioFilename,
            durationSeconds: capture.durationSeconds,
            textBody: nil
        )
        let data = try JotJSONCodec.encodeCapture(normalizedCapture)
        try writeAtomically(data, to: metadataURL(for: normalizedCapture.id))
        return normalizedCapture
    }

    public func loadAllCaptures() throws -> [Capture] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: capturesDirectory.path) else {
            return []
        }

        let urls = try fm.contentsOfDirectory(
            at: capturesDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )

        var captures: [Capture] = []
        for url in urls where url.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: url),
                  let capture = try? JotJSONCodec.decodeCapture(from: data) else {
                continue
            }
            captures.append(capture)
        }

        return captures.sorted { $0.createdAt > $1.createdAt }
    }

    public func loadCapture(id: UUID) throws -> Capture? {
        let url = metadataURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data = try Data(contentsOf: url)
        return try JotJSONCodec.decodeCapture(from: data)
    }

    public func deleteCapture(id: UUID) throws {
        let fm = FileManager.default
        let jsonURL = metadataURL(for: id)
        if let capture = try? loadCapture(id: id), let audioURL = audioURL(for: capture) {
            if fm.fileExists(atPath: audioURL.path) {
                try fm.removeItem(at: audioURL)
            }
        } else {
            let fallbackAudio = capturesDirectory.appendingPathComponent("\(id.uuidString).m4a")
            if fm.fileExists(atPath: fallbackAudio.path) {
                try fm.removeItem(at: fallbackAudio)
            }
        }
        if fm.fileExists(atPath: jsonURL.path) {
            try fm.removeItem(at: jsonURL)
        }
    }

    public func audioURL(for capture: Capture) -> URL? {
        guard let audioFilename = capture.audioFilename, !audioFilename.isEmpty else {
            return nil
        }
        return capturesDirectory.appendingPathComponent(audioFilename)
    }

    public func metadataURL(for id: UUID) -> URL {
        capturesDirectory.appendingPathComponent("\(id.uuidString).json")
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: capturesDirectory, withIntermediateDirectories: true)
    }

    private func writeAtomically(_ data: Data, to destination: URL) throws {
        try data.write(to: destination, options: [.atomic])
    }
}
