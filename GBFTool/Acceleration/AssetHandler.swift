import WebKit

/// No script is installed. WebKit redirects only the declared image/media requests.
@MainActor
final class AssetHandler: NSObject, WKURLSchemeHandler {
    private let cache: AssetCache
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(cache: AssetCache) {
        self.cache = cache
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let request = task.request
        guard let url = AssetRoute.original(request), let target = request.url,
              webView.url?.host == NavigationPolicy.homeURL.host,
              webView.url?.scheme == "https" else {
            task.didFailWithError(URLError(.unsupportedURL))
            return
        }
        let key = ObjectIdentifier(task)
        tasks[key] = Task { [weak self, cache] in
            defer { self?.tasks[key] = nil }
            do {
                let (bytes, response) = try await cache.fetch(url)
                guard !Task.isCancelled else { return }
                let reply = try AssetReply(target: target, range: request.value(forHTTPHeaderField: "Range"),
                                           upstream: response, bytes: bytes)
                task.didReceive(reply.response)
                if !Task.isCancelled && !reply.data.isEmpty { task.didReceive(reply.data) }
                if !Task.isCancelled { task.didFinish() }
            } catch {
                if !Task.isCancelled { task.didFailWithError(error) }
            }
        }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        tasks.removeValue(forKey: ObjectIdentifier(task))?.cancel()
    }
}

@available(iOS 18.4, *)
@MainActor
enum AssetRules {
    static func load(into controller: WKWebExtensionController) async throws {
        guard let base = Bundle.main.url(forResource: "CDNRules", withExtension: "bundle") else {
            throw URLError(.fileDoesNotExist)
        }
        let rules = try await WKWebExtension(resourceBaseURL: base)
        guard rules.errors.isEmpty, rules.requestedPermissions == [.declarativeNetRequestWithHostAccess]
        else { throw URLError(.cannotParseResponse) }

        let context = WKWebExtensionContext(for: rules)
        context.setPermissionStatus(.grantedExplicitly, for: .declarativeNetRequestWithHostAccess)
        for pattern in rules.requestedPermissionMatchPatterns {
            guard pattern.scheme == "https", pattern.path == "/*", let host = pattern.host,
                  host == NavigationPolicy.homeURL.host || AssetRoute.hosts.contains(host)
            else { throw URLError(.unsupportedURL) }
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
        try controller.load(context)
    }
}
