import SwiftUI
import WebKit

/// Keyboard-aware overlay hosting Atlas's native iOS 26/27 `.safeAreaInset(edge: .bottom)`
/// for both the browsing address pill and the search / Find on Page input bar.
/// Placed as a sibling above the keyboard-ignoring webpage layer so content always
/// flows seamlessly behind the rounded corners of the iOS 26/27 keyboard.
struct BrowserBottomChromeOverlay: View {
    @Bindable var store: BrowserStore
    let pull: GestureState<CGSize>
    let showsWebBar: Bool
    let showsOverviewBar: Bool

    @State private var fieldText = ""
    @State private var selection: TextSelection?
    @FocusState private var focused: Bool
    @State private var noMatch = false
    @State private var findRequest = UUID()
    @State private var query: String = ""
    @State private var privateMode: Bool = false
    @State private var initialized = false
    @State private var canRequestSuggestions = false
    @State private var remoteResult: (query: String, suggestions: [String])?
    @AppStorage("addressBar.googleSuggestions") private var googleSuggestions = false
    private var bookmarks = BookmarkAppearance()

    @Namespace private var glassNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var finding: Bool { store.searchMode == .find }
    private var opensNewTab: Bool { store.newTabPrivateMode != nil }
    private var barVisible: Bool { store.isShowingSearch || showsWebBar || showsOverviewBar }

    private var showsOverviewBookmarks: Bool {
        let notScrollHidden = store.debug.fixedBookmarks || !store.isOverviewBookmarksHidden
        return !store.isShowingSearch && showsOverviewBar && store.showsTabOverview
            && !store.isViewingPrivate && !store.isSelectingTabs
            && bookmarks.showBar && !store.bookmarks.isEmpty && notScrollHidden
    }

    private var remoteQuery: String? {
        let input = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard store.searchMode == .address, initialized, canRequestSuggestions, googleSuggestions, !privateMode,
              AddressBarInput.allowsRemoteSuggestions(for: input) else { return nil }
        return input
    }

    private enum Layout {
        static let searchInset: CGFloat = 12
        static let browseHorizontalInset: CGFloat = 32
        static let browseBottomOffset: CGFloat = -6
        static let barSpacing: CGFloat = 8
    }

