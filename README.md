# Focus Browser

An iPhone-first SwiftUI browser with two tabs: **YouTube** and **Snapchat**. It hides known Shorts and Spotlight entry points and blocks their feed routes inside the app. It has no address bar and does not change either installed app.

## Run locally

On a Mac with Xcode 16 or newer, open `FocusBrowser.xcodeproj`, select **FocusBrowser** and an iPhone simulator running iOS 17 or newer, then press Run. For an iPhone, select your local signing team and device in Xcode. No App Store or TestFlight setup is needed.

## Verify

- `node --check App/Resources/focus-filter.js` and `node --test tests/focus-filter.test.mjs`: syntax and focused DOM-double tests. They cover dynamic insertion, reused elements, host scoping and ordinary link preservation. They do not execute WebKit or use live sites.
- `swift test`: Swift URL-policy tests, including deceptive hosts, direct feed and hash routes, regular watch/search/chat, account routes, child frames, deep links and popups. Needs Swift 5.9 or newer; not run on the delivery machine.
- Real DOM fixture (not a site mockup): run `python3 -m http.server 8000 --bind 127.0.0.1` from the repo root, open `http://127.0.0.1:8000/tests/fixtures/focus-filter.html`, and click **Run dynamic checks** in each fixture. This uses a local fixture DOM and simulated page URL and bridge, not an actual site session.
- On the iPhone, search YouTube, play an ordinary video, return to results, and scroll until fresh results appear. Check that the Shorts tab and shelves are absent. For a direct route check, temporarily load `https://m.youtube.com/shorts/` or `https://www.snapchat.com/spotlight` in `retry()` in a local debug build and confirm the native block notice. With the official apps installed, also verify that link taps, redirects and popups never hand off to them. Test VoiceOver labels, Dynamic Type and the tab bar on a small iPhone.
- **Snapchat first:** open the Snapchat tab on an iPhone and record what the real site shows. If it offers sign-in, a tester can sign in personally, check whether Chat works and identify where Spotlight appears. Do not spoof the browser, force desktop mode, automate sign-in or work around a refusal. Stop at any compatibility restriction. No credentials or screenshots of private chats belong in a bug report.

## Support and limits

- [Snapchat’s official Chat guide](https://help.snapchat.com/hc/en-us/articles/7121575005332-How-to-Call-Snap-and-Chat-from-Snapchat-for-Web) documents desktop Chrome, Edge and Safari. It does not establish support for iPhone `WKWebView`. [Snapchat documents Spotlight](https://help.snapchat.com/hc/en-us/articles/7012271311892-What-is-Spotlight) on Snapchat for Web and at its standalone public URL. A read-only fetch reached the public Spotlight page; the Web Chat root redirected to Snapchat’s public web page and returned a generic error. That is not proof of an embedded-browser block. Logged-in Spotlight placement and Chat were not verified.
- YouTube watch/search routes are intentionally permitted, but live playback, sign-in and search were not tested in this app. Account providers may reject embedded sign-in; popups and cross-host form submissions are intentionally blocked. No user-agent override or authentication workaround is used.
- The filters target known routes and UI shapes, not individual videos or chats. A short clip at a normal `/watch` URL is not blocked. Site UI changes, translations, custom elements or new feature routes can evade hiding. WebKit’s runtime behavior, including OS handoff protection, needs device testing. This is not a parental-control or device-wide filter.
- Apple’s [navigation delegate](https://developer.apple.com/documentation/webkit/wknavigationdelegate), [`targetFrame`](https://developer.apple.com/documentation/webkit/wknavigationaction/targetframe), [`WKUIDelegate`](https://developer.apple.com/documentation/webkit/wkuidelegate), and [`WKUserScript`](https://developer.apple.com/documentation/webkit/wkuserscript) are used for navigation decisions, popup denial and main-frame DOM filtering. No [`WKContentRuleList`](https://developer.apple.com/documentation/webkit/wkcontentrulelist) is installed: no feature-only network endpoints were verified safe to block. Navigation checks are not a network proxy or general subresource filter.
- WebKit handles ordinary site cookies and credentials. The app does not collect credentials, add analytics, or use private APIs.
