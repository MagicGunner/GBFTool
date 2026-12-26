import Foundation

/// Receives only HTTPS image and audio URLs approved by AssetRoute.
actor AssetCache {
    static let shared = AssetCache()

    private typealias Asset = (Data, HTTPURLResponse)
    private let cache: URLCache
    private let session: URLSession
    private var pending: [URL: Task<Asset, Error>] = [:]
    private var generation = 0
    private var hits = 0
    private var misses = 0
    private var joined = 0

    init(cache: URLCache = URLCache(
        memoryCapacity: 32 * 1024 * 1024,
        diskCapacity: 512 * 1024 * 1024,
        directory: URL.cachesDirectory.appending(path: "GBFTool.Assets")
    ), protocolClasses: [AnyClass]? = nil) {
        self.cache = cache
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil   // Validate the response before storing it ourselves.
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        session = URLSession(configuration: configuration, delegate: AssetSessionDelegate(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    func fetch(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        guard AssetRoute.allows(url) else {
            throw URLError(.badURL)
        }
        if let task = pending[url] {
            joined += 1
            return try await task.value
        }
        let request = URLRequest(url: url)
        var stale: Asset?
        var outbound = request
        if let entry = cache.cachedResponse(for: request) {
            if let response = entry.response as? HTTPURLResponse, response.url == url,
               Self.isValid(entry.data, response) {
                if let expiry = entry.userInfo?["expiry"] as? Date, expiry > Date() {
                    hits += 1
                    return (entry.data, response)
                }
                if let etag = response.value(forHTTPHeaderField: "ETag") {
                    outbound.setValue(etag, forHTTPHeaderField: "If-None-Match")
                    stale = (entry.data, response)
                } else if let date = response.value(forHTTPHeaderField: "Last-Modified") {
                    outbound.setValue(date, forHTTPHeaderField: "If-Modified-Since")
                    stale = (entry.data, response)
                }
            }
            cache.removeCachedResponse(for: request)
        }

        misses += 1
        let current = generation
        let task = Task<Asset, Error> { [session, outbound, stale] in
            let (bytes, result) = try await session.data(for: outbound)
            guard let response = result as? HTTPURLResponse, response.url == url else {
                throw URLError(.badServerResponse)
            }
            if let stale, response.statusCode == 304 {
                return try Self.revalidated(stale, using: response)
            }
            guard Self.isValid(bytes, response) else { throw URLError(.badServerResponse) }
            return (bytes, response)
        }
        pending[url] = task
        defer { if current == generation { pending[url] = nil } }
        let (bytes, response) = try await task.value
        if current == generation, bytes.count <= 16 * 1024 * 1024,
           let expiry = Self.expiry(for: response, now: Date()) {
            let entry = CachedURLResponse(response: response, data: bytes,
                                          userInfo: ["expiry": expiry], storagePolicy: .allowed)
            cache.storeCachedResponse(entry, for: request)
        }
        return (bytes, response)
    }

    func clear() async {
        // Existing consumers may finish, but an older download must never repopulate a cleared cache.
        generation += 1
        pending.removeAll()
        cache.removeAllCachedResponses()
        hits = 0
        misses = 0
        joined = 0
    }

    func stats() -> (hits: Int, misses: Int, joined: Int, memoryBytes: Int, diskBytes: Int) {
        (hits, misses, joined, cache.currentMemoryUsage, cache.currentDiskUsage)
    }

    // A 304 refreshes validators and freshness without replacing the complete entity.
    private static func revalidated(_ stale: Asset, using response: HTTPURLResponse) throws -> Asset {
        guard let url = response.url else { throw URLError(.badServerResponse) }
        var headers = [String: String]()
        for field in ["ETag", "Last-Modified", "Cache-Control", "Expires", "Vary", "Content-Type",
                      "Access-Control-Allow-Origin", "Cross-Origin-Resource-Policy"] {
            headers[field] = response.value(forHTTPHeaderField: field) ?? stale.1.value(forHTTPHeaderField: field)
        }
        for field in ["Date", "Age", "Set-Cookie", "Pragma"] {
            headers[field] = response.value(forHTTPHeaderField: field)
        }
        headers["Content-Length"] = String(stale.0.count)
        guard let merged = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                           headerFields: headers), isValid(stale.0, merged)
        else { throw URLError(.badServerResponse) }
        return (stale.0, merged)
    }

    private static func isValid(_ data: Data, _ response: HTTPURLResponse) -> Bool {
        guard response.statusCode == 200, !data.isEmpty,
              let mime = response.mimeType?.lowercased(),
              mime.hasPrefix("image/") || mime.hasPrefix("audio/") || mime == "application/octet-stream",
              response.value(forHTTPHeaderField: "Content-Range") == nil else { return false }
        if response.value(forHTTPHeaderField: "Content-Encoding") == nil,
           let length = response.value(forHTTPHeaderField: "Content-Length"),
           Int(length) != data.count { return false }

        // CDN error pages can carry a successful status and the expected MIME type.
        let head = Array(data.prefix(12))
        switch response.url?.pathExtension.lowercased() {
        case "png": return head.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
        case "jpg", "jpeg": return head.starts(with: [255, 216, 255])
        case "gif": return head.starts(with: "GIF8".utf8)
        case "webp": return head.starts(with: "RIFF".utf8) && head.dropFirst(8).starts(with: "WEBP".utf8)
        case "wav": return head.starts(with: "RIFF".utf8) && head.dropFirst(8).starts(with: "WAVE".utf8)
        case "mp3", "aac":
            return head.starts(with: "ID3".utf8) || (head.count > 1 && head[0] == 255 && head[1] & 224 == 224)
        case "ogg", "opus": return head.starts(with: "OggS".utf8)
        case "m4a", "avif": return head.dropFirst(4).starts(with: "ftyp".utf8)
        default: return false
        }
    }

    static func expiry(for response: HTTPURLResponse, now: Date) -> Date? {
        func header(_ name: String) -> String? { response.value(forHTTPHeaderField: name) }
        let directives = (header("Cache-Control") ?? "").lowercased().split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
        }
        let names = Set(directives.compactMap(\.first))
        guard names.isDisjoint(with: ["no-store", "private", "no-cache"]),
              header("Set-Cookie") == nil, header("Vary")?.contains("*") != true,
              header("Pragma")?.lowercased().contains("no-cache") != true else { return nil }

        let date = header("Date").flatMap(httpDate.date(from:)) ?? now
        guard let upstreamAge = UInt(header("Age") ?? "0") else { return nil }
        let age = max(now.timeIntervalSince(date), TimeInterval(upstreamAge))
        let lifetime: TimeInterval
        if names.contains("max-age") {
            let ages = directives.filter { $0.first == "max-age" }
            guard ages.count == 1, ages[0].count == 2,
                  let seconds = UInt(ages[0][1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))) else {
                return nil
            }
            lifetime = TimeInterval(seconds)
        } else if let expires = header("Expires") {
            guard let end = httpDate.date(from: expires) else { return nil }
            lifetime = end.timeIntervalSince(date)
        } else {
            // Only public, versioned paths get heuristic freshness when the CDN omits a lifetime.
            guard names.contains("public"), let components = response.url?.pathComponents,
                  components.count >= 4, components[2].count >= 8, components[2].allSatisfy(\.isNumber)
            else { return nil }
            lifetime = 24 * 60 * 60
        }
        guard lifetime > age else { return nil }
        return now.addingTimeInterval(lifetime - age)
    }

    private static let httpDate: DateFormatter = {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return parser
    }()
}

private final class AssetSessionDelegate: NSObject, URLSessionTaskDelegate {
    // A redirect target has not been approved by the asset router.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didReceive challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
            ? (.performDefaultHandling, nil) : (.cancelAuthenticationChallenge, nil)
    }
}
