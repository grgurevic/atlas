import SwiftUI

struct GridTabLayout: View {
    let store: BrowserStore
    let tabNamespace: Namespace.ID
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @State private var lastScrollY: CGFloat = 0

    private let gridColumns = [GridItem(.adaptive(minimum: 146), spacing: 14)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: 20) {
                ForEach(store.overviewTabs) { tab in
                    let isSelected = store.selectedTabIDs.contains(tab.id)
                    let glassCards = store.debug.glassTabCards
                    let innerRadius: CGFloat = glassCards ? 16 : 20
                    // Concentric Liquid Glass card: outerRadius (24) = innerRadius (16) + padding (8)
                    VStack(alignment: .leading, spacing: 7) {
                        TabCardHeader(tab: tab, store: store)
                            .padding(.horizontal, glassCards ? 2 : 0)
                        Button {
                            if store.isSelectingTabs {
                                if isSelected {
                                    store.selectedTabIDs.remove(tab.id)
                                } else {
                                    store.selectedTabIDs.insert(tab.id)
                                }
                            } else {
                                store.selectTab(tab)
                            }
                        } label: {
                            TabCardSurface(tab: tab, cornerRadius: innerRadius, store: store)
                                .frame(height: hSizeClass == .regular ? (glassCards ? 202 : 210) : (glassCards ? 226 : 238))
                                .opacity(store.hidesPreview(for: tab.id) ? 0 : 1)
                                .animation(nil, value: store.hidesPreview(for: tab.id))
                                .contentShape(.rect)
                                .anchorPreference(key: TabPreviewBounds.self, value: .bounds) { [tab.id: $0] }
                                .overlay(alignment: .topTrailing) {
                                    if store.isSelectingTabs {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(isSelected ? AtlasColors.control : Color.white)
                                            .padding(10)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tab.isPrivate ? "Open Private Tab" : "Open \(tab.displayTitle)")
                    }
                    .padding(glassCards ? 8 : 0)
                    .modifier(OptionalGlassCard(enabled: glassCards, cornerRadius: 24))
                    .matchedGeometryEffect(id: tab.id, in: tabNamespace)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.88).combined(with: .opacity),
                        removal: .scale(scale: 0.8).combined(with: .opacity)
                    ))
                    .contextMenu { TabCardActions(tab: tab, store: store) }
                }
            }
            .padding(.horizontal, 16)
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
}
