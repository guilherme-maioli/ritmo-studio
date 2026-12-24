import XCTest
@testable import RitmoCore

final class SiteTests: XCTestCase {
    func testKeepsOnlyTheSite() {
        let cases = [
            "https://web.whatsapp.com/": "web.whatsapp.com",
            "https://www.Example.com/private/page?q=secret#part": "example.com",
            "https://user:password@example.com:8443/x": "example.com",
            "http://example.com.": "example.com",
            "http://localhost:3000/a": "localhost",
            "https://xn--caf-dma.example/men%C3%BA": "xn--caf-dma.example",
        ]
        for (address, site) in cases { XCTAssertEqual(Site.name(fromAddress: address), site, address) }
    }

    func testIgnoresEverythingThatIsNotAWebPage() {
        for address in ["", "about:blank", "chrome://settings", "file:///Users/ana/photo.jpg", "favorites://",
                        "data:text/html,secret", "javascript:alert(1)", "https://", "http://[::1]/", "example.com/path"] {
            XCTAssertNil(Site.name(fromAddress: address), address)
        }
    }

    func testChangingSiteSplitsTheTime() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let whatsapp = AppRef(id: "com.google.Chrome", name: "Google Chrome", site: "web.whatsapp.com")
        let other = AppRef(id: "com.google.Chrome", name: "Google Chrome", site: "example.com")
        var tracker = Tracker()
        var segments: [Segment] = []
        for (second, app) in [(0.0, whatsapp), (15, whatsapp), (30, other), (45, other), (60, other)] {
            segments += tracker.sample(now: start.addingTimeInterval(second), app: app, idleSeconds: 0, busy: false)
        }
        segments += tracker.stop()
        XCTAssertEqual(segments.map(\.app.site), ["web.whatsapp.com", "example.com"])
        XCTAssertEqual(segments.map(\.duration), [30, 30])
    }
}
