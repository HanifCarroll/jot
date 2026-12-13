import Foundation

public enum JotDeepLink: Equatable, Sendable {
    public static let scheme = "jot"

    case capture(mode: CaptureKind, autoStart: Bool)
    case history
    case settings

    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme

        switch self {
        case .capture(let mode, let autoStart):
            components.host = "capture"
            var queryItems = [URLQueryItem(name: "mode", value: mode.rawValue)]
            if autoStart {
                queryItems.append(URLQueryItem(name: "autostart", value: "1"))
            }
            components.queryItems = queryItems
        case .history:
            components.host = "history"
        case .settings:
            components.host = "settings"
        }

        return components.url ?? URL(string: "\(Self.scheme)://capture")!
    }

    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == Self.scheme,
              let host = components.host?.lowercased() else {
            return nil
        }

        switch host {
        case "capture":
            let modeValue = components.queryItems?.first(where: { $0.name == "mode" })?.value?.lowercased()
            let mode = modeValue.flatMap(CaptureKind.init(rawValue:)) ?? .voice
            let autoStartRaw = components.queryItems?.first(where: { $0.name == "autostart" })?.value?.lowercased()
            let autoStart = autoStartRaw == "1" || autoStartRaw == "true"
            self = .capture(mode: mode, autoStart: autoStart)
        case "history":
            self = .history
        case "settings":
            self = .settings
        default:
            return nil
        }
    }
}
