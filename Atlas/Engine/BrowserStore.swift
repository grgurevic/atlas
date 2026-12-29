import LocalAuthentication
import SwiftUI
import WebKit

@Observable
@MainActor
final class BrowserStore {
    enum TabSegment: Hashable {
        case regular, pinned, privateTabs
    }

    // Spaces & Tabs
    var useSpaces: Bool = false
    var spaces: [BrowserSpace] = BrowserSpace.defaults
    var activeSpaceID: UUID = BrowserSpace.personalID
    var isViewingPrivate: Bool = false
    var tabs: [BrowserTab] = []
    var activeTabID: UUID?
    private var showsPinnedTabs = false
    private(set) var recentlyClosedTabs: [BrowserTab] = []
    var tabQuery = ""
    var showsTabSearch = false {
        didSet { if !showsTabSearch { tabQuery = "" } }
    }
    var showsRecentlyClosedTabs = false
    var inactiveTabDays = UserDefaults.standard.integer(forKey: "atlas.inactiveTabDays") {
        didSet {
            UserDefaults.standard.set(inactiveTabDays, forKey: "atlas.inactiveTabDays")
            closeInactiveTabs()
        }
    }

    // Snapshots cache (in-memory UIImages for Tab Overview cards)
    var snapshots: [UUID: UIImage] = [:]
    @ObservationIgnored private var previewStamps: [UUID: (url: URL?, bounds: CGRect, zoom: CGFloat, time: TimeInterval)] = [:]

