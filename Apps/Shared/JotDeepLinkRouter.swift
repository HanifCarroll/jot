import Foundation
import JotCore
import Observation

@MainActor
@Observable
public final class JotDeepLinkRouter {
    public static let shared = JotDeepLinkRouter()

    public private(set) var pendingLink: JotDeepLink?

    private init() {}

    public func open(_ link: JotDeepLink) {
        pendingLink = link
    }

    public func handle(url: URL) {
        guard let link = JotDeepLink(url: url) else {
            return
        }
        pendingLink = link
    }

    @discardableResult
    public func consume() -> JotDeepLink? {
        defer { pendingLink = nil }
        return pendingLink
    }
}
