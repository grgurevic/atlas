import Foundation
import Observation
import WebKit

struct WebsiteOptions: Codable, Equatable {
    var zoom: CGFloat = 1
    var desktop = false
    var blocking = true
    var reader = false
    var blockCapture = false
}

@MainActor @Observable
final class WebsitePreferences {
    private static let key = "atlas.websiteOptions"
    private var saved: [String: WebsiteOptions]
    private var ephemeral: [String: WebsiteOptions] = [:]

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key) ?? Data()
        saved = (try? JSONDecoder().decode([String: WebsiteOptions].self, from: data)) ?? [:]
    }

    func options(for url: URL?, isPrivate: Bool) -> WebsiteOptions {
        guard let host = url?.host?.lowercased() else { return WebsiteOptions() }
        return (isPrivate ? ephemeral : saved)[host] ?? WebsiteOptions()
    }

    func set(_ options: WebsiteOptions, for tab: BrowserTab) {
        guard let host = tab.url?.host?.lowercased() else { return }
        let value = options == WebsiteOptions() ? nil : options
        if tab.isPrivate {
            ephemeral[host] = value
        } else {
            saved[host] = value
            if let data = try? JSONEncoder().encode(saved) {
                UserDefaults.standard.set(data, forKey: Self.key)
            }
        }
    }

    func clearPrivateSession() { ephemeral.removeAll() }
}

extension BrowserStore {
    var currentWebView: WKWebView? {
        activeTabID.flatMap { WebViewManager.shared.existingWebView(for: $0) }
    }

    var currentWebsite: WebsiteOptions {
        guard let tab = activeTab else { return WebsiteOptions() }
        return websites.options(for: tab.url, isPrivate: tab.isPrivate)
    }

    func synchronizeRules() {
        for tab in tabs {
            let options = websites.options(for: tab.url, isPrivate: tab.isPrivate)
            WebViewManager.shared.applyContentBlocking(globalBlockingEnabled && options.blocking, to: tab.id)
        }
    }

    func refreshBlocking() {
        synchronizeRules()
        saveState()
    }

    func updateWebsite(_ change: (inout WebsiteOptions) -> Void) {
        guard let tab = activeTab else { return }
        let original = currentWebsite
        var options = original
        change(&options)
        websites.set(options, for: tab)
        for peer in tabs where peer.isPrivate == tab.isPrivate && peer.url?.host == tab.url?.host {
            WebViewManager.shared.existingWebView(for: peer.id)?.pageZoom = options.zoom
        }
        if options.blocking != original.blocking { synchronizeRules() }
        if options.desktop != original.desktop || options.blocking != original.blocking { reload() }
    }

    func toggleBlockingForActiveTab() {
        guard globalBlockingEnabled else {
            showToast("Enable blocking in Settings first")
            return
        }
        updateWebsite { $0.blocking.toggle() }
        showToast(currentWebsite.blocking ? "Blocking enabled" : "Blocking paused for site")
    }

    func adjustPageZoom(delta: CGFloat? = nil) {
        updateWebsite { options in
            let current = options.zoom
            options.zoom = delta.map { min(2, max(0.5, ((current + $0) * 20).rounded() / 20)) } ?? 1
        }
        showToast("Zoom \(Int((currentWebsite.zoom * 100).rounded()))%")
    }
}
