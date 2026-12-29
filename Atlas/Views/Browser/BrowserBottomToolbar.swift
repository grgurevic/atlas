import SwiftUI

struct OverviewTopToolbar: ToolbarContent {
    @Bindable var store: BrowserStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Tab Mode", selection: Binding(
                get: { store.tabSegment },
                set: { newValue in
                    withAnimation(.spring(duration: 0.34, bounce: 0.14)) {
                        store.selectTabSegment(newValue)
                    }
                }
            )) {
                Label("Tabs", systemImage: "square.on.square").tag(BrowserStore.TabSegment.regular)
                Label("Pinned", systemImage: "pin").tag(BrowserStore.TabSegment.pinned)
                Label("Private", systemImage: "eyeglasses").tag(BrowserStore.TabSegment.privateTabs)
            }
            .labelStyle(.iconOnly)
            .pickerStyle(.segmented)
            .tint(AtlasColors.glassForeground)
            .frame(maxWidth: 210)
        }

        ToolbarItem(placement: .topBarLeading) {
            Button("Settings", systemImage: "gearshape") {
                store.isShowingSettings = true
            }
            .tint(AtlasColors.glassForeground)
        }

        if store.showsTabOverview && !store.isPrivateOverviewLocked && !store.isSelectingTabs {
            DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
        }
    }
}

enum BottomBarMetrics {
    static let sideInset: CGFloat = 32
    static let buttonSize: CGFloat = 48
    static let bottomLift: CGFloat = -6
}

/// Native iOS 26/27 Liquid Glass Tab Overview bottom bar (`...` | `+` | `✓`).
/// Lives inside the same `GlassEffectContainer` as `OverviewBookmarksBar` and `searchBar`
/// so the bookmarks bar joins with Liquid Glass physics and `+` morphs directly into the URL TextField.
struct OverviewBottomControls: View {
    @Bindable var store: BrowserStore
    let glassNamespace: Namespace.ID
    private var bookmarks = BookmarkAppearance()

    var body: some View {
        HStack(spacing: 0) {
            if store.isSelectingTabs {
                Button {
                    withAnimation(.snappy(duration: 0.28)) {
                        store.selectedTabIDs.removeAll()
                        store.isSelectingTabs = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: BottomBarMetrics.buttonSize, height: BottomBarMetrics.buttonSize)
                        .contentShape(.circle)
                }
                .accessibilityLabel("Cancel Selection")
                .modifier(BrowserGlassButton())
                .glassEffectID("back", in: glassNamespace)
                .glassEffectTransition(.matchedGeometry)

                Spacer(minLength: 0)

                Button(role: .destructive) {
                    withAnimation(.snappy) { store.closeSelectedTabs() }
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(AtlasColors.destructive)
                        .frame(width: BottomBarMetrics.buttonSize, height: BottomBarMetrics.buttonSize)
                        .contentShape(.circle)
                }
                .accessibilityLabel("Close Selected Tabs")
                .accessibilityValue("\(store.selectedTabIDs.count) selected")
                .disabled(store.selectedTabIDs.isEmpty)
                .modifier(BrowserGlassButton())
                .glassEffectID("cancel", in: glassNamespace)
                .glassEffectTransition(.matchedGeometry)
            } else {
                standardItems
            }
        }
        .frame(height: BottomBarMetrics.buttonSize)
    }

