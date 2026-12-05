import Foundation
import XCTest
@testable import FocusPolicy

final class NavigationPolicyTests: XCTestCase {
    func testYouTubeShortsRoutes() {
        expect(.feature, on: .youtube, [
            "https://m.youtube.com/shorts", "https://www.youtube.com/shorts/abc?si=share",
            "https://www.youtube.com/feed/shorts", "https://youtube.com/@creator/shorts",
            "https://youtube.com/channel/UCabc/shorts/", "https://m.youtube.com/%73horts%2Fabc",
            "https://www.youtube.com/#/shorts/abc", "https://www.youtube.com/feed/x/../shorts"
        ])
    }

    func testSpotlightRoutes() {
        expect(.feature, on: .snapchat, [
            "https://www.snapchat.com/spotlight", "https://www.snapchat.com/en-US/spotlight/abc",
            "https://web.snapchat.com/spotlight/abc", "https://web.snapchat.com/#!/spotlight/abc",
            "https://www.snapchat.com/%2573potlight/abc", "https://web.snapchat.com/discover/spotlight"
        ])
    }

    func testWatchSearchChatAndAccountNavigation() {
        expect(.allow, on: .youtube, [
            "https://m.youtube.com/watch?v=abc", "https://m.youtube.com/results?search_query=shorts",
            "https://www.youtube.com/playlist?list=PLabc", "https://youtu.be/abc",
            "https://www.youtube.com/@shorts/videos", "https://consent.youtube.com/",
            "https://accounts.google.com/ServiceLogin", "https://consent.google.com/"
        ])
        expect(.allow, on: .snapchat, [
            "https://web.snapchat.com/", "https://web.snapchat.com/chat/abc?text=spotlight",
            "https://accounts.snapchat.com/accounts/login", "https://www.snapchat.com/web/"
        ])
    }

    func testOriginsAndAppEscapes() {
        expect(.outside, on: .youtube, [
            "https://m.youtube.com.evil.example/watch?v=abc", "https://evilyoutube.com/watch?v=abc",
            "https://m.youtube.com@evil.example/", "https://evil.example@m.youtube.com/watch?v=abc",
            "https://m.youtube.com:8443/", "https://m.youtube.com./", "http://m.youtube.com/",
            "youtube://watch?v=abc", "itms-apps://apps.apple.com/", "https://web.snapchat.com/"
        ])
        expect(.outside, on: .snapchat, [
            "https://web.snapchat.com.evil.example/chat", "https://accounts.snapchat.com@evil.example/",
            "snapchat://spotlight", "https://www.snapchat.com/add/foo", "https://www.youtube.com/"
        ])
    }

    func testPopupsAndFrames() {
        let watch = URL(string: "https://m.youtube.com/watch?v=abc")!
        XCTAssertEqual(NavigationPolicy.decide(watch, site: .youtube, target: .newWindow), .popup)
        XCTAssertEqual(NavigationPolicy.decide(nil, site: .snapchat, target: .newWindow), .popup)
        XCTAssertEqual(NavigationPolicy.decide(URL(string: "about:blank"), site: .youtube, target: .subframe), .allow)
        XCTAssertEqual(NavigationPolicy.decide(URL(string: "https://www.google.com/recaptcha/api2/anchor"), site: .youtube, target: .subframe), .allow)
        XCTAssertEqual(NavigationPolicy.decide(URL(string: "snapchat://chat"), site: .snapchat, target: .subframe), .outside)
        XCTAssertEqual(NavigationPolicy.decide(URL(string: "https://www.youtube.com/shorts/abc"), site: .youtube, target: .subframe), .feature)
    }

    private func expect(_ decision: NavigationPolicy.Decision, on site: FocusSite, _ urls: [String],
                        file: StaticString = #filePath, line: UInt = #line) {
        for address in urls {
            guard let url = URL(string: address) else { XCTFail(address, file: file, line: line); continue }
            XCTAssertEqual(NavigationPolicy.decide(url, site: site), decision, address, file: file, line: line)
        }
    }
}
