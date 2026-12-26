import WebKit
import XCTest
@testable import GBFTool

final class AssetRouteTests: XCTestCase {
    private let host = "prd-game-a-granbluefantasy.akamaized.net"

    func testOnlyOfficialStaticFilesCanReachDownloader() throws {
        for domain in AssetRoute.hosts {
            for folder in ["assets", "assets_en", "assets_jp"] {
                for ext in AssetRoute.types {
                    let url = "gbfcdn://\(domain)/\(folder)/20260911/img/file.\(ext)?v=2"
                    var request = URLRequest(url: try XCTUnwrap(URL(string: url)))
                    XCTAssertEqual(AssetRoute.original(request)?.absoluteString,
                                   url.replacingOccurrences(of: "gbfcdn:", with: "https:"))
                    request.httpMethod = "POST"
                    XCTAssertNil(AssetRoute.original(request))
                }
            }
        }
        for raw in [
            "https://game.granbluefantasy.jp/assets/file.png",
            "https://\(host).example.org/assets/file.png",
            "http://\(host)/assets/file.png",
            "https://\(host)/rest/raid/start.json",
            "https://\(host)/assets/../login.png",
            "https://\(host)/assets/%2e%2e/secret.jpg",
            "https://\(host):9000/assets/image.png",
            "https://username@\(host)/assets/image.png",
            "https://\(host)/assets/login.js?file=ok.png"
        ] {
            XCTAssertFalse(AssetRoute.allows(try XCTUnwrap(URL(string: raw))), raw)
        }
    }

    func testAudioRangesDoNotLeakHeadersOrChangeContents() throws {
        let url = try XCTUnwrap(URL(string: "gbfcdn://\(host)/assets/bgm.mp3"))
        let source = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [
            "Content-Type": "audio/mpeg", "Content-Encoding": "gzip", "Set-Cookie": "ignored=1"
        ]))
        let data = Data(0..<10)
        func result(_ range: String?) throws -> AssetReply {
            try AssetReply(target: url, range: range, upstream: source, bytes: data)
        }
        let partial = try result("bytes=2-4")
        XCTAssertEqual(partial.response.statusCode, 206)
        XCTAssertEqual(partial.response.value(forHTTPHeaderField: "Content-Range"), "bytes 2-4/10")
        XCTAssertNil(partial.response.value(forHTTPHeaderField: "Set-Cookie"))
        XCTAssertNil(partial.response.value(forHTTPHeaderField: "Content-Encoding"))
        XCTAssertEqual(partial.data, Data([2, 3, 4]))
        XCTAssertEqual(try result("bytes=8-").data, Data([8, 9]))
        XCTAssertEqual(try result("bytes=-2").data, Data([8, 9]))
        XCTAssertEqual(try result("bytes=10-").response.statusCode, 416)
        XCTAssertEqual(try result("bytes=9-9999").data, Data([9]))
        XCTAssertEqual(try result(nil).data, data)
    }

    @MainActor
    func testAccelerationIsOptionalAndHasNoContentScripts() async throws {
        let session = GameSession(assets: .shared)
        let config = session.main.configuration
        XCTAssertTrue(config.userContentController.userScripts.isEmpty)
        if #available(iOS 18.4, *) {
            XCTAssertNotNil(config.urlSchemeHandler(forURLScheme: AssetRoute.scheme))
            let controller = try XCTUnwrap(config.webExtensionController)
            try await AssetRules.load(into: controller)
            XCTAssertEqual(controller.extensionContexts.count, 1)
            XCTAssertTrue(controller.extensionContexts.allSatisfy { $0.errors.isEmpty })
        } else {
            XCTAssertNil(config.urlSchemeHandler(forURLScheme: AssetRoute.scheme))
        }
    }
}
