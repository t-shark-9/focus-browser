import SwiftUI
import WebKit

@main
struct FocusBrowserApp: App {
    var body: some Scene {
        WindowGroup { BrowserTabs() }
    }
}

private struct BrowserTabs: View {
    @State private var selected = FocusSite.youtube

    var body: some View {
        TabView(selection: $selected) {
            SiteScreen(site: .youtube, active: selected == .youtube)
                .tabItem { Label("YouTube", systemImage: "play.rectangle") }
                .tag(FocusSite.youtube)
            SiteScreen(site: .snapchat, active: selected == .snapchat)
                .tabItem { Label("Snapchat", systemImage: "bubble.left") }
                .tag(FocusSite.snapchat)
        }
    }
}

@MainActor
private struct SiteScreen: View {
    let site: FocusSite
    let active: Bool
    @StateObject private var browser: SiteBrowser
    @State private var showCompatibility = false

    init(site: FocusSite, active: Bool) {
        self.site = site
        self.active = active
        _browser = StateObject(wrappedValue: SiteBrowser(site: site))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let notice = browser.notice {
                    HStack {
                        Text(notice).font(.footnote)
                        Spacer(minLength: 8)
                        Button { browser.notice = nil } label: {
                            Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Dismiss message")
                    }
                    .padding(.leading)
                    .background(.regularMaterial)
                }
                ZStack {
                    WebSurface(webView: browser.webView)
                        .accessibilityHidden(browser.problem != nil)
                    if let problem = browser.problem {
                        ContentUnavailableView {
                            Label("Page unavailable", systemImage: "exclamationmark.circle")
                        } description: {
                            Text(problem)
                        } actions: {
                            Button("Try again") { browser.retry() }.buttonStyle(.borderedProminent)
                        }
                        .background(Color(uiColor: .systemBackground))
                    }
                }
                .overlay(alignment: .top) {
                    if browser.loading {
                        ProgressView().progressViewStyle(.linear).accessibilityLabel("Loading \(site.title)")
                    }
                }
            }
            .navigationTitle(site.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { browser.back() } label: { Image(systemName: "chevron.backward") }
                        .accessibilityLabel("Go back")
                        .disabled(!browser.canGoBack)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if site == .snapchat {
                        Button { showCompatibility = true } label: { Image(systemName: "info.circle") }
                            .accessibilityLabel("Snapchat compatibility")
                    }
                    Button { browser.retry() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Reload page")
                        .disabled(browser.loading)
                }
            }
            .alert("Snapchat compatibility", isPresented: $showCompatibility) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Snapchat documents desktop browser support. Sign-in and Chat may not work in this iPhone app. Focus Browser does not bypass Snapchat’s browser checks.")
            }
        }
        .task(id: active) { if active { browser.start() } }
    }
}

private struct WebSurface: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
