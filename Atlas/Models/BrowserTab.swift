import SwiftUI

struct BrowserTab: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var spaceID: UUID
    var urlString: String
    var title: String
    var isPrivate: Bool
    var isPinned: Bool
    var isArchived: Bool
    var lastAccessed: Date
    var blockingEnabled: Bool

    var url: URL? { URL(string: urlString) }

    var displayHost: String {
        guard let host = url?.host, !host.isEmpty else {
            return urlString.isEmpty ? "New Tab" : urlString
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var displayTitle: String {
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        return displayHost
    }

    var faviconURL: URL? {
        guard !isPrivate, let host = url?.host, !host.isEmpty else { return nil }
        return URL(string: "https://www.google.com/s2/favicons?domain=\(host)&sz=64")
    }
}
