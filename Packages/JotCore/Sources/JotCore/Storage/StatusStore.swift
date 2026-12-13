import Foundation

public struct StatusStore: Sendable {
    public let rootURL: URL

    public var statusDirectory: URL {
        rootURL.appendingPathComponent("status", isDirectory: true)
    }

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    public func statusURL(for id: UUID) -> URL {
        statusDirectory.appendingPathComponent("\(id.uuidString).json")
    }

    public func loadStatus(id: UUID) -> ImportStatus? {
        let url = statusURL(for: id)
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JotJSONCodec.decode(ImportStatus.self, from: data)
    }

    public func loadAllStatuses() -> [UUID: ImportStatus] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: statusDirectory.path),
              let urls = try? fm.contentsOfDirectory(
                  at: statusDirectory,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              ) else {
            return [:]
        }

        var map: [UUID: ImportStatus] = [:]
        for url in urls where url.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: url),
                  let status = try? JotJSONCodec.decode(ImportStatus.self, from: data) else {
                continue
            }
            map[status.id] = status
        }
        return map
    }

    public func writeStatus(_ status: ImportStatus) throws {
        try FileManager.default.createDirectory(at: statusDirectory, withIntermediateDirectories: true)
        let data = try JotJSONCodec.encode(status)
        try data.write(to: statusURL(for: status.id), options: [.atomic])
    }

    public func clearFailedStatus(id: UUID) throws {
        let fm = FileManager.default
        let url = statusURL(for: id)
        guard fm.fileExists(atPath: url.path) else {
            return
        }
        if let existing = loadStatus(id: id), existing.state == .failed {
            try fm.removeItem(at: url)
        }
    }

    public func deleteStatus(id: UUID) throws {
        let fm = FileManager.default
        let url = statusURL(for: id)
        if fm.fileExists(atPath: url.path) {
            try fm.removeItem(at: url)
        }
    }
}
