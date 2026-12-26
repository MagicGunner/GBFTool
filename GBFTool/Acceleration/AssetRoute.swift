import Foundation

/// Revalidate every custom-scheme URL. A page can also request one directly.
enum AssetRoute {
    static let scheme = "gbfcdn"
    static let hosts: Set<String> = Set(["", "1", "2", "3", "4", "5"].map {
        "prd-game-a\($0)-granbluefantasy.akamaized.net"
    })
    static let types = ["png", "jpg", "jpeg", "gif", "webp", "mp3", "m4a", "ogg", "wav"]

    static func allows(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", let host = parts.encodedHost, hosts.contains(host.lowercased()),
              parts.user == nil, parts.password == nil, parts.rangeOfPort == nil,
              parts.fragment == nil, parts.percentEncodedPath == parts.path,
              !parts.path.contains("\\"), !parts.path.contains("//"),
              ["/assets/", "/assets_en/", "/assets_jp/"].contains(where: parts.path.hasPrefix),
              !parts.path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }),
              types.contains(url.pathExtension.lowercased()) else { return false }
        return true
    }

    static func original(_ request: URLRequest) -> URL? {
        guard request.httpMethod == "GET", let target = request.url,
              var parts = URLComponents(url: target, resolvingAgainstBaseURL: false),
              parts.scheme == scheme else { return nil }
        parts.scheme = "https"
        guard let url = parts.url, allows(url) else { return nil }
        return url
    }
}

/// Serve a single byte range from one complete validated file. Never cache a partial response.
struct AssetReply {
    let response: HTTPURLResponse
    let data: Data

    init(target: URL, range: String?, upstream: HTTPURLResponse, bytes: Data) throws {
        var headers = ["Accept-Ranges": "bytes"]
        for key in ["Content-Type", "Access-Control-Allow-Origin", "Cross-Origin-Resource-Policy",
                    "Cache-Control", "ETag", "Last-Modified", "Date", "Age", "Expires"] {
            headers[key] = upstream.value(forHTTPHeaderField: key)
        }
        var status = 200
        let size = bytes.count
        if let range, range.hasPrefix("bytes="), !range.contains(",") {
            if let span = Self.byteRange(String(range.dropFirst(6)), count: size) {
                status = 206
                data = bytes.subdata(in: span)
                headers["Content-Range"] = "bytes \(span.lowerBound)-\(span.upperBound - 1)/\(size)"
            } else {
                status = 416
                data = Data()
                headers["Content-Range"] = "bytes */\(size)"
            }
        } else {
            data = bytes
        }
        headers["Content-Length"] = String(data.count)
        guard let result = HTTPURLResponse(url: target, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: headers) else { throw URLError(.badServerResponse) }
        response = result
    }

    private static func byteRange(_ spec: String, count: Int) -> Range<Int>? {
        let values = spec.split(separator: "-", omittingEmptySubsequences: false)
        guard values.count == 2, count > 0 else { return nil }
        if values[0].isEmpty {
            guard let tail = Int(values[1]), tail > 0 else { return nil }
            return max(0, count - tail)..<count
        }
        guard let first = Int(values[0]), first >= 0, first < count else { return nil }
        if values[1].isEmpty { return first..<count }
        guard let last = Int(values[1]), last >= first else { return nil }
        return first..<(min(last, count - 1) + 1)
    }
}
