import Network
import WebKit
import XCTest
@testable import GBFTool

final class AssetCacheTests: XCTestCase {
    private let base = URL(string: "https://prd-game-a-granbluefantasy.akamaized.net/assets/12345678/img/")!

    private func makeCache() -> AssetCache {
        let cache = URLCache(memoryCapacity: 1_048_576, diskCapacity: 0,
                             directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
        return AssetCache(cache: cache, protocolClasses: [AssetStub.self])
    }

    @MainActor
    func testWebKitRoutesImageToIsolatedCache() async throws {
        guard #available(iOS 18.4, *) else { throw XCTSkip("Requires WKWebExtension") }
        let store = WKWebsiteDataStore.nonPersistent()
        // A missing rule must fail locally, without contacting the real CDN.
        let offline = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: 1))
        store.proxyConfigurations = [offline]
        let cache = makeCache()
        let session = GameSession(store: store, assets: cache)
        let controller = try XCTUnwrap(session.main.configuration.webExtensionController)
        try await AssetRules.load(into: controller)
        // The test uses an empty ephemeral WebKit store, which is considered private browsing.
        controller.extensionContexts.first?.hasAccessToPrivateData = true
        session.main.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let expected = base.appending(path: "probe.png")
        // Synthetic HTML only. A new query must remain distinct in the cache.
        for i in 0..<30 {
            if i % 5 == 0 {
                session.main.loadHTMLString("<img src='\(expected.absoluteString)?v=2'>",
                                            baseURL: NavigationPolicy.homeURL)
            }
            try await Task.sleep(for: .milliseconds(100))
            if await cache.stats().misses > 0 { break }
        }
        let stats = await cache.stats()
        XCTAssertEqual(stats.misses, 1)
        _ = try await cache.fetch(try XCTUnwrap(URL(string: expected.absoluteString + "?v=2")))
        let final = await cache.stats()
        XCTAssertEqual(final.misses, 1)
        XCTAssertEqual(final.hits, 1)
        session.finish()
    }

    func testConcurrentDownloadsAndCacheHitsShareOneResponse() async throws {
        let cache = makeCache()
        let url = base.appending(path: "slow.png")
        async let first = cache.fetch(url)
        async let second = cache.fetch(url)
        let pair = try await (first, second)
        let hit = try await cache.fetch(url)
        let id = pair.0.1.value(forHTTPHeaderField: "X-Response-ID")
        XCTAssertNotNil(id)
        XCTAssertEqual(id, pair.1.1.value(forHTTPHeaderField: "X-Response-ID"))
        XCTAssertEqual(id, hit.1.value(forHTTPHeaderField: "X-Response-ID"))
        let stats = await cache.stats()
        XCTAssertEqual(stats.misses, 1)
        XCTAssertEqual(stats.joined, 1)
        XCTAssertEqual(stats.hits, 1)
    }

    func testClearAndVersionChangeForceFreshDownloads() async throws {
        let cache = makeCache()
        let url = base.appending(path: "a.png")
        let original = try await cache.fetch(url)
        let version = try await cache.fetch(URL(string: url.absoluteString + "?v=2")!)
        XCTAssertNotEqual(original.1.value(forHTTPHeaderField: "X-Response-ID"),
                          version.1.value(forHTTPHeaderField: "X-Response-ID"))
        await cache.clear()
        let fresh = try await cache.fetch(url)
        XCTAssertNotEqual(original.1.value(forHTTPHeaderField: "X-Response-ID"),
                          fresh.1.value(forHTTPHeaderField: "X-Response-ID"))
        let stats = await cache.stats()
        XCTAssertEqual(stats.hits, 0)
        XCTAssertEqual(stats.misses, 1)
    }

    func testDisallowedDirectivesAreNeverReused() async throws {
        let cache = makeCache()
        for name in ["private", "no-store", "no-cache", "expired"] {
            let url = base.appending(path: name + ".png")
            _ = try await cache.fetch(url)
            _ = try await cache.fetch(url)
        }
        let stats = await cache.stats()
        XCTAssertEqual(stats.hits, 0)
        XCTAssertEqual(stats.misses, 8)
    }

    func testExpiredAssetIsRevalidatedAndThenReused() async throws {
        let storage = URLCache(memoryCapacity: 1_048_576, diskCapacity: 0,
                               directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
        let cache = AssetCache(cache: storage, protocolClasses: [AssetStub.self])
        let url = base.appending(path: "stale.png")
        let request = URLRequest(url: url)
        let bytes = Data([137, 80, 78, 71, 13, 10, 26, 10, 42])
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Type": "image/png", "ETag": "\"v1\""]))
        storage.storeCachedResponse(CachedURLResponse(response: response, data: bytes,
            userInfo: ["expiry": Date.distantPast], storagePolicy: .allowed), for: request)
        let first = try await cache.fetch(url)
        let second = try await cache.fetch(url)
        XCTAssertEqual(first.0, bytes)
        XCTAssertEqual(first.1.statusCode, 200)
        XCTAssertEqual(second.0, bytes)
        let stats = await cache.stats()
        XCTAssertEqual(stats.hits, 1)
        XCTAssertEqual(stats.misses, 1)
    }

    func testErrorsAndDisguisedHTMLAreNotCached() async {
        let cache = makeCache()
        for name in ["error", "empty", "html", "partial"] {
            for _ in 0..<2 {
                do {
                    _ = try await cache.fetch(base.appending(path: name + ".png"))
                    XCTFail("Unexpectedly accepted \(name)")
                } catch {
                    XCTAssertEqual((error as NSError).domain, NSURLErrorDomain)
                    XCTAssertEqual((error as NSError).code, URLError.badServerResponse.rawValue)
                }
            }
        }
        let stats = await cache.stats()
        XCTAssertEqual(stats.hits, 0)
        XCTAssertEqual(stats.misses, 8)
    }

    func testFreshnessHonorsAgeAndExplicitLifetimes() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        func expiry(_ fields: [String: String]) -> Date? {
            let response = HTTPURLResponse(url: base.appending(path: "a.png"), statusCode: 200,
                                           httpVersion: nil, headerFields: fields)!
            return AssetCache.expiry(for: response, now: now)
        }
        XCTAssertEqual(expiry(["Cache-Control": "max-age=60", "Age": "25"]), now.addingTimeInterval(35))
        XCTAssertEqual(expiry(["Cache-Control": "public"]), now.addingTimeInterval(86400))
        XCTAssertEqual(expiry(["Expires": "Tue, 14 Nov 2023 22:14:20 GMT"]), now.addingTimeInterval(60))
        XCTAssertNil(expiry(["Cache-Control": "public, max-age=0"]))
        XCTAssertNil(expiry(["Cache-Control": "public, PRIVATE, max-age=300"]))
        XCTAssertNil(expiry(["Cache-Control": "max-age=60", "Set-Cookie": "key=value"]))
        XCTAssertNil(expiry(["Cache-Control": "max-age=60", "Vary": "*"]))
    }
}

private final class AssetStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let name = url.deletingPathExtension().lastPathComponent
        if name == "slow" {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { self.finish(url, name) }
        } else {
            finish(url, name)
        }
    }

    private func finish(_ url: URL, _ name: String) {
        var status = name == "error" ? 503 : (name == "partial" ? 206 : 200)
        if name == "stale" {
            XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "\"v1\"")
            status = 304
        }
        var control = "public, max-age=600"
        if ["private", "no-store", "no-cache"].contains(name) { control += ", " + name }
        if name == "expired" { control = "max-age=0" }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [
            "Cache-Control": control, "Content-Type": "image/png", "X-Response-ID": UUID().uuidString
        ])!
        var body = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        if name == "empty" || status == 304 { body = Data() }
        if name == "html" { body = Data("<html>Error</html>".utf8) }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
