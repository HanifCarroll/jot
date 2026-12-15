import Foundation

public enum ImportState: String, Codable, Sendable, CaseIterable {
    case pending
    case importing
    case imported
    case failed
}

public struct CreatedTask: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let title: String
    public let neonPrompt: String?

    public var id: String { title }

    enum CodingKeys: String, CodingKey {
        case title
        case neonPrompt = "neon_prompt"
    }

    public init(title: String, neonPrompt: String? = nil) {
        self.title = title
        self.neonPrompt = neonPrompt
    }
}

public struct ImportStatus: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let state: ImportState
    public let importedAt: Date?
    public let vaultPath: String?
    public let title: String?
    public let thingsTasksAdded: Int?
    public let needsAudioCheckCount: Int?
    public let transcript: String?
    public let createdTasks: [CreatedTask]?
    public let error: String?

    enum CodingKeys: String, CodingKey {
        case id
        case state
        case importedAt = "imported_at"
        case vaultPath = "vault_path"
        case title
        case thingsTasksAdded = "things_tasks_added"
        case needsAudioCheckCount = "needs_audio_check_count"
        case transcript
        case createdTasks = "created_tasks"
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
        transcript: String? = nil,
        createdTasks: [CreatedTask]? = nil,
        error: String? = nil
    ) {
        self.id = id
        self.state = state
        self.importedAt = importedAt
        self.vaultPath = vaultPath
        self.title = title
        self.thingsTasksAdded = thingsTasksAdded
        self.needsAudioCheckCount = needsAudioCheckCount
        self.transcript = transcript
        self.createdTasks = createdTasks
        self.error = error
    }
}

public struct CaptureRecord: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let capture: Capture
    public let status: ImportStatus?

    public var id: UUID { capture.id }

    public var effectiveState: ImportState {
        status?.state ?? .pending
    }

    public var readableContent: String? {
        if let transcript = status?.transcript?.trimmingCharacters(in: .whitespacesAndNewlines),
           !transcript.isEmpty {
            return transcript
        }
        if capture.kind == .text,
           let body = capture.textBody?.trimmingCharacters(in: .whitespacesAndNewlines),
           !body.isEmpty {
            return body
        }
        return nil
    }

    public var createdTasks: [CreatedTask] {
        status?.createdTasks ?? []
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

public struct WatchHistoryEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let kind: CaptureKind
    public let title: String
    public let createdAt: Date
    public let timezone: String
    public let device: String
    public let durationSeconds: Double?
    public let promptText: String?
    public let state: ImportState
    public let transcript: String?
    public let createdTasks: [CreatedTask]?

    enum CodingKeys: String, CodingKey {
        case id
        case kind
        case title
        case createdAt = "created_at"
        case timezone
        case device
        case durationSeconds = "duration_seconds"
        case promptText = "prompt_text"
        case state
        case transcript
        case createdTasks = "created_tasks"
    }

    public init(
        id: UUID,
        kind: CaptureKind,
        title: String,
        createdAt: Date,
        timezone: String,
        device: String,
        durationSeconds: Double? = nil,
        promptText: String? = nil,
        state: ImportState,
        transcript: String? = nil,
        createdTasks: [CreatedTask]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.createdAt = createdAt
        self.timezone = timezone
        self.device = device
        self.durationSeconds = durationSeconds
        self.promptText = promptText
        self.state = state
        self.transcript = transcript
        self.createdTasks = createdTasks
    }

    public init(record: CaptureRecord) {
        self.init(
            id: record.id,
            kind: record.capture.kind,
            title: record.displayTitle,
            createdAt: record.capture.createdAt,
            timezone: record.capture.timezone,
            device: record.capture.device,
            durationSeconds: record.capture.durationSeconds,
            promptText: record.capture.promptText,
            state: record.effectiveState,
            transcript: record.readableContent,
            createdTasks: record.status?.createdTasks
        )
    }

    public init(pendingCapture: Capture) {
        let pendingTitle: String
        if let prompt = pendingCapture.promptText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !prompt.isEmpty {
            pendingTitle = prompt.count > 64 ? String(prompt.prefix(61)) + "..." : prompt
        } else {
            pendingTitle = "Queued Voice Note"
        }
        self.init(
            id: pendingCapture.id,
            kind: pendingCapture.kind,
            title: pendingTitle,
            createdAt: pendingCapture.createdAt,
            timezone: pendingCapture.timezone,
            device: pendingCapture.device,
            durationSeconds: pendingCapture.durationSeconds,
            promptText: pendingCapture.promptText,
            state: .pending,
            transcript: nil,
            createdTasks: nil
        )
    }
}
