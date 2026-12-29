import Foundation

struct SearchShortcut: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var alias = ""
    var template = ""

    static let key = "addressBar.shortcuts"
    static let defaults = [
        SearchShortcut(name: "Google", alias: "!g", template: "https://www.google.com/search?q=%s"),
        SearchShortcut(name: "YouTube", alias: "!yt", template: "https://www.youtube.com/results?search_query=%s"),
        SearchShortcut(name: "GitHub", alias: "!gh", template: "https://github.com/search?q=%s")
    ]

    static var saved: [SearchShortcut] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return defaults }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? defaults
    }

    static func parse(_ input: String) -> (shortcut: Self, query: String)? {
        guard input.hasPrefix("!") else { return nil }
        let parts = input.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard let token = parts.first, let shortcut = saved.first(where: { $0.alias == token.lowercased() })
        else { return nil }
        return (shortcut, parts.count == 2 ? String(parts[1]) : "")
    }

    func url(for query: String) -> URL? {
        let parts = template.components(separatedBy: "%s")
        guard parts.count == 2, parts[0].hasPrefix("https://"),
              parts[0].dropFirst(8).contains("/"),
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: parts[0] + encoded + parts[1]),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return url
    }
}
