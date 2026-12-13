import Foundation
import XCTest
@testable import JotCore

final class DeepLinkTests: XCTestCase {
    func testDeepLinkRoundTripsAllRoutes() throws {
        let routes: [JotDeepLink] = [
            .capture(mode: .voice, autoStart: true),
            .capture(mode: .voice, autoStart: false),
            .capture(mode: .text, autoStart: false),
            .history,
            .settings
        ]

        for route in routes {
            let parsed = JotDeepLink(url: route.url)
            XCTAssertEqual(parsed, route)
        }
    }

    func testDeepLinkRejectsUnsupportedSchemesAndHosts() {
        XCTAssertNil(JotDeepLink(url: URL(string: "https://example.com/capture")!))
        XCTAssertNil(JotDeepLink(url: URL(string: "jot://unknown")!))
        XCTAssertNil(JotDeepLink(url: URL(string: "jot://")!))
    }
}
