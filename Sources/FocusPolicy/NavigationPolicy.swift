import Foundation

public enum FocusSite: String, CaseIterable, Identifiable {
    case youtube, snapchat
    public var id: String { rawValue }
    public var title: String { self == .youtube ? "YouTube" : "Snapchat" }
    public var home: URL {
        switch self {
        case .youtube: URL(string: "https://m.youtube.com/")!
        case .snapchat: URL(string: "https://web.snapchat.com/")!
        }
    }
}

public enum NavigationPolicy {
    public enum Target: Equatable { case mainFrame, subframe, newWindow }
    public enum Decision: Equatable { case allow, feature, outside, popup }

    public static func decide(_ url: URL?, site: FocusSite, target: Target = .mainFrame) -> Decision {
        if target == .newWindow { return .popup }
        guard let url else { return .outside }
        if target == .subframe, ["about:blank", "about:srcdoc"].contains(url.absoluteString) { return .allow }
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", let host = parts.host?.lowercased(),
              !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.port == nil || parts.port == 443 else { return .outside }
        if isFeature(url, site: site) { return .feature }

        // Ordinary HTTPS frames can support embedded media or verification. A frame's
        // attempt to navigate the top-level page is evaluated as a main-frame action.
        if target == .subframe { return .allow }
        switch site {
        case .youtube:
            return ["youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be",
                    "consent.youtube.com", "accounts.google.com", "consent.google.com"].contains(host)
                ? .allow : .outside
        case .snapchat:
            if ["web.snapchat.com", "accounts.snapchat.com"].contains(host) { return .allow }
            // Allow the public site to route to Chat or display its compatibility notice.
            if ["snapchat.com", "www.snapchat.com"].contains(host),
               ["", "/", "/web", "/web/"].contains(parts.path.lowercased()) { return .allow }
            return .outside
        }
    }

    public static func isFeature(_ url: URL, site: FocusSite) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased() else { return false }
        let hosts = site == .youtube
            ? ["youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be"]
            : ["snapchat.com", "www.snapchat.com", "web.snapchat.com", "t.snapchat.com", "story.snapchat.com"]
        guard hosts.contains(host) else { return false }
        let path = decoded(components.percentEncodedPath)
        if matches(path, site: site) { return true }
        if let fragment = components.percentEncodedFragment {
            let route = decoded(fragment)
            if route.hasPrefix("/") || route.hasPrefix("!/") {
                return matches(String(route.split(separator: "?", maxSplits: 1).first ?? ""), site: site)
            }
        }
        return false
    }

    private static func decoded(_ value: String) -> String {
        var result = value
        for _ in 0..<3 {
            guard let next = result.removingPercentEncoding, next != result else { break }
            result = next
        }
        return result.lowercased().replacingOccurrences(of: "\\", with: "/")
    }

    private static func matches(_ path: String, site: FocusSite) -> Bool {
        var segments: [Substring] = []
        for part in path.split(separator: "/") {
            if part == "." { continue }
            if part == ".." { if !segments.isEmpty { segments.removeLast() }; continue }
            segments.append(part)
        }
        if segments.first == "!" { segments.removeFirst() }
        switch site {
        case .youtube:
            return segments.first == "shorts" || segments.starts(with: ["feed", "shorts"])
                || (segments.count == 2 && segments.last == "shorts"
                    && segments.first?.hasPrefix("@") == true)
                || (segments.count == 3 && segments.last == "shorts"
                    && ["channel", "c", "user"].contains(segments.first ?? ""))
        case .snapchat:
            // Public shared Spotlight URLs can include a locale prefix.
            if let prefix = segments.first, prefix.range(of: #"^[a-z]{2}(?:[-_][a-z]{2,4}){0,2}$"#,
                                                           options: .regularExpression) != nil {
                segments.removeFirst()
            }
            return segments.first == "spotlight" || segments.starts(with: ["discover", "spotlight"])
        }
    }
}
