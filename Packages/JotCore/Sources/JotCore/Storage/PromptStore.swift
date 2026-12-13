import Foundation

public struct PromptStore: Sendable {
    public let rootURL: URL

    public var promptsDirectory: URL {
        rootURL.appendingPathComponent("prompts", isDirectory: true)
    }

    public var queueURL: URL {
        promptsDirectory.appendingPathComponent("queue.json")
    }

    public var customPromptsURL: URL {
        promptsDirectory.appendingPathComponent("custom.json")
    }

    public var scheduleURL: URL {
        promptsDirectory.appendingPathComponent("schedule.json")
    }

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    public func loadExternalQueue() -> PromptQueue? {
        guard let data = try? Data(contentsOf: queueURL) else {
            return nil
        }
        return try? JotJSONCodec.decode(PromptQueue.self, from: data)
    }

    public func saveExternalQueue(_ queue: PromptQueue) throws {
        try ensureDirectory()
        let data = try JotJSONCodec.encode(queue)
        try data.write(to: queueURL, options: [.atomic])
    }

    public func loadCustomPrompts() -> [PromptItem] {
        guard let data = try? Data(contentsOf: customPromptsURL) else {
            return []
        }
        return (try? JotJSONCodec.decode([PromptItem].self, from: data)) ?? []
    }

    public func saveCustomPrompts(_ prompts: [PromptItem]) throws {
        try ensureDirectory()
        let data = try JotJSONCodec.encode(prompts)
        try data.write(to: customPromptsURL, options: [.atomic])
    }

    public func loadSchedule() -> PromptSchedule? {
        guard let data = try? Data(contentsOf: scheduleURL) else {
            return nil
        }
        return try? JotJSONCodec.decode(PromptSchedule.self, from: data)
    }

    public func saveSchedule(_ schedule: PromptSchedule, timeZone: TimeZone = .current) throws {
        try ensureDirectory()
        let data = try JotJSONCodec.encode(schedule, timeZone: timeZone)
        try data.write(to: scheduleURL, options: [.atomic])
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: promptsDirectory, withIntermediateDirectories: true)
    }
}
