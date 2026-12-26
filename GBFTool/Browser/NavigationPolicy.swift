import Foundation

/// Applies only to top-level pages and new windows. WebKit handles subresources.
enum NavigationPolicy {
    static let homeURL = URL(string: "https://game.granbluefantasy.jp/")!

    enum Decision: Equatable {
        case allow
        case confirmExternal
        case block
    }

    // Keep third-party login providers scoped to individual hosts.
    private static let trustedHosts: Set<String> = [
        "granbluefantasy.jp", "www.granbluefantasy.jp", "game.granbluefantasy.jp",
        "gbf.game.mbga.jp", "sp.mbga.jp", "ssl.sp.mbga.jp", "id.mbga.jp", "connect.mobage.jp",
        "accounts.dmm.com",
        "id.gree.net", "login.gree.net", "link.gree.net"
    ]

    static func decide(_ url: URL) -> Decision {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil,
              parts.rangeOfPort == nil || parts.port == 443,
              let host = parts.encodedHost?.lowercased(), !host.isEmpty,
              !host.contains("%"), !host.hasPrefix("."), !host.contains("..")
        else { return .block }

        if trustedHosts.contains(host) || host.hasSuffix(".game.granbluefantasy.jp") {
            return .allow
        }
        return .confirmExternal
    }
}
