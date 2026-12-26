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

    // Store only a known game section and its route, never a full URL or query.
    private static let sections: Set<String> = [
        "mypage", "quest", "party", "coopraid", "trial_battle", "arcarum", "arcarum2",
        "arcarum3", "event", "guild", "list", "item", "container", "enhancement",
        "evolution", "present", "setting", "casino", "friend"
    ]

    static func isAllowed(_ route: String) -> Bool {
        guard route.utf8.count <= 160, let first = route.split(separator: "/").first,
              sections.contains(String(first)),
              route.wholeMatch(of: #/[a-z0-9_-]{1,32}(/[a-z0-9_-]{1,32}){0,10}/?/#) != nil
        else { return false }
        return !["login", "logout", "account", "auth", "token", "session", "password",
                 "pay", "purchase", "checkout", "redirect", "callback", "transfer"]
            .contains(where: route.contains)
    }

    static func route(for url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              NavigationPolicy.decide(url) == .allow,
              parts.encodedHost?.lowercased() == NavigationPolicy.homeURL.host,
              parts.percentEncodedPath == "/" || parts.percentEncodedPath.isEmpty,
              parts.query == nil, let route = parts.percentEncodedFragment,
              isAllowed(route) else { return nil }
        return route
    }

    var url: URL? {
        guard Self.isAllowed(route) else { return nil }
        return URL(string: NavigationPolicy.homeURL.absoluteString + "#" + route)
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
