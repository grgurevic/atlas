import SwiftUI

struct TabOverviewView: View {
    let store: BrowserStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace
    @GestureState private var magnification = 1.0

    var body: some View {
        let overviewVisible = store.showsTabOverview
        ZStack {
            // Always-opaque backdrop prevents dark corner voids during mid-flight reversals
            if store.debug.ditherSheets {
                DitherBackdropView(
                    tint: Color.primary.opacity(0.42),
                    intensity: 0.72,
                    startYFraction: 0.44,
                    cellSize: 5.0
                )
            } else {
                Color(.systemBackground).ignoresSafeArea()
            }

            if store.isViewingPrivate && store.lockPrivateTabs && !store.isPrivateUnlocked {
                PrivateLockedView(store: store)
                    .transition(.opacity)
            } else {
                Group {
                    if store.overviewTabs.isEmpty && !store.tabQuery.isEmpty {
                        ContentUnavailableView.search(text: store.tabQuery)
                    } else if store.overviewTabs.isEmpty {
                        EmptyTabOverview(store: store)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        switch store.overviewLayout {
                        case .stack:
                            StackTabLayout(store: store, tabNamespace: tabNamespace)
                        case .grid:
                            GridTabLayout(store: store, tabNamespace: tabNamespace)
                        case .list:
                            ListTabLayout(store: store, tabNamespace: tabNamespace)
                        }
                    }
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.16), value: store.overviewLayout)
                .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.14), value: store.tabSegment)
                .scaleEffect(reduceMotion ? 1 : min(1.05, max(0.94, 1 + (magnification - 1) * 0.18)))
                .scaleEffect(reduceMotion || overviewVisible ? 1.0 : 1.14)
                .opacity(overviewVisible ? 1 : 0)
                .animation(reduceMotion ? .easeOut(duration: 0.16) : store.debug.spring, value: overviewVisible)
                .simultaneousGesture(
                    MagnifyGesture()
                        .updating($magnification) { value, magnification, _ in
                            magnification = value.magnification
                        }
                        .onEnded { value in
                            if value.magnification < 0.82 {
                                store.overviewLayout = store.overviewLayout.pinchedIn()
                            } else if value.magnification > 1.22 {
                                store.overviewLayout = store.overviewLayout.spreadOut()
                            }
                        }
                )
            }
        }
        .sensoryFeedback(.selection, trigger: store.overviewLayout)
    }
}

struct RecentlyClosedTabsSheet: View {
    let store: BrowserStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack { tabList }
    }

    private var tabList: some View {
        List(store.recentlyClosedTabs) { tab in
            Button {
                dismiss()
                store.reopenClosedTab(tab.id)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tab.displayTitle)
                        .foregroundStyle(.primary)
                    Text(tab.displayHost)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
        }
        .overlay {
            if store.recentlyClosedTabs.isEmpty {
                ContentUnavailableView("No Recently Closed Tabs", systemImage: "clock.arrow.circlepath")
            }
        }
        .navigationTitle("Recently Closed")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
    }
}

private struct PrivateLockedView: View {
    let store: BrowserStore

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "faceid")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.secondary)
            Text("Private Browsing Locked")
                .font(.title3.weight(.semibold))
            Text("Use Face ID or your passcode to view your private tabs.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button("Unlock") {
                Task { await store.unlockPrivateTabs() }
            }
            .buttonStyle(.borderedProminent)
            .tint(AtlasColors.control)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            await store.unlockPrivateTabs()
        }
    }
}

struct OverviewBookmarksBar: View {
    let store: BrowserStore
    private var appearance = BookmarkAppearance()

    var body: some View {
        let tiles = appearance.layout == .tiles
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(appearance.sorted(store.bookmarks)) { bookmark in
                    Button {
                        store.openURLOrQuery(bookmark.urlString, inNewTab: true, isPrivate: false)
                    } label: {
                        BookmarkLabel(item: bookmark, tiles: tiles, compact: true)
                            .padding(8)
                            .frame(width: tiles ? appearance.size.width : appearance.size.width + 105)
                            .background(.primary.opacity(0.08), in: .rect(cornerRadius: 16))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Copy Link", systemImage: "doc.on.doc") { UIPasteboard.general.string = bookmark.urlString }
                        DestructiveMenuAction("Remove Bookmark", systemImage: "trash") {
                            store.removeBookmark(bookmark)
                        }
                    }
                }
            }
            .padding(8)
        }
        .scrollIndicators(.hidden)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct OptionalGlassCard: ViewModifier {
    let enabled: Bool
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        if enabled {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content
        }
    }
}

struct OptionalGlassListRow: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.glassEffect(.regular, in: .rect(cornerRadius: 20))
        } else {
            content.background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground).opacity(0.75))
            }
        }
    }
}