    var body: some View {
        let request = remoteQuery
        ZStack(alignment: .bottom) {
            if store.searchMode == .address {
                Color.black.opacity(privateMode ? 0.36 : 0.16)
                    .ignoresSafeArea(.all)
                    .onTapGesture { dismiss() }
                    .transition(.opacity)
            }

            if store.isShowingSearch {
                searchAccessoryStack
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.16) : .snappy(duration: 0.28), value: store.searchMode)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if barVisible {
                GlassEffectContainer(spacing: 8) {
                    VStack(spacing: 10) {
                        if showsOverviewBookmarks {
                            OverviewBookmarksBar(store: store)
                                .glassEffect(.regular, in: .rect(cornerRadius: 24))
                                .glassEffectID("bookmarks", in: glassNamespace)
                                .glassEffectTransition(.materialize)
                        }

                        Group {
                            if store.isShowingSearch {
                                searchBar
                            } else if showsOverviewBar {
                                OverviewBottomControls(
                                    store: store,
                                    glassNamespace: glassNamespace
                                )
                            } else {
                                BrowserToolbarControls(
                                    store: store,
                                    pull: pull,
                                    glassNamespace: glassNamespace
                                )
                            }
                        }
                        .background(alignment: .top) {
                            if !reduceMotion && (store.isShowingSearch || showsOverviewBar) {
                                PureBackdropBlur(radius: 16)
                                    .frame(width: UIScreen.main.bounds.width, height: 520)
                                    .mask {
                                        LinearGradient(
                                            stops: [
                                                .init(color: .clear, location: 0.0),
                                                .init(color: .black.opacity(0.82), location: 0.10),
                                                .init(color: .black, location: 0.16),
                                                .init(color: .black, location: 1.0),
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    }
                                    .offset(y: -24)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                }
                .padding(.horizontal, store.isShowingSearch ? Layout.searchInset : Layout.browseHorizontalInset)
                .padding(.top, store.isShowingSearch ? Layout.searchInset : 0)
                .padding(.bottom, store.isShowingSearch ? Layout.searchInset : Layout.browseBottomOffset)
                .animation(
                    reduceMotion ? .easeOut(duration: 0.16) : .snappy(duration: 0.28),
                    value: "\(store.searchMode.debugDescription)-\(showsOverviewBar)-\(showsOverviewBookmarks)"
                )
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.18), value: barVisible)
        .onChange(of: store.searchMode, initial: true) { previous, mode in
            if previous == .find { clearFind() }
            guard let mode else {
                focused = false
                initialized = false
                return
            }
            if !initialized || previous == nil {
                privateMode = store.newTabPrivateMode ?? store.isViewingPrivate
            }
            query = mode == .find || opensNewTab || store.showsTabOverview ? "" : store.activeTab?.urlString ?? ""
            fieldText = query
            selection = nil
            canRequestSuggestions = false
            remoteResult = nil
            initialized = true
            focused = true
        }
        .onChange(of: focused) { _, isFocused in
            guard isFocused, store.isShowingSearch,
                  !finding, !opensNewTab, !fieldText.isEmpty,
                  fieldText == store.activeTab?.urlString else { return }
            selection = TextSelection(range: fieldText.startIndex..<fieldText.endIndex)
        }
        .task(id: request) {
            if let request { await fetchRecommendations(for: request) }
        }
        .onDisappear { if finding { clearFind() } }
    }

    // MARK: - Suggestions & Find Controls

    private var searchAccessoryStack: some View {
        VStack(spacing: Layout.searchInset) {
            Spacer(minLength: 0)
            if store.searchMode == .address {
                suggestions
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))
                    .padding(.horizontal, Layout.searchInset)
            }
            if finding {
                HStack {
                    if noMatch { Text("No matches").font(.caption) }
                    Button("Previous", systemImage: "chevron.up") { find(backwards: true) }
                    Button("Next", systemImage: "chevron.down") { find(backwards: false) }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .disabled(query.isEmpty)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, Layout.searchInset)
            }
        }
    }

    // MARK: - Native iOS 26/27 Search Bar (48pt height matching Safari)

    private var searchBar: some View {
        HStack(spacing: Layout.barSpacing) {
            HStack(spacing: Layout.barSpacing) {
                TextField(
                    finding ? "Find on Page" : (privateMode ? "Private search or URL" : "Search or enter URL"),
                    text: searchText,
                    selection: $selection
                )
                .font(.body)
                .focused($focused)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .keyboardType(finding ? .default : .webSearch)
                .submitLabel(finding ? .search : .go)
                .textInputAutocapitalization(.never)
                .onSubmit {
                    if finding { find(backwards: false) } else { submit(fieldText) }
                }
                .onAppear {
                    if store.isShowingSearch && !focused {
                        focused = true
                    }
                }

                if !fieldText.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") {
                        fieldText = ""
                        query = ""
                        remoteResult = nil
                        if finding { clearFind() }
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .glassEffect(.regular.interactive(), in: .capsule)
            .glassEffectID("pill", in: glassNamespace)
            .glassEffectTransition(.matchedGeometry)

            if finding {
                Button {
                    store.searchMode = .address
                } label: {
                    Image(systemName: "globe")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("mode", in: glassNamespace)
                .glassEffectTransition(.matchedGeometry)
                .accessibilityLabel("Address Bar")
            } else {
                Button {
                    privateMode.toggle()
                    canRequestSuggestions = false
                    remoteResult = nil
                    fieldText = query
                    selection = nil
                } label: {
                    IncognitoIcon(size: 18)
                        .foregroundStyle(privateMode ? AtlasColors.confirmation : .primary)
                        .frame(width: 48, height: 48)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("mode", in: glassNamespace)
                .glassEffectTransition(.matchedGeometry)
                .accessibilityLabel("Private Browsing")
                .accessibilityValue(privateMode ? "On" : "Off")
            }

            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 48)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .glassEffectID("cancel", in: glassNamespace)
            .glassEffectTransition(.matchedGeometry)
            .accessibilityLabel("Cancel")
        }
    }

    // MARK: - Search & Find Logic

    private var searchText: Binding<String> {
        Binding(get: { fieldText }, set: { input in
            guard initialized else { return }
            let inserting = (input.count > query.count && input.hasPrefix(query)) || (input.count == 1 && !query.hasPrefix(input))
            fieldText = input
            query = input
            remoteResult = nil
            if finding {
                find(backwards: false)
                return
            }
            canRequestSuggestions = true
            guard inserting, !privateMode,
                  let full = AddressBarMatches(store: store, query: input).completion(for: input) else { return }
            canRequestSuggestions = false
            fieldText = full
            selection = TextSelection(range: full.index(full.startIndex, offsetBy: input.count)..<full.endIndex)
        })
    }

    private var suggestions: some View {
        SearchSuggestions(
            query: query, privateMode: privateMode, searchEngine: store.searchEngine,
            matches: privateMode ? nil : AddressBarMatches(store: store, query: query),
            opensNewTab: opensNewTab,
            remoteSuggestions: remoteQuery == remoteResult?.query ? remoteResult?.suggestions ?? [] : [],
            onSearch: { submitSearch($0, useShortcut: true) },
            onSearchSuggestion: { submitSearch($0, useShortcut: false) },
            onNavigate: navigate,
            onSelectTab: { tab in
                if opensNewTab {
                    if let url = tab.url { navigate(url) }
                } else {
                    store.selectTab(tab)
                    dismiss()
                }
            }
        )
    }

    private func find(backwards: Bool) {
        guard let web = store.currentWebView else { return }
        let request = UUID()
        findRequest = request
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.wraps = true
        web.find(query, configuration: config) { result in
            guard findRequest == request else { return }
            noMatch = !query.isEmpty && !result.matchFound
        }
    }

    private func clearFind() {
        findRequest = UUID()
        noMatch = false
        store.currentWebView?.find("") { _ in }
    }

    private func fetchRecommendations(for input: String) async {
        do {
            try await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, remoteQuery == input,
                  let url = SearchEngine.queryURL("https://suggestqueries.google.com/complete/search", items: [
                    .init(name: "client", value: "firefox"),
                    .init(name: "q", value: input),
                  ]) else { return }

            let (data, _) = try await URLSession.shared.data(from: url)
            guard !Task.isCancelled, remoteQuery == input,
                  let array = try JSONSerialization.jsonObject(with: data) as? [Any],
                  array.count >= 2, let suggestions = array[1] as? [String] else { return }

            var seen: Set<String> = [input.lowercased()]
            let filtered = suggestions.filter { seen.insert($0.lowercased()).inserted }
            remoteResult = (input, Array(filtered.prefix(5)))
        } catch {
            // Local matches remain available if the request fails.
        }
    }

    private func submit(_ raw: String) {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = AddressBarInput.navigationURL(for: input) {
            navigate(url)
        } else {
            submitSearch(input, useShortcut: true)
        }
    }

    private func submitSearch(_ input: String, useShortcut: Bool) {
        guard !input.isEmpty else { return }
        if useShortcut, let shortcut = SearchShortcut.parse(input) {
            let query = shortcut.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty, let url = shortcut.shortcut.url(for: query) else { return }
            navigate(url)
        } else if let url = store.searchEngine.searchURL(for: input) {
            navigate(url)
        }
    }

    private func navigate(_ url: URL) {
        store.openURLOrQuery(url.absoluteString, inNewTab: opensNewTab || store.showsTabOverview, isPrivate: privateMode)
        dismiss()
    }

    private func dismiss() {
        focused = false
        initialized = false
        remoteResult = nil
        store.isShowingSearch = false
    }
}
