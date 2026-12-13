import Foundation

public enum CaptureKind: String, Codable, Sendable, CaseIterable {
    case voice
    case text
}

public struct Capture: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let kind: CaptureKind
    public let createdAt: Date
    public let timezone: String
    public let device: String
    public let promptID: String?
    public let promptText: String?
    public let promptLanguage: PromptLanguage?
    public let audioFilename: String?
    public let durationSeconds: Double?
    public let textBody: String?

    enum CodingKeys: String, CodingKey {
        case id
        case kind
        case createdAt = "created_at"
        case timezone
        case device
        case promptID = "prompt_id"
        case promptText = "prompt_text"
        case promptLanguage = "prompt_language"
        case audioFilename = "audio_filename"
        case durationSeconds = "duration_seconds"
        case textBody = "text_body"
    }

    public init(
        id: UUID = UUID(),
        kind: CaptureKind,
        createdAt: Date = Date(),
        timezone: String = TimeZone.current.identifier,
        device: String = DeviceContext.currentDeviceName(),
        promptID: String? = nil,
        promptText: String? = nil,
        promptLanguage: PromptLanguage? = nil,
        audioFilename: String? = nil,
        durationSeconds: Double? = nil,
        textBody: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.createdAt = createdAt
        self.timezone = timezone
        self.device = device
        self.promptID = promptID
        self.promptText = promptText
        self.promptLanguage = promptLanguage
        self.audioFilename = audioFilename
        self.durationSeconds = durationSeconds
        self.textBody = textBody
    }
}

public enum DeviceContext {
    public static func currentDeviceName() -> String {
        #if os(macOS)
        return "Mac"
        #elseif os(watchOS)
        return "Apple Watch"
        #elseif os(iOS)
        return "iPhone"
        #else
        return "Apple Device"
        #endif
    }
}

public enum JotJSONCodec {
    public static func encodeCapture(_ capture: Capture) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let tz = TimeZone(identifier: capture.timezone) ?? TimeZone.current
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatISO8601(date, timeZone: tz))
        }
        return try encoder.encode(capture)
    }

    public static func decodeCapture(from data: Data) throws -> Capture {
        let decoder = makeDecoder()
        return try decoder.decode(Capture.self, from: data)
    }

    public static func encode<T: Encodable>(_ value: T, timeZone: TimeZone = .current) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatISO8601(date, timeZone: timeZone))
        }
        return try encoder.encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = makeDecoder()
        return try decoder.decode(type, from: data)
    }

    public static func formatISO8601(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    public static func parseISO8601(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseISO8601(string) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO-8601 date string: \(string)"
                )
            }
            return date
        }
        return decoder
    }
}
