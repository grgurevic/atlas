import QuickLook
import WebKit
import SwiftUI

struct ContentView: View {
    @State private var store = BrowserStore()
    @State private var searchAfterMore = false
    @State private var webKeyboardVisible = false
    @State private var onboardingIsRevealing = false
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.38, bounce: 0.0)))
    private var pull = CGSize.zero

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsIsland: Bool {
        guard let id = store.island.tabID else { return false }
        return store.activeTabID == id && !store.island.isExpandedView && !store.showsTabOverview && !store.hidesBottomToolbar
            && !store.isShowingSummary && !store.isShowingMoreMenu && pull == .zero
    }

    private var showsExpandedIslandChat: Bool {
        guard let id = store.island.tabID else { return false }
        return store.activeTabID == id && store.island.isExpandedView && !store.showsTabOverview && !store.isShowingSummary
    }

    private var showsDownloadIsland: Bool {
        store.downloads.pillItem != nil && !showsIsland && !store.isShowingSummary
            && !store.isShowingSearch && pull == .zero
    }

    private var showsWebViewBottomBar: Bool {
        !store.showsTabOverview && !store.hidesBottomToolbar
            && !store.isShowingSummary && !showsExpandedIslandChat
            && store.activeTab != nil && store.pickerMode == .none
    }

    private var showsOverviewBottomBar: Bool {
        store.showsTabOverview && !store.hidesBottomToolbar
            && !store.isShowingSummary && !store.showsTabSearch
    }

    var body: some View {
        ZStack {
            decoratedLayers
                .ignoresSafeArea(.keyboard, edges: store.showsTabSearch ? [] : .bottom)
                .allowsHitTesting(!store.isShowingOnboarding)
                .accessibilityHidden(store.isShowingOnboarding)

            if !store.isShowingOnboarding || onboardingIsRevealing {
                BrowserBottomChromeOverlay(
                    store: store,
                    pull: $pull,
                    showsWebBar: showsWebViewBottomBar && !webKeyboardVisible,
                    showsOverviewBar: showsOverviewBottomBar
                )
                .allowsHitTesting(!store.isShowingOnboarding && !showsExpandedIslandChat)
                .zIndex(13)
            }

            if showsExpandedIslandChat {
                IslandSummaryChatView(
                    island: store.island,
                    onRetry: store.retryIslandSummary,
                    onAsk: store.askIslandQuestion,
                    onDismiss: {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.42, bounce: 0.06)) {
                            store.island.clear()
                        }
                    }
                )
                .transition(islandExpansionTransition)
                .zIndex(16)
            }

            if store.isShowingOnboarding {
                OnboardingView(
                    initialStep: store.onboardingInitialStep,
                    settings: store.debug.onboarding,
                    onBeginReveal: {
                        onboardingIsRevealing = true
                    },
                    onFinish: {
                        let wasRevealing = onboardingIsRevealing
                        onboardingIsRevealing = false
                        if wasRevealing {
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                store.completeOnboarding()
                            }
                        } else {
                            withAnimation(reduceMotion ? .easeOut(duration: 0.22) : .spring(duration: 0.52, bounce: 0.06)) {
                                store.completeOnboarding()
                            }
                        }
                    }
                )
                .id(store.onboardingInitialStep)
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.22) : .easeInOut(duration: 0.36), value: store.isShowingOnboarding)
        .animation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.44, bounce: 0.04), value: showsExpandedIslandChat)
            .sheet(isPresented: $store.isShowingMoreMenu, onDismiss: {
                guard searchAfterMore else { return }
                searchAfterMore = false
                store.isShowingSearch = true
            }) {
                MoreMenuSheet(store: store) {
                    searchAfterMore = true
                    store.isShowingMoreMenu = false
                }
            }
            .sheet(isPresented: $store.isShowingDevTools) {
                DevToolsSheet(store: store)
            }
            .sheet(isPresented: $store.isShowingSettings) {
                SettingsSheet(store: store)
            }
            .sheet(isPresented: $store.isShowingDownloads) {
                DownloadsSheet(store: store)
            }
            .sheet(isPresented: $store.isShowingCustomizeMenu) {
                CustomizeMenuSheet(store: store)
            }
            .sheet(isPresented: $store.showsRecentlyClosedTabs) {
                RecentlyClosedTabsSheet(store: store)
            }
            .quickLookPreview($store.quickLookURL)
            .alert(
                downloadAlertTitle,
                isPresented: downloadAlertPresented,
                presenting: store.downloads.pendingPrompt
            ) { _ in
                Button("Cancel", role: .cancel) {
                    store.downloads.cancelPendingPrompt()
                }
                Button("Download") {
                    store.downloads.confirmPendingPrompt()
                }
            } message: { prompt in
                Text(prompt.message)
            }
            .background {
                keyboardShortcutsView
            }
    }

    @ViewBuilder
    private var decoratedLayers: some View {
        let overviewVisible = store.showsTabOverview
        ZStack {
            // LAYER 1 (Bottom): Overview NavigationStack with 100% native Liquid Glass top segmented control + bottom bar.
            // Because BrowserPageView is overlaid OUTSIDE this NavigationStack, tab transitions ALWAYS animate ON TOP of it.
            NavigationStack {
                ScrollViewReader { reader in
                    TabOverviewView(store: store)
                        .onChange(of: store.activeTabID, initial: true) { _, id in
                            if let id, !store.showsTabOverview {
                                var transaction = Transaction()
                                transaction.disablesAnimations = true
                                withTransaction(transaction) { reader.scrollTo(id) }
                            }
                        }
                }
                .searchable(text: $store.tabQuery, isPresented: $store.showsTabSearch, placement: .toolbar, prompt: "Search Tabs")
                .searchToolbarBehavior(.minimize)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarVisibility(!store.isShowingSummary ? .visible : .hidden, for: .navigationBar)
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .toolbarVisibility(.hidden, for: .bottomBar)
                .toolbar {
                    OverviewTopToolbar(store: store)
                }
            }
            .allowsHitTesting(store.showsTabOverview && !store.isShowingSearch)
            .accessibilityHidden(!store.showsTabOverview)
            .ignoresSafeArea(.keyboard, edges: store.showsTabSearch ? [] : .bottom)
            .overlay {
                // Hardware CABackdropLayer Gaussian blur (static radius, opacity-only animation = 120Hz)
                if !reduceMotion {
                    PureBackdropBlur(radius: 16)
                        .ignoresSafeArea()
                        .opacity(overviewVisible ? 0 : 1)
                        .animation(store.debug.spring, value: overviewVisible)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlayPreferenceValue(TabPreviewBounds.self) { bounds in
                // LAYER 2 (Above Overview's UINavigationBar!): BrowserPageView zooms cleanly ON TOP of segmented control.
                if let tab = store.activeTab {
                    GeometryReader { area in
                        BrowserPageView(tab: tab, store: store, preview: bounds[tab.id],
                                        insets: area.safeAreaInsets, drag: pull)
                            .id(tab.id)
                            .transition(.identity)
                            .ignoresSafeArea(.all)
                    }
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    .zIndex(5)
                    .allowsHitTesting(!store.showsTabOverview)
                    .accessibilityHidden(store.showsTabOverview)
                }
            }

            // Top loading progress hairline
            if store.pageLoadingProgress > 0.02 && store.pageLoadingProgress < 0.99 && !store.showsTabOverview && pull == .zero {
                VStack {
                    ProgressView(value: store.pageLoadingProgress)
                        .progressViewStyle(.linear)
                        .tint(AtlasColors.control)
                        .scaleEffect(y: 0.6, anchor: .top)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.opacity)
                .zIndex(7)
            }

            if store.pickerMode == .copyPrompt {
                CopyPromptOverlay(store: store)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .zIndex(8)
            } else if store.pickerMode == .hideItems {
                HideItemsOverlay(store: store)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .zIndex(8)
            }

            // Full-screen Summary view with hero pinch-to-top-left-corner animation + GPU Metal radial halftone shader
            if store.isShowingSummary {
                PageSummaryView(
                    store: store,
                    snapshot: store.activeTabID.flatMap { store.snapshots[$0] },
                    onJumpToPassage: store.jumpToPassage
                )
                .transition(.opacity)
                .zIndex(10)
            }

            if let article = store.activeReaderArticle {
                ReaderModeView(article: article) {
                    withAnimation(.spring(duration: 0.34, bounce: 0.14)) {
                        store.activeReaderArticle = nil
                    }
                }
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .zIndex(11)
            }

            if let preview = store.activeLinkPreview {
                LinkPreviewOverlay(request: preview, store: store)
                    .zIndex(12)
            }

            if let toast = store.toastMessage {
                BrowserToast(message: toast)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .zIndex(14)
            }
        }
        .animation(.spring(duration: 0.34, bounce: 0.14), value: store.isShowingSearch)
        .animation(.spring(duration: 0.34, bounce: 0.14), value: store.pickerMode)
        .animation(.spring(duration: 0.34, bounce: 0.14), value: store.activeLinkPreview?.id)
        .animation(.spring(duration: 0.34, bounce: 0.14), value: store.activeReaderArticle?.id)
        .animation(.spring(duration: 0.34, bounce: 0.14), value: store.toastMessage)
        .sensoryFeedback(.impact(weight: .medium), trigger: store.isSummarizing) { _, started in started }
        .sensoryFeedback(.selection, trigger: store.inspectedElement?.id) { _, id in id != nil }
        .sensoryFeedback(.success, trigger: store.toastMessage) { _, message in message == "Prompt copied" }
        .sensoryFeedback(.selection, trigger: store.passageSelectionCount)
        .overlay(alignment: .top) {
            topIslandOverlay
        }
        .overlay {
            if showsIsland, let image = store.island.screenshot {
                IslandFlight(image: image, initialScale: store.island.initialScale, debug: store.debug) {
                    guard store.island.screenshot === image else { return }
                    withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.46, bounce: 0.22)) {
                        store.island.screenshot = nil
                    }
                }
                .id(ObjectIdentifier(image))
                .transition(.identity)
            }
        }
        .statusBarHidden(showsIsland || showsDownloadIsland)
        .onChange(of: store.debug.islandSummary) { _, enabled in
            if !enabled { store.island.clear() }
        }
        .onChange(of: store.activeTabID) { _, _ in store.island.clear() }
        .onChange(of: store.showsTabOverview) { _, visible in
            if visible { store.island.clear() } else { store.showsTabSearch = false }
        }
        .onChange(of: showsIsland) { _, visible in
            if !visible { store.island.screenshot = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            webKeyboardVisible = store.currentWebView?.containsFirstResponder == true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            webKeyboardVisible = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            store.trimSnapshots()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            store.lockPrivateIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            store.enforcePrivateLockTimeout()
            store.closeInactiveTabs()
        }
        .onChange(of: store.isPrivateOverviewLocked) { _, locked in
            if locked { store.showsTabSearch = false }
        }
    }

    private var downloadAlertTitle: String {
        store.downloads.pendingPrompt.map { "Download “\($0.filename)”?" } ?? "Download File?"
    }

    private var downloadAlertPresented: Binding<Bool> {
        Binding(
            get: { store.downloads.pendingPrompt != nil },
            set: { presented in
                if !presented { store.downloads.cancelPendingPrompt() }
            }
        )
    }

    @ViewBuilder
    private var topIslandOverlay: some View {
        if showsIsland {
            IslandPanel(
                island: store.island,
                debug: store.debug,
                onExpandToView: {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.44, bounce: 0.04)) {
                        store.island.isExpandedView = true
                    }
                }
            )
                .id(store.island.id)
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
        } else if showsDownloadIsland, let downloadItem = store.downloads.pillItem {
            DownloadIslandPill(
                item: downloadItem,
                debug: store.debug,
                onTapPill: { store.isShowingDownloads = true },
                onCancel: { store.downloads.cancel(id: downloadItem.id) },
                onOpen: {
                    store.downloads.dismissPill(id: downloadItem.id)
                    if downloadItem.fileExists {
                        store.quickLookURL = downloadItem.fileURL
                    } else {
                        store.isShowingDownloads = true
                    }
                },
                onRetry: { store.retryDownload(downloadItem.id) },
                onDismiss: { store.downloads.dismissPill(id: downloadItem.id) },
                queueCount: store.downloads.pillQueueCount,
                additionalItems: store.downloads.additionalPillItems
            )
            .id(downloadItem.id)
            .transition(.identity)
        }
    }

    private var islandExpansionTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .modifier(
            active: IslandExpandTransitionModifier(collapsed: true),
            identity: IslandExpandTransitionModifier(collapsed: false)
        )
    }

    private var keyboardShortcutsView: some View {
        Group {
            Button("") { store.beginNewTab(isPrivate: store.isViewingPrivate) }
                .keyboardShortcut("t", modifiers: .command)
            Button("") { store.isShowingSearch = true }
                .keyboardShortcut("l", modifiers: .command)
            Button("") {
                if !store.showsTabOverview { store.searchMode = .find }
            }
            .keyboardShortcut("f", modifiers: .command)
            Button("") { store.reload() }
                .keyboardShortcut("r", modifiers: .command)
            Button("") {
                if let tab = store.activeTab { store.closeTab(tab) }
            }
            .keyboardShortcut("w", modifiers: .command)
            Button("") { store.goBack() }
                .keyboardShortcut("[", modifiers: .command)
            Button("") { store.goForward() }
                .keyboardShortcut("]", modifiers: .command)
            Button("") { store.isShowingDownloads.toggle() }
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
        .opacity(0)
        .allowsHitTesting(false)
    }
}


private nonisolated struct IslandExpandClipShape: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let p = min(1, max(0, progress))
        let insetX = (1 - p) * 10
        let startHeight = min(rect.height, max(280, rect.height * 0.40))
        let height = startHeight + (rect.height - startHeight) * p
        let cornerRadius = (1 - p) * 44
        let box = CGRect(x: insetX, y: 0, width: max(1, rect.width - insetX * 2), height: height)
        return Path(roundedRect: box, cornerRadius: cornerRadius, style: .continuous)
    }
}

private struct IslandExpandTransitionModifier: ViewModifier {
    let collapsed: Bool

    func body(content: Content) -> some View {
        content
            .mask {
                IslandExpandClipShape(progress: collapsed ? 0 : 1)
                    .ignoresSafeArea(.all)
            }
            .opacity(collapsed ? 0 : 1)
    }
}

private extension UIView {
    var containsFirstResponder: Bool {
        isFirstResponder || subviews.contains(where: { $0.containsFirstResponder })
    }
}
