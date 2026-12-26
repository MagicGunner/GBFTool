import UIKit
import WebKit
import XCTest
@testable import GBFTool

final class GameSessionTests: XCTestCase {
    // UIKit ignores programmatic refreshes when the control is offscreen.
    @MainActor
    private func attach(_ session: GameSession) throws -> UIRefreshControl {
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        session.main.frame = window.bounds
        window.addSubview(session.main)
        session.main.layoutIfNeeded()
        return try XCTUnwrap(session.main.scrollView.refreshControl)
    }

    @MainActor
    func testPullBeforeFirstNavigationDoesNotStartARequest() throws {
        let session = GameSession(store: .nonPersistent())
        defer { session.main.removeFromSuperview() }
        let refresh = try attach(session)
        XCTAssertTrue(session.main.scrollView.alwaysBounceVertical)
        refresh.beginRefreshing()
        XCTAssertTrue(refresh.isRefreshing)
        refresh.sendActions(for: .valueChanged)
        XCTAssertFalse(refresh.isRefreshing)
        XCTAssertNil(session.main.url)
        XCTAssertFalse(session.main.isLoading)
    }

    @MainActor
    func testRefreshEndsOnTerminationAndClose() throws {
        let session = GameSession(store: .nonPersistent())
        defer { session.main.removeFromSuperview() }
        let refresh = try attach(session)
        refresh.beginRefreshing()
        XCTAssertTrue(refresh.isRefreshing)
        session.webViewWebContentProcessDidTerminate(session.main)
        XCTAssertFalse(refresh.isRefreshing)
        refresh.beginRefreshing()
        session.finish()
        XCTAssertFalse(refresh.isRefreshing)
    }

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