    // UI Presentation State
    var hasCompletedOnboarding: Bool = UserDefaults.standard.bool(forKey: "atlas.hasCompletedOnboarding") {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "atlas.hasCompletedOnboarding") }
    }
    var isShowingOnboarding: Bool = false
    var onboardingInitialStep: OnboardingView.Step = .splash
    var isShowingOverview: Bool = false

    var showsTabOverview: Bool { isShowingOverview || activeTab == nil }

    var hidesBottomToolbar: Bool {
        isShowingSearch || pickerMode != .none || activeReaderArticle != nil || activeLinkPreview != nil
    }

    var overviewLayout: TabOverviewLayout = .grid
    enum SearchMode { case address, find }
    var searchMode: SearchMode? {
        didSet {
            if searchMode == nil { newTabPrivateMode = nil }
        }
    }
    var isShowingSearch: Bool {
        get { searchMode != nil }
        set { searchMode = newValue ? .address : nil }
    }
    private(set) var newTabPrivateMode: Bool?

    func beginNewTab(isPrivate: Bool) {
        showsTabSearch = false
        isSelectingTabs = false
        selectedTabIDs.removeAll()
        newTabPrivateMode = isPrivate
        isShowingSearch = true
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
        isShowingOnboarding = false
    }

    func replayOnboarding(from step: OnboardingView.Step = .splash) {
        isShowingSettings = false
        onboardingInitialStep = step
        isShowingOnboarding = true
    }


    var isShowingMoreMenu: Bool = false
    var isShowingSettings: Bool = false
    var isShowingDownloads: Bool = false
    var quickLookURL: URL?
    var isShowingCustomizeMenu: Bool = false
    var isShowingDevTools: Bool = false
    let websites = WebsitePreferences()
    var favoriteMenuActions: [SiteMenuAction] = UserDefaults.standard.stringArray(forKey: "atlas.pageFavorites")?.compactMap(SiteMenuAction.init(rawValue:)) ?? SiteMenuAction.defaultFavorites {
        didSet { UserDefaults.standard.set(favoriteMenuActions.map(\.rawValue), forKey: "atlas.pageFavorites") }
    }

    // Chrome State
    var toolbarCollapseProgress: CGFloat = 0
    var isToolbarCollapsed: Bool {
        get { toolbarCollapseProgress > 0.5 }
        set { toolbarCollapseProgress = newValue ? 1 : 0 }
    }
    var pinchSummarizeScale: CGFloat = 1.0
    let debug = DebugSettings()
    @ObservationIgnored private var landingToken = UUID()
    private(set) var landingTabID: UUID?
    var openingTabID: UUID?

    func hidesPreview(for id: UUID) -> Bool {
        id == activeTabID && (!showsTabOverview || landingTabID == id)
    }
    var isSelectingTabs: Bool = false
    var selectedTabIDs: Set<UUID> = []
    var pageFailures: [UUID: String] = [:]
    var pageLoadingProgress: Double = 0
    var canGoBack: Bool = false
    private var openerByTab: [UUID: UUID] = [:]
    var backAvailable: Bool {
        canGoBack || activeTabID.flatMap { openerByTab[$0] } != nil
    }

    func openLinkedTab(_ url: URL, from source: UUID) {
        guard let parent = activeTab, parent.id == source else { return }
        openURLOrQuery(url.absoluteString, inNewTab: true, isPrivate: parent.isPrivate)
        if let child = activeTabID, child != source { openerByTab[child] = source }
    }

    var canGoForward: Bool = false
    var isArticleReadable: Bool = false
    var toastMessage: String?
    @ObservationIgnored private var toastDismissal: Task<Void, Never>?

    // Features State
    let island = IslandSummary()
    let downloads = DownloadManager()
    var summaryPreferences = SummaryPreferences.load() {
        didSet { summaryPreferences.save() }
    }

    private struct SummaryKey: Hashable {
        let url: String
        let preferences: SummaryPreferences
    }

    @ObservationIgnored private var summaryCache: [SummaryKey: PageSummaryResult] = [:]
    @ObservationIgnored private var summaryRetryCount: Int = 0
    var isShowingSummary: Bool = false
    var isDismissingSummary: Bool = false
    var activeSummary: PageSummaryResult?
    var passageSelectionCount = 0
    var isSummarizing: Bool = false
    var summaryDitherProgress: Double = 0
    var activeReaderArticle: ReaderArticle?
    var activeLinkPreview: LinkPreviewRequest?
    @ObservationIgnored private var pendingSaveTask: Task<Void, Never>?

    // DevTools / Picker Modes
    var pickerMode: PickerMode = .none
    var inspectedElement: InspectedElement?
    var consoleEntries: [ConsoleEntry] = []
    var customCSSByDomain: [String: String] = [:]
    var hiddenSelectorsByDomain: [String: [String]] = [:]

    // History, Bookmarks & Settings
    var history: [HistoryEntry] = []
    var bookmarks: [BookmarkItem] = []
    var searchEngine: SearchEngine = .google
    var globalBlockingEnabled: Bool = true
    var lockPrivateTabs = UserDefaults.standard.bool(forKey: "atlas.lockPrivateTabs") {
        didSet { UserDefaults.standard.set(lockPrivateTabs, forKey: "atlas.lockPrivateTabs") }
    }
    var faceIDTimeoutSeconds: Int = UserDefaults.standard.integer(forKey: "atlas.faceIDTimeoutSeconds")
    var isPrivateUnlocked: Bool = false
    @ObservationIgnored private var privateLastLeftAt: Date?
    var isOverviewBookmarksHidden: Bool = false
    var localhostPairedHost: String = ""

    private let persistenceURL: URL

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Atlas", isDirectory: true)
        try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)
        let newPersistenceURL = appSupport.appendingPathComponent("atlas-state.json")

        // One-time silent migration out of Documents/ so Files app only shows Downloads/
        let legacyDocs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let legacyURL = legacyDocs.appendingPathComponent("atlas-state.json")
        if fm.fileExists(atPath: legacyURL.path) && !fm.fileExists(atPath: newPersistenceURL.path) {
            try? fm.moveItem(at: legacyURL, to: newPersistenceURL)
        }
        self.persistenceURL = newPersistenceURL

        loadState()
        downloads.onStateChange = { [weak self] in
            self?.scheduleDebouncedSave()
        }

        if activeTabID == nil {
            activeTabID = visibleTabs.first?.id
        }
        closeInactiveTabs()

        if !hasCompletedOnboarding {
            onboardingInitialStep = .splash
            isShowingOnboarding = true
        }

        Task {
            if await ContentBlockerEngine.shared.compileIfNeeded() != nil { synchronizeRules() }
        }

        // Restore persisted tab preview thumbnails from disk cache asynchronously
        let nonPrivateIDs = tabs.filter { !$0.isPrivate }.map(\.id)
        TabSnapshotStore.shared.pruneOrphans(keeping: Set(nonPrivateIDs))
        Task { [weak self] in
            let cached = await TabSnapshotStore.shared.loadAll(for: nonPrivateIDs)
            guard let self else { return }
            for (id, image) in cached where self.snapshots[id] == nil && self.tabs.contains(where: { $0.id == id }) {
                self.snapshots[id] = image
            }
        }
    }

    // MARK: - Computed

    var activeSpace: BrowserSpace {
        spaces.first(where: { $0.id == activeSpaceID }) ?? spaces[0]
    }

    var visibleTabs: [BrowserTab] {
        tabs.filter { tab in
            if isViewingPrivate {
                return tab.isPrivate
            }
            if useSpaces {
                return !tab.isPrivate && tab.spaceID == activeSpaceID
            }
            return !tab.isPrivate
        }
    }

    var privateTabs: [BrowserTab] {
        tabs.filter { $0.isPrivate }
    }

    var tabSegment: TabSegment {
        if isViewingPrivate { return .privateTabs }
        return showsPinnedTabs ? .pinned : .regular
    }

    var overviewTabs: [BrowserTab] {
        guard !isPrivateOverviewLocked else { return [] }
        let query = tabQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if showsTabSearch && !query.isEmpty {
            return visibleTabs.filter {
                $0.displayTitle.localizedStandardContains(query) || $0.urlString.localizedStandardContains(query)
            }
        }
        return visibleTabs.filter { $0.isPrivate || $0.isPinned == showsPinnedTabs }
    }

    var isPrivateOverviewLocked: Bool {
        isViewingPrivate && lockPrivateTabs && !isPrivateUnlocked
    }

    func selectTabSegment(_ segment: TabSegment) {
        guard segment != tabSegment else { return }
        showsTabSearch = false
        showsRecentlyClosedTabs = false
        showsPinnedTabs = segment == .pinned
        if isViewingPrivate != (segment == .privateTabs) {
            togglePrivateModeInOverview()
        } else {
            cancelLanding()
            isSelectingTabs = false
            selectedTabIDs.removeAll()
        }
        activeTabID = overviewTabs.first?.id
    }

    var activeTab: BrowserTab? {
        guard let id = activeTabID else { return nil }
        return tabs.first { tab in
            tab.id == id && tab.isPrivate == isViewingPrivate &&
                (tab.isPrivate || !useSpaces || tab.spaceID == activeSpaceID)
        }
    }

    var previewDataStore: WKWebsiteDataStore {
        guard let tab = activeTab else { return .nonPersistent() }
        return WebViewManager.shared.dataStore(for: tab, space: spaces.first { $0.id == tab.spaceID })
    }

    // MARK: - Navigation & Tabs

    func openURLOrQuery(_ input: String, inNewTab: Bool = false, isPrivate: Bool? = nil) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let rawURL = resolveInputToURL(trimmed)
        let cleanURL = ContentBlockerEngine.shared.stripTrackingParameters(from: rawURL)
        let targetPrivate = isPrivate ?? isViewingPrivate
        if targetPrivate && lockPrivateTabs && !isPrivateUnlocked {
            Task {
                await unlockPrivateTabs()
                guard isPrivateUnlocked else { return }
                openURLOrQuery(input, inNewTab: inNewTab, isPrivate: true)
            }
            return
        }

        if inNewTab || activeTab == nil || (activeTab?.isPrivate != targetPrivate) {
            let tab = BrowserTab(
                id: UUID(),
                spaceID: activeSpaceID,
                urlString: cleanURL.absoluteString,
                title: cleanURL.host ?? trimmed,
                isPrivate: targetPrivate,
                isPinned: false,
                isArchived: false,
                lastAccessed: Date(),
                blockingEnabled: true
            )
            tabs.insert(tab, at: 0)
            selectTab(tab)
            isShowingSearch = false
        } else if let currentID = activeTabID, let idx = tabs.firstIndex(where: { $0.id == currentID }) {
            if tabs[idx].urlString != cleanURL.absoluteString { tabs[idx].title = "" }
            tabs[idx].urlString = cleanURL.absoluteString
            tabs[idx].lastAccessed = Date()
            if let wv = WebViewManager.shared.existingWebView(for: currentID) {
                wv.load(URLRequest(url: cleanURL))
            }
            isShowingOverview = false
            isShowingSearch = false
            saveState()
        }
    }

    func resolveInputToURL(_ input: String) -> URL {
        if input.lowercased().hasPrefix("http://") || input.lowercased().hasPrefix("https://") {
            if let url = URL(string: input) { return url }
        }
        if input.lowercased().hasPrefix("localhost:") || input.lowercased() == "localhost" {
            if let url = URL(string: "http://\(input)") { return url }
        }
        if !input.contains(" ") && input.contains(".") {
            if let url = URL(string: "https://\(input)") { return url }
        }
        return searchEngine.searchURL(for: input) ?? URL(string: "https://www.google.com")!
    }

    func selectTab(_ tab: BrowserTab) {
        showsTabSearch = false
        openingTabID = showsTabOverview && activeTabID != tab.id && !isShowingSearch ? tab.id : nil
        cancelLanding()
        if tab.isPrivate {
            isViewingPrivate = true
        } else {
            isViewingPrivate = false
            activeSpaceID = tab.spaceID
            showsPinnedTabs = tab.isPinned
        }
        activeTabID = tab.id
        updateNavigationAvailability()
        if let idx = tabs.firstIndex(where: { $0.id == tab.id }) {
            tabs[idx].lastAccessed = Date()
        }
        isToolbarCollapsed = false
        withAnimation(debug.spring) { isShowingOverview = false }
        saveState()
    }

    func closeTab(_ tab: BrowserTab) {
        guard let tab = tabs.first(where: { $0.id == tab.id }) else { return }
        if !tab.isPrivate {
            recentlyClosedTabs.insert(tab, at: 0)
            if recentlyClosedTabs.count > 30 { recentlyClosedTabs.removeLast() }
        }
        if island.tabID == tab.id { island.clear() }
        let wasActive = (activeTabID == tab.id)
        if wasActive { cancelLanding() }
        let tabID = tab.id
        let wasPrivate = tab.isPrivate

        openerByTab = openerByTab.filter { $0.key != tabID && $0.value != tabID }
        selectedTabIDs.remove(tabID)
        tabs.removeAll(where: { $0.id == tabID })
        pageFailures.removeValue(forKey: tabID)
        snapshots.removeValue(forKey: tabID)
        previewStamps.removeValue(forKey: tabID)
        TabSnapshotStore.shared.remove(for: tabID)

        if wasActive {
            if isShowingOverview {
                activeTabID = overviewTabs.first?.id
            } else {
                activeTabID = visibleTabs.first?.id
            }
            updateNavigationAvailability()
        }

        // Defer WebView teardown & disk save so rapid parallel tab closes stay locked at 120fps
        Task { @MainActor in
            WebViewManager.shared.removeWebView(for: tabID)
            if wasPrivate && privateTabs.isEmpty {
                websites.clearPrivateSession()
                WebViewManager.shared.resetPrivateDataStore()
            }
        }
        scheduleDebouncedSave()
    }

    func reopenClosedTab(_ id: UUID) {
        guard !isViewingPrivate,
              let index = recentlyClosedTabs.firstIndex(where: { $0.id == id }) else { return }
        var tab = recentlyClosedTabs.remove(at: index)
        tab.id = UUID()
        tabs.insert(tab, at: 0)
        selectTab(tab)
    }

    func undoCloseTab() {
        guard let id = recentlyClosedTabs.first?.id else { return }
        reopenClosedTab(id)
    }

    func duplicateTab(_ tab: BrowserTab) {
        guard !isPrivateOverviewLocked,
              visibleTabs.contains(where: { $0.id == tab.id }),
              let sourceIndex = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        var duplicate = tabs[sourceIndex]
        duplicate.id = UUID()
        duplicate.isPinned = false
        tabs.insert(duplicate, at: sourceIndex + 1)
        selectTab(duplicate)
    }

    func closeOtherTabs(keeping tab: BrowserTab) {
        guard !isPrivateOverviewLocked else { return }
        let group = visibleTabs
        guard group.contains(where: { $0.id == tab.id }) else { return }
        for other in group where other.id != tab.id && (!other.isPinned || other.isPrivate) {
            closeTab(other)
        }
    }

    var duplicateTabs: [BrowserTab] {
        guard !isPrivateOverviewLocked else { return [] }
        var seen = Set<String>()
        let ordered = visibleTabs.sorted { first, second in
            if !isViewingPrivate && first.isPinned != second.isPinned { return first.isPinned }
            if first.id == activeTabID { return second.id != activeTabID }
            if second.id == activeTabID { return false }
            return first.lastAccessed > second.lastAccessed
        }
        return ordered.filter { tab in
            guard !tab.urlString.isEmpty else { return false }
            let key = useSpaces && !tab.isPrivate ? tab.spaceID.uuidString + tab.urlString : tab.urlString
            return !seen.insert(key).inserted && (!tab.isPinned || tab.isPrivate)
        }
    }

    func closeDuplicateTabs() {
        for tab in duplicateTabs { closeTab(tab) }
    }

    func closeInactiveTabs() {
        guard inactiveTabDays > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(inactiveTabDays) * 86_400)
        let inactive = tabs.filter {
            !$0.isPrivate && !$0.isPinned && $0.id != activeTabID && $0.lastAccessed < cutoff
        }
        for tab in inactive { closeTab(tab) }
    }

    private func scheduleDebouncedSave() {
        pendingSaveTask?.cancel()
        pendingSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            self?.saveState()
        }
    }

    func switchToAdjacentTab(direction: Int) {
        let list = visibleTabs
        guard let current = activeTabID,
              let idx = list.firstIndex(where: { $0.id == current }) else { return }
        let nextIdx = idx + direction
        if nextIdx >= 0 && nextIdx < list.count {
            selectTab(list[nextIdx])
        } else if direction > 0 {
            // Safari-style: swiping left past the last tab opens a new tab
            beginNewTab(isPrivate: isViewingPrivate)
        }
    }

    func switchModeFromTabMenu(isPrivate: Bool) {
        guard isViewingPrivate != isPrivate else { return }
        isViewingPrivate = isPrivate
        showsPinnedTabs = false
        if isPrivate { enforcePrivateLockTimeout() }
        if isPrivate && lockPrivateTabs && !isPrivateUnlocked {
            activeTabID = nil
            isShowingOverview = true
            return
        }
        if let first = visibleTabs.first {
            selectTab(first)
        } else {
            activeTabID = nil
            isShowingOverview = true
        }
    }

    func closeAllVisibleTabs() {
        guard !isPrivateOverviewLocked else { return }
        let targets = visibleTabs.filter { !$0.isPinned || $0.isPrivate }
        for tab in targets {
            closeTab(tab)
        }
        isShowingOverview = true
    }

    func togglePrivateModeInOverview() {
        cancelLanding()
        isSelectingTabs = false
        selectedTabIDs.removeAll()
        isViewingPrivate.toggle()
        if isViewingPrivate {
            enforcePrivateLockTimeout()
        } else if lockPrivateTabs {
            if faceIDTimeoutSeconds == 0 {
                isPrivateUnlocked = false
                privateLastLeftAt = nil
            } else {
                privateLastLeftAt = Date()
            }
        }
        activeTabID = visibleTabs.first?.id
    }

    func unlockPrivateTabs() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            showToast("Set up device authentication to unlock private tabs")
            return
        }
        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock Private Tabs"
            )
            if ok {
                withAnimation(.spring(duration: 0.32, bounce: 0.12)) {
                    isPrivateUnlocked = true
                    privateLastLeftAt = nil
                }
            }
        } catch {
            // Cancelled or failed authentication: stay locked
        }
    }

    func persistFaceIDTimeout() {
        UserDefaults.standard.set(faceIDTimeoutSeconds, forKey: "atlas.faceIDTimeoutSeconds")
    }

    func lockPrivateIfNeeded() {
        guard lockPrivateTabs, isPrivateUnlocked else { return }
        if faceIDTimeoutSeconds == 0 {
            isPrivateUnlocked = false
            privateLastLeftAt = nil
            if isViewingPrivate && !showsTabOverview {
                isShowingOverview = true
            }
        } else {
            privateLastLeftAt = Date()
        }
    }

    func enforcePrivateLockTimeout() {
        guard lockPrivateTabs, isPrivateUnlocked, let leftAt = privateLastLeftAt else { return }
        if faceIDTimeoutSeconds == 0 || Date().timeIntervalSince(leftAt) >= TimeInterval(faceIDTimeoutSeconds) {
            isPrivateUnlocked = false
            privateLastLeftAt = nil
            if isViewingPrivate && !showsTabOverview {
                isShowingOverview = true
            }
        } else {
            privateLastLeftAt = nil
        }
    }

    private func cancelLanding() {
        landingToken = UUID()
        landingTabID = nil
    }

    func openTabOverview() {
        beginOverview()
    }

    func finishPageDrag() {
        beginOverview()
    }

    private func beginOverview() {
        isSelectingTabs = false
        selectedTabIDs.removeAll()
        guard !showsTabOverview else { return }
        guard let tab = activeTab else { return }
        showsPinnedTabs = !tab.isPrivate && tab.isPinned
        let token = UUID()
        openingTabID = nil
        landingToken = token
        landingTabID = tab.id
        if !tab.isPrivate && !hasCurrentPreview(for: tab.id) {
            Task { await captureSnapshot(for: tab.id) }
        }
        // Reload any disk-cached previews that were trimmed from memory
        let missingIDs = visibleTabs.filter { !$0.isPrivate && snapshots[$0.id] == nil }.map(\.id)
        if !missingIDs.isEmpty {
            Task { [weak self] in
                let cached = await TabSnapshotStore.shared.loadAll(for: missingIDs)
                guard let self else { return }
                for (id, image) in cached where self.snapshots[id] == nil && self.tabs.contains(where: { $0.id == id }) {
                    self.snapshots[id] = image
                }
            }
        }
        animateLanding()
    }

    private func animateLanding() {
        let token = landingToken
        withAnimation(debug.spring, completionCriteria: .logicallyComplete) {
            isShowingOverview = true
        } completion: { [weak self] in
            guard let self, self.landingToken == token else { return }
            self.landingTabID = nil
        }
    }

    func returnToActiveTab() {
        guard !isPrivateOverviewLocked else { return }
        cancelLanding()
        isSelectingTabs = false
        selectedTabIDs.removeAll()
        if activeTabID == nil {
            activeTabID = overviewTabs.first?.id
        }
        guard let id = activeTabID, let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[index].lastAccessed = Date()
        updateNavigationAvailability()
        withAnimation(debug.spring) {
            isShowingOverview = false
        }
        scheduleDebouncedSave()
    }

    private func updateNavigationAvailability() {
        let webView = activeTabID.flatMap { WebViewManager.shared.existingWebView(for: $0) }
        canGoBack = webView?.canGoBack ?? false
        canGoForward = webView?.canGoForward ?? false
    }

    func arrangeVisibleTabsByTitle() {
        let sorted = overviewTabs.sorted { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
        reorderVisibleTabs(to: sorted)
        showToast("Arranged by Title")
    }

    func arrangeVisibleTabsByWebsite() {
        let sorted = overviewTabs.sorted { $0.displayHost.localizedCaseInsensitiveCompare($1.displayHost) == .orderedAscending }
        reorderVisibleTabs(to: sorted)
        showToast("Arranged by Website")
    }

    func arrangeVisibleTabsByRecent() {
        let sorted = overviewTabs.sorted { $0.lastAccessed > $1.lastAccessed }
        reorderVisibleTabs(to: sorted)
        showToast("Arranged by Recent")
    }

    private func reorderVisibleTabs(to ordered: [BrowserTab]) {
        let ids = Set(ordered.map(\.id))
        let others = tabs.filter { !ids.contains($0.id) }
        withAnimation(.spring(duration: 0.34, bounce: 0.12)) {
            tabs = ordered + others
        }
        scheduleDebouncedSave()
    }

    func copyAllVisibleLinks() {
        let links = overviewTabs.map(\.urlString)
        guard !links.isEmpty else { return }
        UIPasteboard.general.string = links.joined(separator: "\n")
        showToast("Copied \(links.count) \(links.count == 1 ? "link" : "links")")
    }

    func addBookmarksForAllVisibleTabs() {
        let list = overviewTabs
        guard !list.isEmpty else { return }
        var added = 0
        for tab in list where !bookmarks.contains(where: { $0.urlString == tab.urlString }) {
            bookmarks.insert(
                BookmarkItem(
                    id: UUID(),
                    urlString: tab.urlString,
                    title: tab.displayTitle,
                    folder: isViewingPrivate ? "Private" : "Tabs",
                    createdAt: Date()
                ),
                at: 0
            )
            added += 1
        }
        saveState()
        showToast(added == 0 ? "Already bookmarked" : "Bookmarked \(added) \(added == 1 ? "tab" : "tabs")")
    }

    func closeSelectedTabs() {
        let targets = overviewTabs.filter { selectedTabIDs.contains($0.id) }
        for tab in targets {
            closeTab(tab)
        }
        selectedTabIDs.removeAll()
        isSelectingTabs = false
    }

    private func hasCurrentPreview(for id: UUID) -> Bool {
        guard let stamp = previewStamps[id], snapshots[id] != nil,
              let web = WebViewManager.shared.existingWebView(for: id) else { return false }
        return !web.isLoading && web.url == stamp.url && web.scrollView.bounds == stamp.bounds
            && web.scrollView.zoomScale == stamp.zoom && CACurrentMediaTime() - stamp.time < 8
    }

    func captureSnapshot(for id: UUID) async {
        guard tabs.contains(where: { $0.id == id && !$0.isArchived && !$0.isPrivate }),
              let web = WebViewManager.shared.existingWebView(for: id) else { return }
        let url = web.url
        let bounds = web.scrollView.bounds
        let zoom = web.scrollView.zoomScale
        let started = CACurrentMediaTime()
        guard let image = await WebViewManager.shared.captureSnapshot(for: id),
              !Task.isCancelled, web.url == url, web.scrollView.bounds == bounds,
              web.scrollView.zoomScale == zoom, (previewStamps[id]?.time ?? 0) < started,
              tabs.contains(where: { $0.id == id && !$0.isArchived }) else { return }
        previewStamps[id] = (url, bounds, zoom, started)
        snapshots[id] = image
        TabSnapshotStore.shared.save(image, for: id)
    }

    func trimSnapshots() {
        previewStamps = previewStamps.filter { $0.key == activeTabID }
        snapshots = snapshots.filter { $0.key == activeTabID }
    }

    // MARK: - Navigation Events

    func didUpdateNavigation(tabID: UUID, url: URL?, title: String?, canGoBack: Bool, canGoForward: Bool, finished: Bool = false) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        if let url, tabs[idx].urlString != url.absoluteString {
            tabs[idx].title = ""
            tabs[idx].urlString = url.absoluteString
        }
        if let title, !title.isEmpty {
            tabs[idx].title = title
        }
        if tabID == activeTabID {
            self.canGoBack = canGoBack
            self.canGoForward = canGoForward
        }
        // URL observations can precede the new document and still carry the previous title.
        if finished, !tabs[idx].isPrivate, let url {
            recordHistory(url: url.absoluteString, title: tabs[idx].displayTitle)
        }
        scheduleDebouncedSave()
    }

    func recordHistory(url: String, title: String) {
        if history.first?.urlString == url {
            if !title.isEmpty { history[0].title = title }
            return
        }
        history.insert(HistoryEntry(id: UUID(), urlString: url, title: title, visitedAt: Date()), at: 0)
        if history.count > 500 {
            history.removeLast(history.count - 500)
        }
    }

    func addBookmarkForActiveTab() {
        guard let tab = activeTab else { return }
        if !bookmarks.contains(where: { $0.urlString == tab.urlString }) {
            bookmarks.insert(
                BookmarkItem(id: UUID(), urlString: tab.urlString, title: tab.displayTitle, folder: activeSpace.name, createdAt: Date()),
                at: 0
            )
            saveState()
            showToast("Saved to Bookmarks")
        }
    }

    func removeBookmark(_ bookmark: BookmarkItem) {
        bookmarks.removeAll { $0.id == bookmark.id }
        saveState()
    }

    // MARK: - Web Actions

    func goBack() {
        guard let id = activeTabID else { return }
        if let web = WebViewManager.shared.existingWebView(for: id), web.canGoBack {
            web.goBack()
        } else if let source = openerByTab[id], let parent = visibleTabs.first(where: { $0.id == source }) {
            selectTab(parent)
        }
    }

    func goForward() {
        guard let id = activeTabID else { return }
        WebViewManager.shared.existingWebView(for: id)?.goForward()
    }

    func reload() {
        guard let id = activeTabID, let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        guard let web = WebViewManager.shared.existingWebView(for: id) else { return }
        if pageFailures.removeValue(forKey: id) != nil, let url = tabs[idx].url {
            web.load(URLRequest(url: url))
        } else {
            web.reload()
        }
    }

    func stopLoading() {
        guard let id = activeTabID else { return }
        WebViewManager.shared.existingWebView(for: id)?.stopLoading()
        pageLoadingProgress = 1
    }

    func shareActiveTab() {
        guard let tab = activeTab, let url = tab.url ?? URL(string: tab.urlString) else { return }
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
        }
        top.present(activity, animated: true)
    }

    func togglePinActiveTab() {
        guard let id = activeTabID else { return }
        togglePinTab(id)
    }

    func togglePinTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id && !$0.isPrivate }) else { return }
        tabs[idx].isPinned.toggle()
        if id == activeTabID && !isShowingOverview { showsPinnedTabs = tabs[idx].isPinned }
        if id == activeTabID && isShowingOverview {
            cancelLanding()
            activeTabID = overviewTabs.first?.id
        }
        showToast(tabs[idx].isPinned ? "Tab Pinned" : "Tab Unpinned")
        saveState()
    }

    // MARK: - Pinch-to-Summarize

    private func summarize(_ webView: WKWebView, tab: BrowserTab, preferences: SummaryPreferences,
                           attempt: Int = 0) async -> PageSummaryResult {
        struct Article: Decodable {
            let title: String?
            let headings: [String]?
            let rawText: String?
        }
        let json = try? await webView.evaluateJavaScript(WebViewManager.extractArticleJS) as? String
        let article = json.flatMap { try? JSONDecoder().decode(Article.self, from: Data($0.utf8)) }
        let rawText = article?.rawText ?? ""
        if island.tabID == tab.id {
            island.sourceText = String(rawText.prefix(8000))
        }
        return await PageSummarizer.summarize(
            title: article?.title.flatMap { $0.isEmpty ? nil : $0 } ?? tab.displayTitle,
            domain: tab.displayHost,
            rawText: rawText,
            headings: article?.headings ?? [],
            preferences: preferences,
            retryCount: attempt
        )
    }

    func askIslandQuestion(_ rawQuestion: String) {
        let question = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !island.isAnswering,
              let islandID = island.id, let tabID = island.tabID,
              let tab = tabs.first(where: { $0.id == tabID }) else { return }
        let history = island.messages
        let currentSummary = island.result
        let preferences = summaryPreferences
        island.appendUserMessage(question)
        let assistantMessageID = island.beginStreamingAssistantMessage()

        Task {
            var pageText = island.sourceText
            if pageText.isEmpty, let wv = WebViewManager.shared.existingWebView(for: tabID) {
                struct Article: Decodable { let rawText: String? }
                let json = try? await wv.evaluateJavaScript(WebViewManager.extractArticleJS) as? String
                let article = json.flatMap { try? JSONDecoder().decode(Article.self, from: Data($0.utf8)) }
                pageText = String((article?.rawText ?? "").prefix(8000))
                if island.id == islandID { island.sourceText = pageText }
            }
            let reply = await PageSummarizer.streamAnswer(
                question: question,
                title: currentSummary?.title ?? tab.displayTitle,
                domain: currentSummary?.domain ?? tab.displayHost,
                rawText: pageText,
                summary: currentSummary,
                history: history,
                preferences: preferences
            ) { [weak self] partial in
                guard let self, self.island.id == islandID else { return }
                self.island.updateStreamingAssistantMessage(id: assistantMessageID, text: partial)
            }
            guard island.id == islandID else { return }
            island.finishStreamingAssistantMessage(id: assistantMessageID, finalText: reply)
        }
    }

    func triggerSummarize(fromPinch: Bool = false) {
        guard let tab = activeTab, let wv = WebViewManager.shared.existingWebView(for: tab.id),
              !isSummarizing, !isShowingSummary else { return }
        island.clear()
        summaryRetryCount = 0
        let sourceURL = wv.url
        let preferences = summaryPreferences
        let cacheKey = tab.isPrivate ? nil : SummaryKey(url: sourceURL?.absoluteString ?? tab.urlString, preferences: preferences)
        let cachedResult = cacheKey.flatMap { summaryCache[$0] }
        let useIsland = DeviceCapabilities.hasDynamicIsland && debug.islandSummary && !tab.isPrivate
        isSummarizing = true
        isDismissingSummary = false
        activeSummary = nil
        if !useIsland { presentSummary() }

        Task {
            defer { isSummarizing = false }
            if useIsland {
                let startScale = fromPinch ? max(0.8, min(0.92, pinchSummarizeScale)) : 0.94
                withAnimation(.smooth(duration: 0.12)) {
                    pinchSummarizeScale = startScale
                }
                let image = await WebViewManager.shared.captureSnapshot(for: tab.id)
                guard activeTabID == tab.id, !showsTabOverview, wv.url == sourceURL else {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) { pinchSummarizeScale = 1 }
                    return
                }
                if let image { snapshots[tab.id] = image }
                if debug.islandSummary {
                    island.begin(tab: tab, image: image, scale: startScale)
                    // Smoothly restore the live webpage behind the ballot-box vacuum animation
                    withAnimation(.spring(duration: 0.44, bounce: 0.08)) {
                        pinchSummarizeScale = 1
                    }
                } else {
                    presentSummary()
                }
            } else {
                await captureSnapshot(for: tab.id)
            }

            if let cachedResult {
                if debug.delaySummaryResponse {
                    try? await Task.sleep(for: .seconds(5))
                }
                if activeTab?.id == tab.id && isShowingSummary && !isDismissingSummary && wv.url == sourceURL {
                    activeSummary = cachedResult
                }
                if island.tabID == tab.id {
                    if wv.url == sourceURL { island.finish(cachedResult) }
                    else { island.clear() }
                }
                return
            }

            let started = ContinuousClock.now
            let result = await summarize(wv, tab: tab, preferences: preferences)
            if debug.delaySummaryResponse {
                let elapsed = ContinuousClock.now - started
                let target = Duration.seconds(5)
                if elapsed < target {
                    try? await Task.sleep(for: target - elapsed)
                }
            }
            if let cacheKey {
                summaryCache[cacheKey] = result
            }
            if activeTab?.id == tab.id && isShowingSummary && !isDismissingSummary && wv.url == sourceURL {
                activeSummary = result
            }
            if island.tabID == tab.id {
                if wv.url == sourceURL { island.finish(result) }
                else { island.clear() }
            }
        }
    }

    static let islandLiftScale: CGFloat = 0.8
    static let islandLiftDuration: Double = 0.16

    func retryIslandSummary() {
        guard let tab = activeTab, let wv = WebViewManager.shared.existingWebView(for: tab.id),
              !isSummarizing else { return }
        let sourceURL = wv.url
        let preferences = summaryPreferences
        let cacheKey = tab.isPrivate ? nil : SummaryKey(url: sourceURL?.absoluteString ?? tab.urlString, preferences: preferences)
        if let cacheKey {
            summaryCache.removeValue(forKey: cacheKey)
        }
        summaryRetryCount += 1
        let attempt = summaryRetryCount
        let started = ContinuousClock.now
        isSummarizing = true
        island.retry()

        Task {
            defer { self.isSummarizing = false }
            let result = await summarize(wv, tab: tab, preferences: preferences, attempt: attempt)
            // Keep the processing shimmer pill visible briefly even when fallback runs in <1ms
            let minDuration = debug.delaySummaryResponse ? Duration.seconds(5) : Duration.milliseconds(550)
            let elapsed = ContinuousClock.now - started
            if elapsed < minDuration {
                try? await Task.sleep(for: minDuration - elapsed)
            }
            if let cacheKey {
                summaryCache[cacheKey] = result
            }
            if island.tabID == tab.id {
                if wv.url == sourceURL { island.finish(result) }
                else { island.clear() }
            }
        }
    }

    private func presentSummary() {
        withAnimation(.spring(duration: 0.36, bounce: 0.14)) {
            pinchSummarizeScale = 1
            isShowingSummary = true
        }
    }

    func dismissSummary() {
        guard isShowingSummary, !isDismissingSummary else { return }
        withAnimation(.smooth(duration: 0.34), completionCriteria: .logicallyComplete) {
            isDismissingSummary = true
        } completion: { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                self.isShowingSummary = false
                self.isDismissingSummary = false
                self.activeSummary = nil
            }
        }
    }

    func jumpToPassage(_ anchor: String) {
        passageSelectionCount += 1
        dismissSummary()
        guard let id = activeTabID, let wv = WebViewManager.shared.existingWebView(for: id) else { return }
        Task {
            _ = try? await wv.evaluateJavaScript(WebViewManager.scrollToPassageJS(anchor: anchor))
        }
    }

    // MARK: - Reader Mode

    func openReaderMode() {
        guard let tab = activeTab, let wv = WebViewManager.shared.existingWebView(for: tab.id) else { return }
        let sourceURL = wv.url
        Task {
            let rawJSON = (try? await wv.evaluateJavaScript(WebViewManager.extractArticleJS)) as? String
            guard let data = rawJSON?.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                showToast("Reader unavailable on this page")
                return
            }
            let title = (obj["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tab.displayTitle
            let byline = (obj["byline"] as? String) ?? ""
            let paragraphs = (obj["paragraphs"] as? [String]) ?? []
            let wordCount = paragraphs.joined(separator: " ").split(whereSeparator: \.isWhitespace).count
            guard activeTab?.id == tab.id, !showsTabOverview, wv.url == sourceURL else { return }
            self.activeReaderArticle = ReaderArticle(
                title: title,
                byline: byline,
                domain: tab.displayHost,
                paragraphs: paragraphs.isEmpty ? ["No readable article paragraphs found on this page."] : paragraphs,
                wordCount: wordCount
            )
        }
    }

    // MARK: - Copy Prompt & Hide Items

    func startPicker(_ mode: PickerMode) {
        pickerMode = mode
        inspectedElement = nil
        isShowingDevTools = false
        isShowingMoreMenu = false
        guard let id = activeTabID, let wv = WebViewManager.shared.existingWebView(for: id) else { return }
        let modeName = (mode == .copyPrompt) ? "copyPrompt" : "hideItems"
        Task {
            _ = try? await wv.evaluateJavaScript(WebViewManager.startElementPickerJS(mode: modeName))
        }
    }

    func stopPicker() {
        pickerMode = .none
        inspectedElement = nil
        guard let id = activeTabID, let wv = WebViewManager.shared.existingWebView(for: id) else { return }
        Task {
            _ = try? await wv.evaluateJavaScript(WebViewManager.stopElementPickerJS)
        }
    }

    func hideInspectedElement() {
        guard let el = inspectedElement, let tab = activeTab else { return }
        let host = tab.displayHost
        var list = hiddenSelectorsByDomain[host] ?? []
        if !list.contains(el.selector) {
            list.append(el.selector)
            hiddenSelectorsByDomain[host] = list
        }
        if let wv = WebViewManager.shared.existingWebView(for: tab.id) {
            Task {
                _ = try? await wv.evaluateJavaScript(WebViewManager.hideSelectorsJS(list))
            }
        }
        inspectedElement = nil
        showToast("Element hidden on \(host)")
        saveState()
    }

    func applyHiddenSelectorsIfNeeded(for tab: BrowserTab, webView: WKWebView) {
        let host = tab.displayHost
        if let selectors = hiddenSelectorsByDomain[host], !selectors.isEmpty {
            Task {
                _ = try? await webView.evaluateJavaScript(WebViewManager.hideSelectorsJS(selectors))
            }
        }
        if let css = customCSSByDomain[host], !css.isEmpty {
            let escaped = css.replacingOccurrences(of: "`", with: "\\`")
            Task {
                _ = try? await webView.evaluateJavaScript("""
                (() => {
                  let s = document.getElementById('__atlas_custom_css');
                  if (!s) { s = document.createElement('style'); s.id = '__atlas_custom_css'; document.head.appendChild(s); }
                  s.textContent = `\(escaped)`;
                })();
                """)
            }
        }
    }

    func retryDownload(_ id: UUID) {
        let fallbackWebView = activeTabID.flatMap { WebViewManager.shared.existingWebView(for: $0) }
        downloads.retry(id: id, fallbackWebView: fallbackWebView, fallbackTabID: activeTabID)
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toastDismissal?.cancel()
        toastMessage = message
        toastDismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    // MARK: - Persistence


    private let persistenceQueue = DispatchQueue(label: "Atlas.persistence", qos: .utility)

    @ObservationIgnored private var canSaveSession = true

    func saveState() {
        guard canSaveSession else { return }
        let persistedTabs = tabs.filter { !$0.isPrivate }
        let state = PersistedState(
            useSpaces: useSpaces,
            spaces: spaces,
            activeSpaceID: activeSpaceID,
            tabs: persistedTabs,
            history: history,
            bookmarks: bookmarks,
            searchEngine: searchEngine,
            globalBlockingEnabled: globalBlockingEnabled,
            hiddenSelectorsByDomain: hiddenSelectorsByDomain,
            localhostPairedHost: localhostPairedHost,
            activeTabID: activeTab?.isPrivate == false ? activeTabID : nil,
            downloads: downloads.persistableItems
        )
        let url = persistenceURL
        persistenceQueue.async {
            do {
                let data = try JSONEncoder().encode(state)
                try data.write(to: url, options: .atomic)
            } catch {
                print("Could not save browser state: \(error.localizedDescription)")
            }
        }
    }

    private func loadState() {
        guard FileManager.default.fileExists(atPath: persistenceURL.path) else { return }
        let state: PersistedState
        do {
            let data = try Data(contentsOf: persistenceURL)
            state = try JSONDecoder().decode(PersistedState.self, from: data)
        } catch {
            let backup = persistenceURL.deletingLastPathComponent()
                .appendingPathComponent("atlas-recovery-\(UUID().uuidString).json")
            do {
                try FileManager.default.copyItem(at: persistenceURL, to: backup)
                showToast("Session unavailable. A recovery copy was saved.")
            } catch {
                canSaveSession = false
                showToast("Session unavailable. Saving paused to protect your data.")
            }
            return
        }
        useSpaces = state.useSpaces ?? false
        spaces = state.spaces.isEmpty ? BrowserSpace.defaults : state.spaces
        activeSpaceID = state.activeSpaceID
        tabs = state.tabs.filter { !$0.isPrivate }
        if let restored = visibleTabs.first(where: { $0.id == state.activeTabID }) {
            activeTabID = restored.id
            showsPinnedTabs = restored.isPinned
        }
        history = state.history
        bookmarks = state.bookmarks
        searchEngine = state.searchEngine
        globalBlockingEnabled = state.globalBlockingEnabled
        hiddenSelectorsByDomain = state.hiddenSelectorsByDomain
        localhostPairedHost = state.localhostPairedHost
        if let savedDownloads = state.downloads {
            downloads.restore(savedDownloads)
        }
    }
}
