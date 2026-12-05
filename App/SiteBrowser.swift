import Combine
import Foundation
import WebKit

@MainActor
final class SiteBrowser: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    private let site: FocusSite
    private let hasFilter: Bool
    private var observers: [NSKeyValueObservation] = []
    private var started = false
    private var lastRequest: URL
    private var recovering = false
    private var replaying: URL?

    @Published var notice: String?
    @Published private(set) var problem: String?
    @Published private(set) var loading = false
    @Published private(set) var canGoBack = false

    init(site: FocusSite) {
        self.site = site
        lastRequest = site.home
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        if let file = Bundle.main.url(forResource: "focus-filter", withExtension: "js"),
           let script = try? String(contentsOf: file, encoding: .utf8) {
            config.userContentController.addUserScript(WKUserScript(
                source: script.replacingOccurrences(of: "__FOCUS_SITE__", with: site.rawValue),
                injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient
            ))
            hasFilter = true
        } else {
            hasFilter = false
        }
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsLinkPreview = false
        let bridge = FeatureBridge { [weak self] in self?.checkVisibleRoute() }
        config.userContentController.add(bridge, contentWorld: .defaultClient, name: "focusBlockedFeature")
        observers = [
            webView.observe(\.isLoading, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in if let self { self.loading = self.webView.isLoading } }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in if let self { self.canGoBack = self.webView.canGoBack } }
            },
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.checkVisibleRoute() }
            }
        ]
    }

    func start() {
        guard !started else { return }
        started = true
        retry()
    }

    func back() {
        problem = nil
        webView.goBack()
    }

    func retry() {
        guard hasFilter else {
            problem = "The page filter is missing. Rebuild Focus Browser before opening either site."
            return
        }
        problem = nil
        if let url = webView.url, NavigationPolicy.decide(url, site: site) == .allow {
            webView.reload()
        } else {
            webView.load(URLRequest(url: lastRequest))
        }
    }

    private func checkVisibleRoute() {
        guard let url = webView.url, !recovering else { return }
        let decision = NavigationPolicy.decide(url, site: site)
        guard decision != .allow else { return }
        // WebKit can change its URL without a full navigation (e.g. SPA history).
        recovering = true
        showBlock(decision)
        webView.stopLoading()
        lastRequest = site.home
        webView.load(URLRequest(url: site.home))
    }

    private func showBlock(_ decision: NavigationPolicy.Decision) {
        switch decision {
        case .allow: break
        case .feature: notice = site == .youtube ? "Shorts are blocked." : "Spotlight is blocked."
        case .popup: notice = "New windows are blocked."
        case .outside: notice = "This link can’t open in Focus Browser."
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let target: NavigationPolicy.Target
        if let frame = action.targetFrame { target = frame.isMainFrame ? .mainFrame : .subframe }
        else { target = .newWindow }
        let decision = NavigationPolicy.decide(action.request.url, site: site, target: target)
        guard decision == .allow else {
            if target != .subframe { showBlock(decision) }
            decisionHandler(.cancel)
            return
        }
        if target == .mainFrame, let url = action.request.url {
            lastRequest = url
            problem = nil
            if action.shouldPerformDownload {
                notice = "Downloads are blocked."
                decisionHandler(.cancel)
                return
            }
            // Public WKWebView.load uses an in-view request rather than trying an App Link.
            // Do not replay a cross-host POST (it may contain a sign-in form or have side effects).
            if replaying == url {
                replaying = nil
            } else if let current = webView.url?.host, current != url.host {
                decisionHandler(.cancel)
                guard action.request.httpMethod == "GET" else {
                    notice = "This form can’t switch sites in Focus Browser."
                    return
                }
                replaying = url
                webView.load(action.request)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame { replaying = nil }
        let target: NavigationPolicy.Target = response.isForMainFrame ? .mainFrame : .subframe
        let decision = NavigationPolicy.decide(response.response.url, site: site, target: target)
        if decision != .allow {
            if response.isForMainFrame { recovering = false; showBlock(decision) }
            decisionHandler(.cancel)
        } else if !response.canShowMIMEType {
            if response.isForMainFrame { recovering = false; notice = "Downloads are blocked." }
            decisionHandler(.cancel)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        showBlock(.popup)
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        recovering = false
        checkVisibleRoute()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        failed(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        failed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        recovering = false
        problem = "The web page closed unexpectedly. Reload to continue."
    }

    private func failed(_ error: any Error) {
        let error = error as NSError
        guard !(error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled),
              !(error.domain == "WebKitErrorDomain" && error.code == 102) else { return }
        recovering = false
        problem = "Check your connection and try again."
    }
}

@MainActor
private final class FeatureBridge: NSObject, WKScriptMessageHandler {
    let inspect: () -> Void

    init(inspect: @escaping () -> Void) { self.inspect = inspect }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.frameInfo.isMainFrame { inspect() }
    }
}
