import XCTest
@testable import GBFTool

final class BookmarkTests: XCTestCase {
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
            "http://game.granbluefantasy.jp/#mypage", base, base + "?code=123#mypage", base + "login/#mypage",
            base + "#shop/payment", base + "#mypage?token=123", base + "#quest//host",
            base + "#quest/../login", base + "#quest/%2F%2Fhost", base + "#setting/account",
            base + "#mypage/session/123", base + "#quest/redirect/https://example.org"
        ] {
            XCTAssertNil(GameBookmark.route(for: try XCTUnwrap(URL(string: raw))), raw)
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
