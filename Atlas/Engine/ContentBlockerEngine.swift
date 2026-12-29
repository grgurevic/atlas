import Foundation
import WebKit

@MainActor
final class ContentBlockerEngine {
    static let shared = ContentBlockerEngine()

    private(set) var ruleList: WKContentRuleList?
    private var compilation: Task<WKContentRuleList?, Never>?
    private let ruleIdentifier = "atlas.content.blocker.v1"

    private let trackingParams: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id",
        "fbclid", "gclid", "dclid", "msclkid", "mc_cid", "mc_eid",
        "igshid", "si", "ref_src", "ref_url", "spm", "yclid", "_hsenc", "_hsmi"
    ]

    private init() {}

    func compileIfNeeded() async -> WKContentRuleList? {
        if let existing = ruleList { return existing }
        if let compilation { return await compilation.value }
        let task = Task { await compile() }
        compilation = task
        let result = await task.value
        compilation = nil
        return result
    }

    private func compile() async -> WKContentRuleList? {
        guard let store = WKContentRuleListStore.default() else { return nil }
        do {
            let compiled = try await store.compileContentRuleList(
                forIdentifier: ruleIdentifier,
                encodedContentRuleList: Self.rulesJSON
            )
            self.ruleList = compiled
            return compiled
        } catch {
            return nil
        }
    }

    func stripTrackingParameters(from url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems, !items.isEmpty else {
            return url
        }
        let filtered = items.filter { !trackingParams.contains($0.name.lowercased()) }
        guard filtered.count != items.count else { return url }
        components.queryItems = filtered.isEmpty ? nil : filtered
        return components.url ?? url
    }

    private static let rulesJSON = #"""
    [
        {"trigger": {"url-filter": "doubleclick\\.net", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "googlesyndication\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "googleadservices\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "adservice\\.google\\.", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "pagead2\\.googlesyndication", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "googletagmanager\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "google-analytics\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "analytics\\.google\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "connect\\.facebook\\.net", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "facebook\\.com/tr", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "pixel\\.advertising\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "ads\\.twitter\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "analytics\\.tiktok\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "bat\\.bing\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "hotjar\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "segment\\.io", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "mixpanel\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "amplitude\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "fullstory\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "clarity\\.ms", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "criteo\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "outbrain\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "taboola\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "amazon-adsystem\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "adnxs\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "rubiconproject\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "pubmatic\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "openx\\.net", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "casalemedia\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "scorecardresearch\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "quantserve\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "onetrust\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "cookielaw\\.org", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "quantcast\\.mgr\\.consensu\\.org", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "consent\\.cookiebot\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "cdn\\.privacy-mgmt\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "trustarc\\.com", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": "didomi\\.io", "load-type": ["third-party"]}, "action": {"type": "block"}},
        {"trigger": {"url-filter": ".*"}, "action": {"type": "css-display-none", "selector": "#onetrust-consent-sdk, #CybotCookiebotDialog, .fc-consent-root, .qc-cmp2-container, [id*='cookie-banner'], [class*='cookie-banner'], [id*='cookie-consent'], [class*='cookie-consent'], [aria-label*='cookie' i][role='dialog']"}}
    ]
    """#
}
