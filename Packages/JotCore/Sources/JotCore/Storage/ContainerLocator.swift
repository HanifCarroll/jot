import Foundation

public struct ContainerLocation: Equatable, Sendable {
    public let rootURL: URL
    public let isICloud: Bool
    public let containerIdentifier: String?

    public init(rootURL: URL, isICloud: Bool, containerIdentifier: String?) {
        self.rootURL = rootURL
        self.isICloud = isICloud
        self.containerIdentifier = containerIdentifier
    }
}

public enum ContainerLocator {
    public static func resolveContainer(
        containerIdentifier: String? = configuredContainerIdentifier(),
        fileManager: FileManager = .default
    ) throws -> ContainerLocation {
        if let containerIdentifier,
           !containerIdentifier.isEmpty,
           let ubiquityURL = fileManager.url(forUbiquityContainerIdentifier: containerIdentifier) {
            let docsURL = ubiquityURL.appendingPathComponent("Documents", isDirectory: true)
            try ensureSubdirectories(at: docsURL, fileManager: fileManager)
            return ContainerLocation(
                rootURL: docsURL,
                isICloud: true,
                containerIdentifier: containerIdentifier
            )
        }

        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let localRoot = appSupport
            .appendingPathComponent("Jot", isDirectory: true)
            .appendingPathComponent("Container", isDirectory: true)
        try ensureSubdirectories(at: localRoot, fileManager: fileManager)
        return ContainerLocation(
            rootURL: localRoot,
            isICloud: false,
            containerIdentifier: containerIdentifier
        )
    }

    public static func ensureSubdirectories(at rootURL: URL, fileManager: FileManager = .default) throws {
        for folder in ["captures", "status", "prompts"] {
            let folderURL = rootURL.appendingPathComponent(folder, isDirectory: true)
            try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }
    }

    public static func configuredContainerIdentifier(bundle: Bundle = .main) -> String? {
        if let explicit = bundle.object(forInfoDictionaryKey: "JotICloudContainerIdentifier") as? String,
           !explicit.isEmpty,
           !explicit.contains("$(") {
            return explicit
        }
        return nil
    }
}
