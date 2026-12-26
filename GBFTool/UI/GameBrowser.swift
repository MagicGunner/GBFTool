import SwiftUI
import WebKit

struct GameBrowser: View {
    @ObservedObject var session: GameSession
    let bookmarks: [GameBookmark]
    let move: (Int, Int) -> Void
    let onClose: () -> Void
    let onCache: () -> Void
    let onBookmarks: () -> Void
    @Environment(\.openURL) private var openURL
    @AppStorage(GameBarPosition.storageKey) private var position: GameBarPosition = .right
    @State private var lifted: String?
    @State private var showingMenu = false
    @State private var confirmClose = false

    var body: some View {
        let layout = position.vertical ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            if position.beforePage { gameBar }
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
            .overlay {
                if let lifted {
                    Text(lifted)
                        .font(.headline)
                        .lineLimit(2)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                        .padding()
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if session.loading {
                    ProgressView(value: session.progress)
                        .progressViewStyle(.linear)
                        .allowsHitTesting(false)
                }
            }
            if !position.beforePage { gameBar }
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

    private var gameBar: some View {
        GameShortcutBar(items: session.hasPopup ? [] : bookmarks,
                        currentRoute: session.bookmarkRoute, position: position, open: session.openBookmark,
                        move: move, lifted: $lifted, showingMenu: $showingMenu) {
            ScrollView {
                VStack(spacing: 0) {
                    if !session.host.isEmpty {
                        Text(session.host).font(.footnote).foregroundStyle(.secondary)
                            .lineLimit(2).padding(.bottom, 8)
                    }
                    HStack(spacing: 12) {
                        navigationButton("后退", "chevron.left", "back") { session.current.goBack() }
                            .disabled(!session.canGoBack)
                        navigationButton("前进", "chevron.right", "forward") { session.current.goForward() }
                            .disabled(!session.canGoForward)
                        navigationButton(session.loading ? "停止" : "刷新",
                                         session.loading ? "xmark" : "arrow.clockwise", "refresh") {
                            if session.loading { session.current.stopLoading() } else { session.current.reload() }
                        }
                    }
                    .padding(.bottom, 10)
                    Divider()
                    menuButton("管理书签", "bookmark", "browserBookmarks", action: onBookmarks)
                        .disabled(session.hasPopup)
                    menuButton("资源缓存", session.accelerationActive ? "bolt.fill" : "externaldrive",
                               "browserCache", action: onCache)
                    Divider()
                    HStack {
                        Text("菜单栏位置")
                        Spacer()
                        GameBarPicker().labelsHidden()
                    }
                    .frame(minHeight: 44)
                    GameBarSlider()
                    Divider().padding(.top, 8)
                    menuButton(session.hasPopup ? "关闭弹窗" : "返回起始页",
                               session.hasPopup ? "xmark" : "house", "home") {
                        if session.hasPopup { session.closePopup() } else { confirmClose = true }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: 266, height: 368)
        }
        .id(position)
        .onChange(of: position) {
            lifted = nil
            showingMenu = false
        }
    }

    private func navigationButton(_ title: String, _ icon: String, _ id: String,
                                  action: @escaping () -> Void) -> some View {
        Button {
            showingMenu = false
            action()
        } label: {
            Image(systemName: icon)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(.quaternary, in: Capsule())
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private func menuButton(_ title: String, _ icon: String, _ id: String,
                            action: @escaping () -> Void) -> some View {
        Button {
            showingMenu = false
            action()
        } label: {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }
}

private struct WebPage: UIViewRepresentable {
    let page: WKWebView

    func makeUIView(context: Context) -> WKWebView { page }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
