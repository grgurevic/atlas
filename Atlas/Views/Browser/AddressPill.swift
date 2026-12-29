import SwiftUI
import WebKit

/// Native iOS 26/27 Liquid Glass address pill for Atlas.
/// Collapses smoothly inside a `GlassEffectContainer` and supports swipe-up for
/// Tab Overview and horizontal swipe for switching adjacent tabs.
struct AddressPill: View {
    let store: BrowserStore
    let pull: GestureState<CGSize>
    let isCollapsed: Bool

    @State private var showsWebsiteSettings = false
    @GestureState private var horizontalDrag: CGFloat = 0

    private var isOnLastTab: Bool {
        let list = store.visibleTabs
        guard let current = store.activeTabID,
              let idx = list.firstIndex(where: { $0.id == current }) else {
            return true
        }
        return idx == list.count - 1
    }

    private var isLoading: Bool {
        store.pageLoadingProgress > 0.02 && store.pageLoadingProgress < 0.99
    }

    var body: some View {
        let host = store.activeTab?.displayHost

        HStack(spacing: 4) {
            if !isCollapsed {
                pageMenu
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            }

            Button(action: activate) {
                Text(host ?? "Atlas")
                    .font(isCollapsed ? .caption.weight(.medium) : .subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: isCollapsed ? nil : .infinity)
                    .frame(height: isCollapsed ? 32 : 48)
                    .padding(.horizontal, isCollapsed ? 14 : 4)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCollapsed ? "Expand browser controls" : "Address bar")
            .accessibilityValue(host ?? "")

            if !isCollapsed {
                reloadButton
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .padding(.horizontal, isCollapsed ? 0 : 6)
        .frame(maxWidth: isCollapsed ? nil : .infinity)
        .frame(height: isCollapsed ? 32 : 48)
        .offset(x: horizontalDrag * 0.34)
        .overlay(alignment: .trailing) {
            if horizontalDrag < -26, isOnLastTab {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 14)
                    .transition(.opacity)
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .updating(pull) { value, offset, transaction in
                    let t = value.translation
                    guard t.height < 0, offset != .zero || -t.height > abs(t.width) else {
                        offset = .zero
                        return
                    }
                    transaction.animation = .interactiveSpring(response: store.debug.response, dampingFraction: 0.84)
                    offset = t
                }
                .updating($horizontalDrag) { value, offset, transaction in
                    let t = value.translation
                    if !isCollapsed && abs(t.width) > abs(t.height) {
                        transaction.animation = .interactiveSpring(response: 0.14, dampingFraction: 0.86)
                        offset = min(64, max(-64, t.width))
                    }
                }
                .onEnded { value in
                    let t = value.translation
                    if t.height < -10 && (pull.wrappedValue != .zero || -t.height > abs(t.width)) {
                        if -t.height - value.velocity.height * 0.12 > store.debug.threshold {
                            store.finishPageDrag()
                        }
                        return
                    }
                    let horizontal = t.width + value.velocity.width * 0.08
                    if !isCollapsed && abs(horizontal) > max(40, abs(t.height)) {
                        store.switchToAdjacentTab(direction: horizontal < 0 ? 1 : -1)
                    }
                }
        )
        .contextMenu {
            Button("New Private Tab", systemImage: "eyeglasses") {
                store.beginNewTab(isPrivate: true)
            }
            Button("Paste and Go", systemImage: "doc.on.clipboard") {
                if let text = UIPasteboard.general.string, !text.isEmpty {
                    store.openURLOrQuery(text)
                }
            }
        }
        .sheet(isPresented: $showsWebsiteSettings) { WebsiteSettings(store: store) }
        .sensoryFeedback(.selection, trigger: store.activeTabID)
        .sensoryFeedback(.impact(weight: .light), trigger: store.isShowingOverview)
    }

    // MARK: - Controls

    private var pageMenu: some View {
        Menu {
            ControlGroup {
                Button("Back", systemImage: "chevron.left") {
                    store.goBack()
                }
                .disabled(!store.backAvailable)

                Button("Forward", systemImage: "chevron.right") {
                    store.goForward()
                }
                .disabled(!store.canGoForward)

                Button("Refresh", systemImage: "arrow.clockwise") {
                    store.reload()
                }
            }

            Section {
                Button("Share", systemImage: "square.and.arrow.up") {
                    store.shareActiveTab()
                }
                Button("Summarize", systemImage: "sparkles") {
                    store.triggerSummarize()
                }
                Button("Bookmark", systemImage: "bookmark") {
                    store.addBookmarkForActiveTab()
                }
            }

            if !store.favoriteMenuActions.isEmpty {
                Section {
                    ForEach(store.favoriteMenuActions) { action in
                        favoriteMenuItem(for: action)
                    }
                }
            }

            Divider()

            Menu("More", systemImage: "ellipsis.circle") {
                ForEach(SiteMenuAction.allCases.filter { !store.favoriteMenuActions.contains($0) }) { action in
                    favoriteMenuItem(for: action)
                }
                Divider()
                Button("Website Settings", systemImage: "slider.horizontal.3") { showsWebsiteSettings = true }
                Button("Customize Menu", systemImage: "slider.horizontal.2.square") { store.isShowingCustomizeMenu = true }
            }
            Button("Downloads", systemImage: "arrow.down.circle") { store.isShowingDownloads = true }
            Button("Settings", systemImage: "gearshape") { store.isShowingSettings = true }
        } label: {
            Image(systemName: "text.alignleft")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .contentShape(.circle)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Page Menu")
    }

    private var reloadButton: some View {
        Button {
            if isLoading { store.stopLoading() } else { store.reload() }
        } label: {
            Image(systemName: isLoading ? "xmark" : "arrow.clockwise")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isLoading ? "Stop Loading" : "Reload")
    }

    @ViewBuilder
    private func favoriteMenuItem(for action: SiteMenuAction) -> some View {
        switch action {
        case .findOnPage:
            Button("Find on Page", systemImage: "doc.text.magnifyingglass") {
                store.searchMode = .find
            }
        case .pageZoom:
            let zoomPct = Int((store.currentWebsite.zoom * 100).rounded())
            Menu("Page Zoom (\(zoomPct)%)", systemImage: "plus.magnifyingglass") {
                Button("Zoom In", systemImage: "plus.magnifyingglass") {
                    store.adjustPageZoom(delta: 0.15)
                }
                Button("Zoom Out", systemImage: "minus.magnifyingglass") {
                    store.adjustPageZoom(delta: -0.15)
                }
                Button("Actual Size (100%)", systemImage: "1.magnifyingglass") {
                    store.adjustPageZoom(delta: nil)
                }
            }
        case .contentBlockers:
            let blocking = store.currentWebsite.blocking
            Button(
                blocking ? "Turn Off Content Blockers" : "Turn On Content Blockers",
                systemImage: blocking ? "shield.slash" : "shield.lefthalf.filled"
            ) {
                store.toggleBlockingForActiveTab()
            }
        case .hideItems:
            Button("Hide Distracting Items", systemImage: "eye.slash") {
                store.startPicker(.hideItems)
            }
        case .readerMode:
            Button("Reader Mode", systemImage: "doc.plaintext") {
                store.openReaderMode()
            }
        case .pinTab:
            let pinned = store.activeTab?.isPinned ?? false
            Button(pinned ? "Unpin Tab" : "Pin Tab", systemImage: pinned ? "pin.slash" : "pin") {
                store.togglePinActiveTab()
            }
            .disabled(store.isViewingPrivate)
        case .copyLink:
            Button("Copy Link", systemImage: "doc.on.doc") {
                if let url = store.activeTab?.urlString {
                    UIPasteboard.general.string = url
                    store.showToast("URL copied")
                }
            }
        case .developerTools:
            Button("Developer Tools", systemImage: "wrench.and.screwdriver") {
                store.isShowingDevTools = true
            }
        }
    }

    private func activate() {
        if isCollapsed {
            withAnimation(.spring(duration: 0.36, bounce: 0.04)) {
                store.toolbarCollapseProgress = 0
            }
        } else {
            store.isShowingSearch = true
        }
    }
}
