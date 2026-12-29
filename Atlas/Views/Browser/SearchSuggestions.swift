import SwiftUI

struct AddressBarMatches {
    struct Site: Identifiable {
        let title: String
        let url: String
        let icon: String
        var id: String { url }
    }

    var tabs: [BrowserTab] = []
    var sites: [Site] = []

    @MainActor
    init(store: BrowserStore, query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func matches(_ title: String, _ url: String) -> Bool {
            query.isEmpty || title.localizedCaseInsensitiveContains(query) || url.localizedCaseInsensitiveContains(query)
        }

        tabs = Array(store.tabs.filter {
            (store.showsTabOverview || store.newTabPrivateMode != nil || $0.id != store.activeTabID) &&
            !$0.isPrivate && !$0.isArchived && matches($0.displayTitle, $0.urlString)
        }.prefix(4))

        let visits = Dictionary(grouping: store.history.filter { !$0.host.isEmpty }, by: \.host)
        let frequent = visits.values.filter { $0.count > 1 }.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return $0[0].visitedAt > $1[0].visitedAt
        }
        let bookmarks = store.bookmarks.filter { matches($0.title, $0.urlString) }
            .prefix(4).map { Site(title: $0.title, url: $0.urlString, icon: "bookmark") }
        let frequentSites = frequent.compactMap { entries in
            entries.first { matches($0.title, $0.urlString) }
        }.prefix(4).map { Site(title: $0.host, url: $0.urlString, icon: "chart.bar") }
        var seen = Set(tabs.map(\.urlString))
        let recent = query.isEmpty ? [] : store.history.filter { matches($0.title, $0.urlString) }
        let candidates = bookmarks + frequentSites + recent.map { Site(title: $0.title, url: $0.urlString, icon: "clock") }
        sites = Array(candidates.filter { seen.insert($0.url).inserted }.prefix(12))

        if query.isEmpty && sites.isEmpty {
            sites = [
                Site(title: "Wikipedia", url: "https://en.wikipedia.org", icon: "globe"),
                Site(title: "GitHub", url: "https://github.com", icon: "globe"),
                Site(title: "Hacker News", url: "https://news.ycombinator.com", icon: "globe"),
                Site(title: "Are.na", url: "https://www.are.na", icon: "globe"),
                Site(title: "NASA Science", url: "https://science.nasa.gov", icon: "globe"),
            ].filter { seen.insert($0.url).inserted }
        }
    }

    func completion(for input: String) -> String? {
        guard !input.isEmpty, !input.hasPrefix("!"), !input.contains(where: \.isWhitespace) else { return nil }
        let urls = tabs.map(\.urlString) + sites.map(\.url)
        for url in urls where AddressBarInput.navigationURL(for: url) != nil {
            let withoutScheme = url.components(separatedBy: "://").last ?? url
            let withoutWWW = withoutScheme.hasPrefix("www.") ? String(withoutScheme.dropFirst(4)) : withoutScheme
            for candidate in [url, withoutScheme, withoutWWW] {
                guard candidate.count > input.count, candidate.lowercased().hasPrefix(input.lowercased()) else { continue }
                let completion = input + String(candidate.dropFirst(input.count))
                if AddressBarInput.navigationURL(for: completion) != nil { return completion }
            }
        }
        return nil
    }
}

struct SearchSuggestions: View {
    let query: String
    let privateMode: Bool
    let searchEngine: SearchEngine
    let matches: AddressBarMatches?
    let opensNewTab: Bool
    let remoteSuggestions: [String]
    let onSearch: (String) -> Void
    let onSearchSuggestion: (String) -> Void
    let onNavigate: (URL) -> Void
    let onSelectTab: (BrowserTab) -> Void

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        if privateMode && trimmedQuery.isEmpty {
            VStack(spacing: 10) {
                IncognitoIcon(size: 28)
                    .foregroundStyle(.white.opacity(0.92))
                Text("Private browsing is on")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Visits stay out of History. Closing the last private tab deletes cookies and site data.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 34)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !trimmedQuery.isEmpty {
                        if let url = AddressBarInput.navigationURL(for: trimmedQuery) {
                            suggestionRow(icon: "globe", title: trimmedQuery, subtitle: "Open URL") {
                                onNavigate(url)
                            }
                        }
                        let shortcut = SearchShortcut.parse(trimmedQuery)
                        if shortcut?.query != "" {
                            suggestionRow(icon: "magnifyingglass", title: shortcut?.query ?? trimmedQuery,
                                          subtitle: "Search with \(shortcut?.shortcut.name ?? searchEngine.rawValue)") {
                                onSearch(trimmedQuery)
                            }
                        }
                    }

                    if let matches {
                        ForEach(matches.tabs) { tab in
                            let action = opensNewTab ? "Open in New Tab" : "Switch to Tab"
                            suggestionRow(icon: "rectangle.on.rectangle", title: tab.displayTitle, subtitle: "\(action) · \(tab.displayHost)") {
                                onSelectTab(tab)
                            }
                        }

                        ForEach(matches.sites) { site in
                            if let url = AddressBarInput.navigationURL(for: site.url) {
                                suggestionRow(icon: site.icon, title: site.title, subtitle: url.host) {
                                    onNavigate(url)
                                }
                            }
                        }
                    }

                    ForEach(remoteSuggestions, id: \.self) { suggestion in
                        suggestionRow(icon: "sparkle.magnifyingglass", title: suggestion, subtitle: nil) {
                            onSearchSuggestion(suggestion)
                        }
                    }
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .frame(maxHeight: 280)
        }
    }

    private func suggestionRow(icon: String, title: String, subtitle: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(privateMode ? .white.opacity(0.8) : .secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(privateMode ? .white : .primary)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(privateMode ? .white.opacity(0.6) : .secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "arrow.up.left")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(privateMode ? .white.opacity(0.5) : .secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
