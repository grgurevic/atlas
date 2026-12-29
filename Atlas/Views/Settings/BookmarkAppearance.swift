import SwiftUI

enum BookmarkLayout: String, CaseIterable {
    case rows = "Rows"
    case tiles = "Tiles"
}

enum BookmarkSize: String, CaseIterable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"

    var icon: CGFloat {
        switch self {
        case .small: 20
        case .medium: 26
        case .large: 34
        }
    }

    var width: CGFloat { icon * 3 + 10 }
}

enum BookmarkOrder: String, CaseIterable {
    case newest = "Newest First"
    case oldest = "Oldest First"
    case title = "Title"
    case website = "Website"
}

struct BookmarkAppearance: DynamicProperty {
    @AppStorage("bookmarks.layout") var layout = BookmarkLayout.tiles
    @AppStorage("bookmarks.size") var size = BookmarkSize.medium
    @AppStorage("bookmarks.order") var order = BookmarkOrder.newest
    @AppStorage("bookmarks.showBar") var showBar = true
    @AppStorage("bookmarks.showHost") var showHost = false
    @AppStorage("bookmarks.showIcons") var showIcons = true

    func sorted(_ items: [BookmarkItem]) -> [BookmarkItem] {
        items.sorted { lhs, rhs in
            switch order {
            case .newest: lhs.createdAt > rhs.createdAt
            case .oldest: lhs.createdAt < rhs.createdAt
            case .title: lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            case .website: lhs.host.localizedStandardCompare(rhs.host) == .orderedAscending
            }
        }
    }
}

struct BookmarkSettings: View {
    let store: BrowserStore
    private var appearance = BookmarkAppearance()

    var body: some View {
        Form {
            Section("Layout") {
                Picker("Layout", selection: appearance.$layout) {
                    ForEach(BookmarkLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Size", selection: appearance.$size) {
                    ForEach(BookmarkSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Sort By", selection: appearance.$order) {
                    ForEach(BookmarkOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                SettingsSwitch("Website Icons", isOn: appearance.$showIcons)
                SettingsSwitch("Website Addresses", isOn: appearance.$showHost)
            }
            Section("Tab Overview") {
                SettingsSwitch("Show Bookmarks", isOn: appearance.$showBar)
                if appearance.showBar {
                    @Bindable var debug = store.debug
                    SettingsSwitch("Keep Visible While Scrolling", isOn: $debug.fixedBookmarks)
                        .onChange(of: debug.fixedBookmarks) { store.isOverviewBookmarksHidden = false }
                }
            }
            Section {
                NavigationLink("Manage Bookmarks") { BookmarksListView(store: store) }
            }
        }
        .navigationTitle("Bookmarks")
    }
}

struct BookmarkLabel: View {
    let item: BookmarkItem
    let tiles: Bool
    var compact = false
    private var appearance = BookmarkAppearance()

    var body: some View {
        let layout = tiles ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if appearance.showIcons {
                FaviconView(url: URL(string: "https://www.google.com/s2/favicons?domain=\(item.host)&sz=96"),
                            size: appearance.size.icon)
            }
            VStack(alignment: tiles ? .center : .leading, spacing: 2) {
                Text(item.title)
                    .font(tiles ? .caption.weight(.medium) : .body)
                    .lineLimit(compact ? 1 : 2)
                if appearance.showHost || (!tiles && !compact) {
                    Text(appearance.showHost ? item.host : item.folder)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, minHeight: appearance.size.icon + 16, alignment: tiles ? .center : .leading)
        .contentShape(.rect)
    }
}
