import Foundation
import XCTest
@testable import GBFTool

final class NavigationPolicyTests: XCTestCase {
    private func check(
        _ links: [String], _ expected: NavigationPolicy.Decision,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        for link in links {
            let url = try XCTUnwrap(URL(string: link), link, file: file, line: line)
            XCTAssertEqual(NavigationPolicy.decide(url), expected, link, file: file, line: line)
        }
    }

    func testGameAndSignInPages() throws {
        XCTAssertEqual(NavigationPolicy.homeURL.absoluteString, "https://game.granbluefantasy.jp/")
        XCTAssertEqual(NavigationPolicy.decide(NavigationPolicy.homeURL), .allow)
        try check([
            "HTTPS://GAME.GRANBLUEFANTASY.JP:443/#mypage",
            "https://news.game.granbluefantasy.jp/",
            "https://granbluefantasy.jp/",
            "https://www.granbluefantasy.jp/",
            "https://gbf.game.mbga.jp/",
            "https://sp.mbga.jp/",
            "https://ssl.sp.mbga.jp/",
            "https://SSL.SP.MBGA.JP:443/login?next=%2F",
            "https://id.mbga.jp/",
            "https://connect.mobage.jp/auth?next=https%3A%2F%2Fgame.granbluefantasy.jp",
            "https://accounts.dmm.com/",
            "https://login.gree.net/",
            "https://id.gree.net/",
            "https://link.gree.net/"
        ], .allow)
    }

    func testUntrustedPagesRequireConfirmation() throws {
        try check([
            "https://example.org/",
            "https://game.granbluefantasy.jp.example.org/",
            "https://fakegame.granbluefantasy.jp/",
            "https://game.granbluefantasy.jp./",
            "https://example.org/game.granbluefantasy.jp#https://connect.mobage.jp/",
            "https://example.org/?next=https://game.granbluefantasy.jp/",
            "https://example.connect.mobage.jp/",
            "https://another-game.game.mbga.jp/",
            "https://ssl.sp.mbga.jp.example.org/",
            "https://other.sp.mbga.jp/",
            "https://fakessl.sp.mbga.jp/",
            "https://unrelated.dmm.com/",
            "https://unrelated.gree.net/",
            "https://prd-game-a-granbluefantasy.akamaized.net/"
        ], .confirmExternal)
    }

    func testUnsafeOrAmbiguousURLsAreBlocked() throws {
        try check([
            "http://game.granbluefantasy.jp/",
            "http://ssl.sp.mbga.jp/",
            "https://ssl.sp.mbga.jp:8443/",
            "https://ssl.sp.mbga.jp@example.org/",
            "javascript:void(0)",
            "file:///tmp/page.html",
            "data:text/plain,test",
            "custom://game.granbluefantasy.jp/",
            "https:game.granbluefantasy.jp",
            "https:///game.granbluefantasy.jp/",
            "https://game.granbluefantasy.jp@example.org/",
            "https://user:pass@game.granbluefantasy.jp/",
            "https://@game.granbluefantasy.jp/",
            "https://game.granbluefantasy.jp:8443/",
            "https://example.org:80/",
            "https://game%2egranbluefantasy.jp/",
            "https://.game.granbluefantasy.jp/",
            "https://x..game.granbluefantasy.jp/"
        ], .block)
    }
}