    @ViewBuilder
    private var standardItems: some View {
        let count = store.overviewTabs.count
        Menu {
            if count > 0 {
                Button("Select Tabs", systemImage: "checkmark.circle") {
                    withAnimation(.snappy(duration: 0.28)) {
                        store.isSelectingTabs = true
                    }
                }
            }
            if !store.isViewingPrivate {
                Button(
                    bookmarks.showBar ? "Hide Bookmarks" : "Show Bookmarks",
                    systemImage: bookmarks.showBar ? "bookmark.slash" : "bookmark"
                ) {
                    withAnimation(.spring(duration: 0.36, bounce: 0.12)) {
                        bookmarks.showBar.toggle()
                        store.isOverviewBookmarksHidden = false
                    }
                }
            }
            if !store.isViewingPrivate && !store.recentlyClosedTabs.isEmpty {
                Button("Recently Closed", systemImage: "clock.arrow.circlepath") {
                    store.showsRecentlyClosedTabs = true
                }
            }
            Menu("View", systemImage: layoutSymbol) {
                Picker("Layout", selection: $store.overviewLayout) {
                    Label("Grid", systemImage: "square.grid.2x2").tag(TabOverviewLayout.grid)
                    Label("Stack", systemImage: "rectangle.stack").tag(TabOverviewLayout.stack)
                    Label("List", systemImage: "list.bullet").tag(TabOverviewLayout.list)
                }
                if count > 1 {
                    Menu("Arrange By", systemImage: "arrow.up.arrow.down") {
                        Button("Title", action: store.arrangeVisibleTabsByTitle)
                        Button("Website", action: store.arrangeVisibleTabsByWebsite)
                        Button("Recent", action: store.arrangeVisibleTabsByRecent)
                    }
                }
            }
            if count > 0 {
                Menu("Manage Tabs", systemImage: "square.stack") {
                    Button("Copy Links", systemImage: "doc.on.doc", action: store.copyAllVisibleLinks)
                    Button("Bookmark All", systemImage: "bookmark", action: store.addBookmarksForAllVisibleTabs)
                    if store.tabSegment != .pinned {
                        Divider()
                        if !store.duplicateTabs.isEmpty {
                            DestructiveMenuAction("Close Duplicates", systemImage: "square.on.square", action: store.closeDuplicateTabs)
                        }
                        DestructiveMenuAction("Close All Unpinned Tabs", systemImage: "xmark", action: store.closeAllVisibleTabs)
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: BottomBarMetrics.buttonSize, height: BottomBarMetrics.buttonSize)
                .contentShape(.circle)
        }
        .menuOrder(.fixed)
        .menuIndicator(.hidden)
        .accessibilityLabel("Tab Options")
        .disabled(store.isPrivateOverviewLocked)
        .modifier(BrowserGlassButton())
        .glassEffectID("back", in: glassNamespace)
        .glassEffectTransition(.matchedGeometry)

        Spacer(minLength: 0)

        // Capsule glass identity matches the URL TextField ("pill") so tapping `+` morphs seamlessly into the search bar.
        Button {
            store.beginNewTab(isPrivate: store.isViewingPrivate)
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(AtlasColors.glassForeground)
                .frame(width: BottomBarMetrics.buttonSize, height: BottomBarMetrics.buttonSize)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.isViewingPrivate ? "New Private Tab" : "New Tab")
        .disabled(store.isPrivateOverviewLocked)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("pill", in: glassNamespace)
        .glassEffectTransition(.matchedGeometry)

        Spacer(minLength: 0)

        Button(action: store.returnToActiveTab) {
            Image(systemName: "checkmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: BottomBarMetrics.buttonSize, height: BottomBarMetrics.buttonSize)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Done")
        .disabled(store.overviewTabs.isEmpty)
        .glassEffect(.regular.tint(AtlasColors.confirmation).interactive(), in: .circle)
        .glassEffectID("cancel", in: glassNamespace)
        .glassEffectTransition(.matchedGeometry)
    }

    private var layoutSymbol: String {
        switch store.overviewLayout {
        case .stack: return "rectangle.stack"
        case .grid: return "square.grid.2x2"
        case .list: return "list.bullet"
        }
    }
}

/// Native iOS 26/27 Liquid Glass browsing bar (Back | AddressPill | Tabs) matching Safari's 48pt geometry.
struct BrowserToolbarControls: View {
    @Bindable var store: BrowserStore
    let pull: GestureState<CGSize>
    let glassNamespace: Namespace.ID

    private var isCollapsed: Bool { store.isToolbarCollapsed }

    var body: some View {
        HStack(spacing: 8) {
            if !isCollapsed {
                Button(action: store.goBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .disabled(!store.backAvailable && !store.canGoForward)
                .opacity((!store.backAvailable && !store.canGoForward) ? 0.35 : 1)
                .contextMenu { NavigationHistoryMenu(store: store) }
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("back", in: glassNamespace)
                .glassEffectTransition(.matchedGeometry)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }

            AddressPill(store: store, pull: pull, isCollapsed: isCollapsed)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("pill", in: glassNamespace)

            if !isCollapsed {
                tabsMenu
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("tabs", in: glassNamespace)
                    .glassEffectTransition(.matchedGeometry)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.34, bounce: 0.06), value: isCollapsed)
    }

    private var tabsMenu: some View {
        Menu {
            Button("New Tab", systemImage: "plus") { store.beginNewTab(isPrivate: false) }
            Button("New Private Tab", systemImage: "eyeglasses") { store.beginNewTab(isPrivate: true) }
            Button(store.isViewingPrivate ? "Switch to Tabs" : "Switch to Private",
                   systemImage: store.isViewingPrivate ? "rectangle.stack" : "lock") {
                store.switchModeFromTabMenu(isPrivate: !store.isViewingPrivate)
            }
            if !store.isViewingPrivate && !store.recentlyClosedTabs.isEmpty {
                Button("Undo Close Tab", systemImage: "arrow.uturn.backward", action: store.undoCloseTab)
            }
            if let tab = store.activeTab {
                Divider()
                DestructiveMenuAction("Close Tab", systemImage: "xmark") { store.closeTab(tab) }
            }
        } label: {
            Image(systemName: store.isViewingPrivate ? "eyeglasses" : "square.on.square")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 48, height: 48)
                .contentShape(.circle)
                .accessibilityLabel("Tabs")
        } primaryAction: {
            store.openTabOverview()
        }
        .buttonStyle(.plain)
        .menuOrder(.fixed)
        .menuIndicator(.hidden)
    }
}

private struct BrowserGlassButton: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.plain)
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(AtlasColors.glassForeground)
            .frame(width: 48, height: 48)
            .contentShape(.circle)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}
