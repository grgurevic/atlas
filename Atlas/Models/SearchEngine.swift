import SwiftUI

enum SearchEngine: String, CaseIterable, Codable, Sendable, Identifiable {
    case google = "Google"
    case kagi = "Kagi"
    case duckDuckGo = "DuckDuckGo"
    case perplexity = "Perplexity"

    var id: String { rawValue }

    func searchURL(for query: String) -> URL? {
        let endpoint: String
        switch self {
        case .google: endpoint = "https://www.google.com/search"
        case .kagi: endpoint = "https://kagi.com/search"
        case .duckDuckGo: endpoint = "https://duckduckgo.com/"
        case .perplexity: endpoint = "https://www.perplexity.ai/search"
        }
        return Self.queryURL(endpoint, items: [URLQueryItem(name: "q", value: query)])
    }

    static func queryURL(_ endpoint: String, items: [URLQueryItem]) -> URL? {
        var components = URLComponents(string: endpoint)
        components?.queryItems = items
        // Form-style query parsers treat a literal plus as a space.
        let query = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = query
        return components?.url
    }
}

enum AddressBarInput {
    static func navigationURL(for input: String) -> URL? {
        let lowercased = input.lowercased()
        if lowercased.hasPrefix("https://") || lowercased.hasPrefix("http://") {
            guard let url = URL(string: input), let host = url.host, !host.isEmpty else { return nil }
            return url
        }

        guard !input.contains(where: \.isWhitespace),
              let components = URLComponents(string: "http://\(input)"),
              components.user == nil, components.password == nil,
              let host = components.host?.lowercased()
        else { return nil }

        if host == "localhost" || host.hasSuffix(".localhost") || host.hasPrefix("[") {
            return components.url
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2,
              labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } })
        else { return nil }

        if labels.count == 4 && labels.allSatisfy({ UInt8($0) != nil }) {
            return components.url
        }
        guard labels.last?.first?.isLetter == true else { return nil }
        var secureComponents = components
        secureComponents.scheme = "https"
        return secureComponents.url
    }

    static func allowsRemoteSuggestions(for input: String) -> Bool {
        guard input.count >= 2, !input.hasPrefix("!"), navigationURL(for: input) == nil else { return false }
        let first = input.prefix(while: { !$0.isWhitespace })
        return !first.contains(where: { "./:@\\?#%[]".contains($0) })
            && !first.lowercased().hasPrefix("localhost")
    }
}

