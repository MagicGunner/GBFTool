import SwiftUI

struct GameBookmark: Codable, Identifiable, Equatable {
    let route: String
    let name: String
    var pinned: Bool? = nil
    var id: String { route }

    // Old files don't record a pin preference. Keep the previous default in the library.
    var showsInBar: Bool { pinned ?? !(route == "party" && name == "编队") }

    var shortcut: String {
        switch (route, name) {
        case ("mypage", "个人主页"): return "主"
        case ("quest/assist", "多人救援"): return "救"
        case ("quest/assist/unclaimed", "未领取奖励"): return "奖"
        default: return name.first.map(String.init) ?? "签"
        }
    }

    static let initial = [
        GameBookmark(route: "mypage", name: "个人主页"),
        GameBookmark(route: "quest/assist", name: "多人救援"),
        GameBookmark(route: "quest/assist/unclaimed", name: "未领取奖励")
    ]

    // Keep the legacy key for /#fragment bookmarks so their order and pins survive updates.
    static func route(for url: URL) -> String? {
        guard NavigationPolicy.decide(url) == .allow,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let host = parts.encodedHost?.lowercased(),
              let mainHost = NavigationPolicy.homeURL.host,
              host == mainHost || host.hasSuffix("." + mainHost) ||
                ["granbluefantasy.jp", "www.granbluefantasy.jp", "gbf.game.mbga.jp"].contains(host),
              url.absoluteString.utf8.count <= 8192 else { return nil }

        let path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        let fragment = parts.percentEncodedFragment
        let query = parts.percentEncodedQuery
        let suffix = path + (query.map { "?" + $0 } ?? "") + (fragment.map { "#" + $0 } ?? "")
        guard isSafe(suffix) else { return nil }

        if host != mainHost {
            guard isSafe(host) else { return nil }
            return "https://" + host + suffix
        }
        if path == "/", query == nil, let fragment, !fragment.isEmpty, !fragment.hasPrefix("/") {
            return fragment
        }
        return suffix
    }

    private static let blocked: Set<String> = [
        "login", "logout", "signin", "signout", "oauth", "auth", "authorize",
        "authorization", "authenticate", "authentication", "sso", "account",
        "password", "passwd", "session", "sessionid", "sid", "token", "accesstoken",
        "refreshtoken", "idtoken", "code", "sig", "nonce", "jwt", "credential", "secret", "signature",
        "callback", "redirect", "redirecturi", "transfer", "otp", "csrf", "xsrf", "bearer", "apikey",
        "payment", "pay", "paywall", "purchase", "buy", "checkout", "billing",
        "charge", "recharge", "settlement", "creditcard", "paypal", "mobacoin", "payjp",
        "決済", "支払い", "購入", "ログイン", "登录", "登陆", "支付", "充值"
    ]

    // Inspect decoded components without changing the encoded address used for navigation.
    private static func isSafe(_ value: String) -> Bool {
        var decoded = value
        for _ in 0..<3 {
            guard decoded.contains("%") else { break }
            guard let next = decoded.removingPercentEncoding else { return false }
            decoded = next
        }
        guard !decoded.contains("%"), !decoded.contains("//"), !decoded.contains("\\"),
              !decoded.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { return false }

        let normalized = decoded.precomposedStringWithCompatibilityMapping.lowercased()
        for part in normalized.split(whereSeparator: { "/?#&=;".contains($0) }) {
            if part == "." || part == ".." { return false }
            let words = part.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            let key = words.joined()
            if ["loginbonus", "login_bonus", "login-bonus"].contains(part) { continue }
            if blocked.contains(key) || words.contains(where: { blocked.contains(String($0)) }) ||
                ["login", "signin", "logout", "payment", "purchase", "checkout", "billing",
                 "oauth", "authorize", "password", "redirect", "callback"].contains(where: key.hasPrefix) ||
                key.hasSuffix("token") || key.hasSuffix("sessionid") || key.hasSuffix("password") { return false }
        }
        return true
    }

    private static func resolve(_ route: String) -> URL? {
        guard !route.isEmpty, route.utf8.count <= 8192 else { return nil }
        let address: String
        if route.hasPrefix("https://") {
            address = route
        } else if route.hasPrefix("/") {
            address = String(NavigationPolicy.homeURL.absoluteString.dropLast()) + route
        } else {
            address = NavigationPolicy.homeURL.absoluteString + "#" + route
        }
        guard let url = URL(string: address, encodingInvalidCharacters: false),
              Self.route(for: url) == route else { return nil }
        return url
    }

    static func isAllowed(_ route: String) -> Bool { resolve(route) != nil }
    var url: URL? { Self.resolve(route) }

    static func displayPath(_ route: String) -> String {
        let raw = route.hasPrefix("/") || route.hasPrefix("https://") ? route : "#" + route
        let path = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.prefix { $0 != "?" } }.joined(separator: "#")
        return path.removingPercentEncoding ?? path
    }

    static func suggestedName(_ route: String) -> String {
        let path = displayPath(route)
        if path == "/" { return "游戏首页" }
        let last = path.split(whereSeparator: { "/#".contains($0) }).last
        return String((last ?? "游戏页面").prefix(48))
    }
}

@MainActor
final class BookmarkStore: ObservableObject {
    @Published private(set) var items: [GameBookmark] = []
    @Published var errorMessage: String?
    private let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "bookmarks.json")) {
        self.file = file
        do {
            let stored = try JSONDecoder().decode([GameBookmark].self, from: Data(contentsOf: file))
            var seen = Set<String>()
            items = stored.filter { GameBookmark.isAllowed($0.route) && seen.insert($0.route).inserted }
        } catch CocoaError.fileReadNoSuchFile {
            items = GameBookmark.initial
        } catch {
            errorMessage = "暂时无法读取书签，请稍后重试。"
        }
    }

    func save(route: String, name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GameBookmark.isAllowed(route), (1...48).contains(title.count) else { return }
        var result = items
        if let index = result.firstIndex(where: { $0.route == route }) {
            result[index] = GameBookmark(route: route, name: title, pinned: items[index].showsInBar)
        } else {
            result.append(GameBookmark(route: route, name: title, pinned: true))
        }
        persist(result)
    }

    func togglePin(_ item: GameBookmark) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var result = items
        result[index].pinned = !items[index].showsInBar
        persist(result)
    }

    func delete(at offsets: IndexSet) {
        var result = items
        result.remove(atOffsets: offsets)
        persist(result)
    }

    func move(from offsets: IndexSet, to index: Int) {
        var result = items
        result.move(fromOffsets: offsets, toOffset: index)
        persist(result)
    }

    // Only rearrange occupied shortcut slots. Hidden bookmarks keep their list indices.
    func moveShortcut(from source: Int, to destination: Int) {
        let slots = items.indices.filter { items[$0].showsInBar }
        guard slots.indices.contains(source), slots.indices.contains(destination),
              source != destination else { return }
        var visible = slots.map { items[$0] }
        let moved = visible.remove(at: source)
        visible.insert(moved, at: destination)
        var result = items
        for (index, item) in zip(slots, visible) { result[index] = item }
        persist(result)
    }

    private func persist(_ result: [GameBookmark]) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(result).write(to: file, options: [.atomic, .completeFileProtection])
            items = result
        } catch {
            errorMessage = "书签保存失败。请检查设备的可用空间后重试。"
        }
    }
}
