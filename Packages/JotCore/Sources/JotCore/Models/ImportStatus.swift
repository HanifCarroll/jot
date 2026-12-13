import Foundation

public enum ImportState: String, Codable, Sendable, CaseIterable {
    case pending
    case importing
    case imported
    case failed
}

public struct ImportStatus: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let state: ImportState
    public let importedAt: Date?
    public let vaultPath: String?
    public let title: String?
    public let thingsTasksAdded: Int?
    public let needsAudioCheckCount: Int?
    public let error: String?

    enum CodingKeys: String, CodingKey {
        case id
        case state
        case importedAt = "imported_at"
        case vaultPath = "vault_path"
        case title
        case thingsTasksAdded = "things_tasks_added"
        case needsAudioCheckCount = "needs_audio_check_count"
        case error
    }

    public init(
        id: UUID,
        state: ImportState,
        importedAt: Date? = nil,
        vaultPath: String? = nil,
        title: String? = nil,
        thingsTasksAdded: Int? = nil,
        needsAudioCheckCount: Int? = nil,
        error: String? = nil
    ) {
        self.id = id
        self.state = state
        self.importedAt = importedAt
        self.vaultPath = vaultPath
        self.title = title
        self.thingsTasksAdded = thingsTasksAdded
        self.needsAudioCheckCount = needsAudioCheckCount
        self.error = error
    }
}

public struct CaptureRecord: Identifiable, Equatable, Sendable {
    public let capture: Capture
    public let status: ImportStatus?

    public var id: UUID { capture.id }

    public var effectiveState: ImportState {
        status?.state ?? .pending
    }

    public var displayTitle: String {
        if let title = status?.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        if capture.kind == .text, let body = capture.textBody {
            let trimmed = body
                .split(whereSeparator: \.isNewline)
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                return trimmed.count > 64 ? String(trimmed.prefix(61)) + "..." : trimmed
            }
        }
        if let prompt = capture.promptText, !prompt.isEmpty {
            return prompt.count > 64 ? String(prompt.prefix(61)) + "..." : prompt
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        if let tz = TimeZone(identifier: capture.timezone) {
            formatter.timeZone = tz
        }
        let prefix = capture.kind == .voice ? "Voice Note" : "Text Note"
        return "\(prefix) · \(formatter.string(from: capture.createdAt))"
    }

    public init(capture: Capture, status: ImportStatus? = nil) {
        self.capture = capture
        self.status = status
    }

    public func audioURL(in store: CaptureStore) -> URL? {
        store.audioURL(for: capture)
    }
}
