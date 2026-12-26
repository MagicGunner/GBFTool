import WebKit
import XCTest
@testable import GBFTool

final class GameSessionTests: XCTestCase {
    @MainActor
    func testNoEagerLoadOrPageCustomization() async {
        let store = WKWebsiteDataStore.nonPersistent()
        let session = GameSession(store: store)
        let page = session.main
        XCTAssertTrue(session.current === page)
        XCTAssertNil(page.url)
        XCTAssertTrue((page.customUserAgent ?? "").isEmpty)
        XCTAssertFalse(page.isLoading)
        XCTAssertFalse(page.isInspectable)
        XCTAssertTrue(page.configuration.websiteDataStore === store)
        XCTAssertTrue(page.configuration.userContentController.userScripts.isEmpty)
        XCTAssertTrue(store.proxyConfigurations.isEmpty)
        XCTAssertFalse(page.configuration.preferences.javaScriptCanOpenWindowsAutomatically)
        session.finish()
    }

    @MainActor
    func testDefaultStoreIsPersistentAndSharedWithCache() async {
        let session = GameSession()
        XCTAssertTrue(session.main.configuration.websiteDataStore.isPersistent)
        XCTAssertTrue(session.main.configuration.websiteDataStore === WKWebsiteDataStore.default())
    }
}
