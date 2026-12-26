import Combine
import UIKit
import WebKit

/// Only user-initiated page navigation and passive CDN caching. Never replay game API requests.
@MainActor
final class GameSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    enum Notice: Identifiable {
        case external(URL)
        case blocked(String?)
        case website(String, String, (Bool) -> Void, Bool)

        var id: String {
            switch self {
            case .external: "external"
            case .blocked: "blocked"
            case .website: "website"
            }
        }
    }

    @Published private(set) var current: WKWebView
    @Published private(set) var host = ""
    @Published private(set) var bookmarkRoute: String?
    @Published private(set) var loading = false {
        didSet {
            if !loading { endPullRefresh() }
        }
    }
    @Published private(set) var progress = 0.0
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var failure: String?
    @Published var notice: Notice?
    @Published private(set) var accelerationActive = false

    let main: WKWebView
    var hasPopup: Bool { current !== main }
    private var observers = Set<AnyCancellable>()
    private var started = false
    private var initialURL: URL
    private var setup: Task<Void, Never>?

    init(store: WKWebsiteDataStore? = nil, launchURL: URL = NavigationPolicy.homeURL,
         assets: AssetCache? = nil) {
        initialURL = GameBookmark.route(for: launchURL) == nil ? NavigationPolicy.homeURL : launchURL
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store ?? .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        if #available(iOS 18.4, *), let assets {
            config.setURLSchemeHandler(AssetHandler(cache: assets), forURLScheme: AssetRoute.scheme)
            config.webExtensionController = WKWebExtensionController()
        }
        let page = WKWebView(frame: .zero, configuration: config)
        main = page
        current = page
        super.init()
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        page.scrollView.alwaysBounceVertical = true
        page.scrollView.refreshControl = refresh
        display(page)
    }

    @objc private func pullToRefresh() {
        guard current === main, !main.isLoading, notice == nil, failure == nil,
              let url = main.url, url.host == NavigationPolicy.homeURL.host,
              NavigationPolicy.decide(url) == .allow else {
            endPullRefresh()
            return
        }
        if main.reload() == nil { endPullRefresh() }
    }

    private func endPullRefresh() {
        if let refresh = main.scrollView.refreshControl, refresh.isRefreshing {
            refresh.endRefreshing()
        }
    }

    private func display(_ page: WKWebView) {
        endPullRefresh()
        observers.removeAll()
        failure = nil
        current = page
        page.navigationDelegate = self
        page.uiDelegate = self
        page.allowsBackForwardNavigationGestures = true
        page.publisher(for: \.url)
            .map { $0?.host(percentEncoded: true) ?? "" }.assign(to: \.host, onWeak: self, in: &observers)
        page.publisher(for: \.url)
            .map { $0.flatMap(GameBookmark.route(for:)) }
            .removeDuplicates()
            .assign(to: \.bookmarkRoute, onWeak: self, in: &observers)
        page.publisher(for: \.isLoading).assign(to: \.loading, onWeak: self, in: &observers)
        page.publisher(for: \.estimatedProgress).assign(to: \.progress, onWeak: self, in: &observers)
        page.publisher(for: \.canGoBack).assign(to: \.canGoBack, onWeak: self, in: &observers)
        page.publisher(for: \.canGoForward).assign(to: \.canGoForward, onWeak: self, in: &observers)
    }

    func start() {
        guard !started else { return }
        started = true
        if #available(iOS 18.4, *), let controller = main.configuration.webExtensionController {
            setup = Task { [weak self] in
                let loaded: Bool
                do {
                    try await AssetRules.load(into: controller)
                    loaded = true
                } catch {
                    loaded = false
                }
                guard !Task.isCancelled, let self else { return }
                accelerationActive = loaded
                navigate(to: initialURL)
            }
        } else {
            navigate(to: initialURL)
        }
    }

    func openBookmark(_ url: URL) {
        guard GameBookmark.route(for: url) != nil else { return }
        initialURL = url
        if main.url != nil || setup == nil { navigate(to: url) }
    }

    func loadHome() {
        navigate(to: NavigationPolicy.homeURL)
    }

    private func navigate(to url: URL) {
        setup = nil
        if hasPopup { closePopup() }
        failure = nil
        main.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy))
    }

    func closePopup() {
        guard hasPopup else { return }
        current.stopLoading()
        current.uiDelegate = nil
        current.navigationDelegate = nil
        display(main)
    }

    func finish() {
        endPullRefresh()
        setup?.cancel()
        if case .website(_, _, let answer, _) = notice { answer(false) }
        notice = nil
        closePopup()
        main.stopLoading()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // Leave ordinary subframe requests and every subresource under the site's control.
        if action.targetFrame?.isMainFrame == false {
            decisionHandler(.allow)
            return
        }
        guard let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }
        switch NavigationPolicy.decide(url) {
        case .allow:
            decisionHandler(.allow)
        case .confirmExternal:
            decisionHandler(.cancel)
            guard webView === current, notice == nil else { return }
            // Never hand off an automatic redirect or form to another app.
            notice = action.navigationType == .linkActivated && action.request.httpMethod == "GET"
                ? .external(url) : .blocked(url.host(percentEncoded: true))
        case .block:
            decisionHandler(.cancel)
            if webView === current && notice == nil {
                notice = .blocked(url.absoluteString == "about:blank" ? "about:blank" : url.host(percentEncoded: true))
            }
        }
    }

    // Give a sign-in window WebKit's provided configuration so its opener relationship survives.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard !hasPopup, action.targetFrame == nil, let url = action.request.url,
              NavigationPolicy.decide(url) == .allow else { return nil }
        let popup = WKWebView(frame: .zero, configuration: configuration)
        display(popup)
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === current { closePopup() }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if webView === current { failure = nil }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        report(error, in: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error, in: webView)
    }

    private func report(_ error: Error, in page: WKWebView) {
        guard page === current else { return }
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        // A denied navigation shouldn't replace the existing page with a load error.
        if e.domain == "WebKitErrorDomain" && e.code == 102 { return }
        failure = (e.domain == NSURLErrorDomain && e.code == NSURLErrorNotConnectedToInternet)
            ? "当前没有网络连接，请检查网络后重试。" : "请检查网络连接，或稍后重新打开游戏官网。"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === current {
            endPullRefresh()
            failure = "网页进程已停止，请重新打开游戏官网。"
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard webView === current, notice == nil else { completionHandler(); return }
        notice = .website(frame.securityOrigin.host, message, { _ in completionHandler() }, false)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard webView === current, notice == nil else { completionHandler(false); return }
        notice = .website(frame.securityOrigin.host, message, completionHandler, true)
    }
}

private extension Publisher where Failure == Never {
    func assign<T: AnyObject>(to path: ReferenceWritableKeyPath<T, Output>,
                              onWeak object: T, in subscriptions: inout Set<AnyCancellable>) {
        sink { [weak object] value in object?[keyPath: path] = value }.store(in: &subscriptions)
    }
}
