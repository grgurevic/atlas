import SwiftUI
import WebKit

struct PersistedState: Codable {
    var useSpaces: Bool?
    var spaces: [BrowserSpace]
    var activeSpaceID: UUID
    var tabs: [BrowserTab]
    var history: [HistoryEntry]
    var bookmarks: [BookmarkItem]
    var searchEngine: SearchEngine
    var globalBlockingEnabled: Bool
    var hiddenSelectorsByDomain: [String: [String]]
    var localhostPairedHost: String
    var activeTabID: UUID?
    var downloads: [DownloadItem]?
}
