import SwiftUI
import WebKit

@main
struct GBFToolApp: App {
    @StateObject private var bookmarks = BookmarkStore()
    var body: some Scene {
        WindowGroup {
            Launcher(bookmarks: bookmarks)
        }
    }
}

struct Launcher: View {
    @Environment(\.scenePhase) private var phase
    @ObservedObject var bookmarks: BookmarkStore
    @StateObject private var cache = BrowserCache(store: .default(), assets: .shared)
    @AppStorage("accelerateAssets") private var accelerate = true
    @State private var game: GameSession?
    @State private var sheet: UtilitySheet?

    private func play(_ url: URL) {
        if let game {
            game.openBookmark(url)
        } else {
            game = GameSession(launchURL: url, assets: accelerate ? .shared : nil)
        }
    }

    var body: some View {
        let shortcuts = bookmarks.items.filter(\.showsInBar)
        Group {
            if let game {
                GameBrowser(session: game, bookmarks: shortcuts, move: bookmarks.moveShortcut, onClose: { self.game = nil },
                            onCache: { sheet = .cache }, onBookmarks: { sheet = .bookmarks })
            } else {
                HomeView(cache: cache, bookmarks: shortcuts, play: play, sheet: $sheet)
                    .task { await cache.refresh() }
            }
        }
        .tint(.blue)
        .sheet(item: $sheet) { item in
            if item == .bookmarks {
                BookmarksView(store: bookmarks, currentURL: game?.current.url, onOpen: play)
            } else {
                UtilityView(item: item, cache: cache, active: game?.accelerationActive)
            }
        }
        .overlay {
            if phase == .background {
                Color(uiColor: .systemBackground).ignoresSafeArea()
                    .overlay { Image(systemName: "safari").font(.largeTitle).foregroundStyle(.tint) }
            }
        }
    }
}
