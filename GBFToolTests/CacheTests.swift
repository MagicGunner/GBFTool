import WebKit
import XCTest
@testable import GBFTool

final class CacheTests: XCTestCase {
    @MainActor
    func testOnlyHTTPCachesAreManaged() async {
        XCTAssertEqual(BrowserCache.dataTypes, [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache])
    }

    @MainActor
    func testSiteNamesAreUniqueAndSorted() async {
        let names = BrowserCache.displayNames(["z.example", "a.example", "", "z.example"])
        XCTAssertEqual(names, ["a.example", "z.example"])
    }

    @MainActor
    func testCookieOnlySiteIsExcludedAndSurvivesClear() async throws {
        let store = WKWebsiteDataStore.nonPersistent()
        let cache = BrowserCache(store: store)
        let cookie = try XCTUnwrap(HTTPCookie(properties: [
            .domain: "account.example.org", .path: "/", .name: "session", .value: "test"
        ]))
        await store.httpCookieStore.setCookie(cookie)

        await cache.refresh()
        XCTAssertTrue(cache.domains.isEmpty)
        XCTAssertFalse(cache.isBusy)

        await cache.clear()
        let cookies = await store.httpCookieStore.allCookies()
        XCTAssertTrue(cookies.contains { $0.name == cookie.name && $0.value == cookie.value })
        XCTAssertTrue(cache.domains.isEmpty)
        XCTAssertFalse(cache.isBusy)
    }
}
