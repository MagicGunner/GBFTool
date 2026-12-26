import SwiftUI
import WebKit

struct GameBrowser: View {
    @ObservedObject var session: GameSession
    let bookmarks: [GameBookmark]
    let onClose: () -> Void
    let onCache: () -> Void
    let onBookmarks: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var confirmClose = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                Text(session.host.isEmpty ? "正在打开网页…" : session.host)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("host")
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 32)
            .overlay(alignment: .bottom) {
                if session.loading {
                    ProgressView(value: session.progress).progressViewStyle(.linear)
                }
            }
            ZStack {
                WebPage(page: session.main)
                if session.hasPopup {
                    WebPage(page: session.current)
                }
                if let detail = session.failure {
                    ContentUnavailableView {
                        Label("网页无法加载", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(detail)
                    } actions: {
                        Button("重新打开游戏官网") { session.loadHome() }
                            .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .systemBackground))
                }
            }
            BookmarkBar(items: session.hasPopup ? [] : bookmarks,
                        currentRoute: session.bookmarkRoute, accessoryEdge: .leading, open: session.openBookmark) {
                Menu {
                    Section {
                        Button("后退", systemImage: "chevron.left") { session.current.goBack() }
                            .disabled(!session.canGoBack)
                            .accessibilityIdentifier("back")
                        Button("前进", systemImage: "chevron.right") { session.current.goForward() }
                            .disabled(!session.canGoForward)
                            .accessibilityIdentifier("forward")
                        Button(session.loading ? "停止" : "刷新",
                               systemImage: session.loading ? "xmark.circle" : "arrow.clockwise") {
                            if session.loading { session.current.stopLoading() } else { session.current.reload() }
                        }
                        .accessibilityIdentifier("refresh")
                    }
                    Section {
                        Button("管理书签", systemImage: "bookmark", action: onBookmarks)
                            .disabled(session.hasPopup)
                            .accessibilityIdentifier("browserBookmarks")
                        Button("资源缓存", systemImage: session.accelerationActive ? "bolt.fill" : "externaldrive",
                               action: onCache)
                            .accessibilityIdentifier("browserCache")
                    }
                    Section {
                        Button(session.hasPopup ? "关闭弹窗" : "返回起始页",
                               systemImage: session.hasPopup ? "xmark" : "house") {
                            if session.hasPopup { session.closePopup() } else { confirmClose = true }
                        }
                        .accessibilityIdentifier("home")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Circle())
                }
                .menuOrder(.fixed)
                .accessibilityLabel("更多")
                .accessibilityIdentifier("browserMenu")
            }
        }
        .background(Color(uiColor: .systemBackground))
        .onAppear { session.start() }
        .confirmationDialog("关闭当前网页并返回起始页？", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("关闭网页", role: .destructive) {
                session.finish()
                onClose()
            }
            Button("取消", role: .cancel) {}
        }
        .alert(item: $session.notice) { notice in
            switch notice {
            case .blocked(let destination):
                return Alert(title: Text("已阻止网页跳转"),
                             message: Text(destination.map { "未允许跳转到 \($0)。请核对目标站点。" } ?? "此链接不符合安全规则。"),
                             dismissButton: .default(Text("知道了")))
            case let .external(url):
                return Alert(title: Text("在外部打开链接？"),
                             message: Text(url.host(percentEncoded: true) ?? ""),
                             primaryButton: .cancel(Text("取消")),
                             secondaryButton: .default(Text("打开")) { openURL(url) })
            case let .website(host, message, answer, isQuestion):
                let ok = Alert.Button.default(Text("确定")) { answer(true) }
                if isQuestion {
                    return Alert(title: Text(host), message: Text(message),
                                 primaryButton: .cancel(Text("取消")) { answer(false) }, secondaryButton: ok)
                }
                return Alert(title: Text(host), message: Text(message), dismissButton: ok)
            }
        }
    }

}

private struct WebPage: UIViewRepresentable {
    let page: WKWebView

    func makeUIView(context: Context) -> WKWebView { page }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
