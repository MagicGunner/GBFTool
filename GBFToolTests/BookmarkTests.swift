import XCTest
@testable import GBFTool

final class BookmarkTests: XCTestCase {
    func testTrackClampsDragAndPreservesRelativePosition() {
        let track = BarTrack(available: 450, thickness: 48, count: 3)
        XCTAssertEqual(track.length, 202)
        XCTAssertEqual(track.offset(fraction: 0, translation: -60), 0)
        XCTAssertEqual(track.offset(fraction: 1, translation: 100), 248)
        let fraction = track.offset(fraction: 1, translation: -124) / track.travel
        let resized = BarTrack(available: 650, thickness: 60, count: 3)
        XCTAssertEqual(resized.offset(fraction: fraction, translation: 0), 200)
    }

    func testFullTrackCannotMoveAndEmptyTrackFitsHandle() {
        let crowded = BarTrack(available: 306, thickness: 56, count: 30)
        XCTAssertEqual(crowded.length, 306)
        XCTAssertEqual(crowded.travel, 0)
        XCTAssertEqual(crowded.offset(fraction: 1, translation: 50), 0)
        XCTAssertEqual(BarTrack(available: 306, thickness: 56, count: 0).length, 56)
    }

    @MainActor
    func testMoveShortcutsLeavesHiddenBookmarksInPlaceAndPersists() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = BookmarkStore(file: file)
        store.save(route: "guild", name: "骑空团")
        store.togglePin(store.items[1])
        let original = store.items
        store.moveShortcut(from: 0, to: 2)
        XCTAssertEqual(store.items, [original[2], original[1], original[3], original[0]])
        let restored = BookmarkStore(file: file)
        XCTAssertEqual(restored.items, store.items)
        restored.moveShortcut(from: 2, to: 0)
        restored.moveShortcut(from: 0, to: 3)
        restored.moveShortcut(from: -1, to: 0)
        XCTAssertEqual(restored.items, original)
    }

    func testSingleCharacterShortcuts() {
        XCTAssertEqual(GameBookmark.initial.map(\.shortcut), ["主", "救", "奖"])
        XCTAssertEqual(GameBookmark(route: "quest/assist", name: "协力").shortcut, "协")
        XCTAssertEqual(GameBookmark(route: "item", name: "🧑‍🚀道具").shortcut, "🧑‍🚀")
    }

    @MainActor
    func testLegacyPartyIsHiddenUntilPinnedAndNewPartyIsVisible() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let legacy = #"[{"name":"编队","route":"party"},{"name":"我的队伍","route":"party/index"}]"#
        try Data(legacy.utf8).write(to: file)
        let store = BookmarkStore(file: file)
        XCTAssertEqual(store.items.map(\.showsInBar), [false, true])
        store.togglePin(try XCTUnwrap(store.items.first))
        XCTAssertEqual(BookmarkStore(file: file).items.map(\.showsInBar), [true, true])
        store.togglePin(try XCTUnwrap(store.items.first))
        store.save(route: "party", name: "队伍")
        XCTAssertFalse(try XCTUnwrap(BookmarkStore(file: file).items.first).showsInBar)
        store.delete(at: [0])
        store.save(route: "party", name: "编队")
        XCTAssertTrue(try XCTUnwrap(BookmarkStore(file: file).items.last).showsInBar)
    }

    func testGameRoutesRoundTripAndRejectSensitiveLinks() throws {
        let base = "https://game.granbluefantasy.jp/"
        for path in ["mypage", "quest/assist/history/1/0/0", "coopraid/offer/null/0/1",
                     "quest/assist_entry_id/0", "arcarum3", "party/index/1/"] {
            let url = try XCTUnwrap(URL(string: base + "#" + path))
            XCTAssertEqual(GameBookmark.route(for: url), path)
            XCTAssertEqual(GameBookmark(route: path, name: "页面").url, url)
        }
        for raw in [
            "https://connect.mobage.jp/#mypage", "https://game.granbluefantasy.jp.example.org/#mypage",
            "https://game.granbluefantasy.jp:8181/#mypage", "https://user@game.granbluefantasy.jp/#quest",
            "http://game.granbluefantasy.jp/#mypage", base + "?code=123#mypage", base + "login/#mypage",
            base + "#shop/payment", base + "#mypage?token=123", base + "#quest//host",
            base + "#quest/../login", base + "#quest/%2F%2Fhost", base + "#setting/account",
            base + "#mypage/session/123", base + "#quest/redirect/https://example.org"
        ] {
            XCTAssertNil(GameBookmark.route(for: try XCTUnwrap(URL(string: raw))), raw)
        }
    }

    func testUnknownGamePagesAndNormalParametersRoundTrip() throws {
        let base = "https://game.granbluefantasy.jp/"
        for raw in [base, base + "#raid/12345", base + "#shop/exchange/3", base + "#login_bonus",
                    base + "#new-section/1/2/3/4/5/6/7/8/9/10/11/12", base + "#/archive/1?tab=2",
                    base + "news/2026?page=3&lang=en#part2", base + "?lang=ja#new_feature/21",
                    base + "#gacha/list?tab=2", base + "#event/初夏", base + "#replay/1",
                    "https://gbf.game.mbga.jp/#quest", "https://news.game.granbluefantasy.jp/story/2"] {
            let url = try XCTUnwrap(URL(string: raw))
            let route = try XCTUnwrap(GameBookmark.route(for: url), raw)
            XCTAssertEqual(GameBookmark(route: route, name: "测试").url, url, raw)
        }
    }

    @MainActor
    func testBookmarkWithQueryPersistsWithoutShowingQueryInName() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let url = try XCTUnwrap(URL(string: "https://game.granbluefantasy.jp/?lang=ja#news/list?page=2"))
        let route = try XCTUnwrap(GameBookmark.route(for: url))
        XCTAssertEqual(GameBookmark.suggestedName(route), "list")
        let store = BookmarkStore(file: file)
        store.save(route: route, name: "新闻")
        store.save(route: "/?access_token=example#news", name: "无效")
        let stored = BookmarkStore(file: file)
        XCTAssertEqual(stored.items.count, GameBookmark.initial.count + 1)
        XCTAssertEqual(stored.items.last?.url, url)
        XCTAssertEqual(stored.items.last?.showsInBar, true)
    }

    func testEncodedAndNestedAuthenticationAndPaymentRoutesAreBlocked() throws {
        for path in ["#Login", "sign_in?step=2", "#user/log-in", "auth/#mypage", "#shop/Buy",
                     "store/CheckOut", "#shop/pay_confirm", "#new/paymentStart", "#purchase/1",
                     "#shop/%2570ayment", "news?access_token=example", "#raid?sessionId=example",
                     "#profile?next=%2Flogin", "#new?%74oken=example", "billing/confirm",
                     "#login?bonus=1", "path?callback=other", "#event/%2e%2e/shop"] {
            let url = try XCTUnwrap(URL(string: "https://game.granbluefantasy.jp/" + path))
            XCTAssertNil(GameBookmark.route(for: url), path)
        }
        for route in ["//example.org", "https://connect.mobage.jp/", "https://pay.game.granbluefantasy.jp/",
                      "https://game.granbluefantasy.jp.example.org/", "/?secret=123", "store/checkout"] {
            XCTAssertNil(GameBookmark(route: route, name: "测试").url, route)
        }
    }

    @MainActor
    func testAddRenameMoveDeleteAndReload() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = BookmarkStore(file: file)
        XCTAssertEqual(store.items, GameBookmark.initial)
        store.save(route: "quest/assist/history/1/0/0", name: "历史记录")
        store.save(route: "quest/assist/history/1/0/0", name: "  救援记录  ")
        store.save(route: "quest/assist", name: " ")
        store.save(route: "login", name: "无效")
        XCTAssertEqual(store.items.count, GameBookmark.initial.count + 1)
        store.move(from: [store.items.count - 1], to: 0)
        XCTAssertEqual(store.items.first?.name, "救援记录")
        XCTAssertEqual(BookmarkStore(file: file).items, store.items)
        store.delete(at: IndexSet(integersIn: store.items.indices))
        XCTAssertTrue(BookmarkStore(file: file).items.isEmpty)
    }

    @MainActor
    func testLoadingStoredRoutesValidatesAndDeduplicatesThem() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let invalid = GameBookmark(route: "https://example.org", name: "链接")
        let valid = GameBookmark(route: "party", name: "编队")
        try JSONEncoder().encode([invalid, valid, valid]).write(to: file)
        XCTAssertNil(invalid.url)
        XCTAssertEqual(BookmarkStore(file: file).items, [valid])
    }
}
