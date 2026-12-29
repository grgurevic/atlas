import SwiftUI

struct ListTabLayout: View {
    let store: BrowserStore
    let tabNamespace: Namespace.ID

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(store.overviewTabs) { tab in
                    let isSelected = store.selectedTabIDs.contains(tab.id)
                    let glassCards = store.debug.glassTabCards
                    HStack(spacing: 14) {
                        if store.isSelectingTabs {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isSelected ? AtlasColors.control : Color.secondary)
                        }

                        // Compact, properly clipped thumbnail (zero text overflow!)
                        compactThumbnail(for: tab)
                            .frame(width: 46, height: 58, alignment: .top)
                            .opacity(store.hidesPreview(for: tab.id) ? 0 : 1)
                            .animation(nil, value: store.hidesPreview(for: tab.id))
                            .contentShape(.rect)
                            .anchorPreference(key: TabPreviewBounds.self, value: .bounds) { [tab.id: $0] }
                            .clipShape(.rect(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(tab.isPrivate ? "Private tab" : tab.displayTitle)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                            Text(tab.isPrivate ? "Private browsing" : tab.displayHost)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if !store.isSelectingTabs {
                            Button("Close Tab", systemImage: "xmark") {
                                withAnimation(.spring(duration: 0.22, bounce: 0.06)) {
                                    store.closeTab(tab)
                                }
                            }
                            .labelStyle(.iconOnly)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .background { Circle().fill(Color.primary.opacity(0.08)).frame(width: 30, height: 30) }
                            .buttonStyle(IconHitStyle(size: 44))
                        }
                    }
                    // Concentric Liquid Glass row: outerRadius (20) = innerRadius (10) + padding (10)
                    .padding(glassCards ? 10 : 12)
                    .modifier(OptionalGlassListRow(enabled: glassCards))
                    .padding(.horizontal, 16)
                    .contentShape(.rect)
                    .matchedGeometryEffect(id: tab.id, in: tabNamespace)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92).combined(with: .opacity),
                        removal: .scale(scale: 0.84).combined(with: .opacity)
                    ))
                    .onTapGesture {
                        if store.isSelectingTabs {
                            if isSelected {
                                store.selectedTabIDs.remove(tab.id)
                            } else {
                                store.selectedTabIDs.insert(tab.id)
                            }
                        } else {
                            withAnimation(.spring(duration: 0.38, bounce: 0.14)) {
                                store.selectTab(tab)
                            }
                        }
                    }
                    .contextMenu { TabCardActions(tab: tab, store: store) }
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 120)
            .animation(.spring(duration: 0.22, bounce: 0.06), value: store.overviewTabs.map(\.id))
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectHidden(true, for: .bottom)
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top
        } action: { oldY, newY in
            guard !store.debug.fixedBookmarks else { return }
            let delta = newY - oldY
            if newY <= 8 {
                store.isOverviewBookmarksHidden = false
            } else if delta > 6 {
                store.isOverviewBookmarksHidden = true
            } else if delta < -6 {
                store.isOverviewBookmarksHidden = false
            }
        }
    }

    @ViewBuilder
    private func compactThumbnail(for tab: BrowserTab) -> some View {
        if tab.isPrivate {
            ZStack {
                Color(.tertiarySystemGroupedBackground)
                IncognitoIcon(size: 20)
                    .opacity(0.75)
            }
        } else if let snapshot = store.snapshots[tab.id] {
            Image(uiImage: snapshot)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color(.tertiarySystemGroupedBackground)
                FaviconView(url: tab.faviconURL, size: 22)
            }
        }
    }
}
