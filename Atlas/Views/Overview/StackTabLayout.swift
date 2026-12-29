import SwiftUI

struct StackTabLayout: View {
    let store: BrowserStore
    let tabNamespace: Namespace.ID

    var body: some View {
        GeometryReader { geometry in
            let cardWidth = min(max(240, geometry.size.width - 72), 360)
            let cardHeight = min(max(300, geometry.size.height - 96), cardWidth * 1.48)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 18) {
                    ForEach(store.overviewTabs) { tab in
                        let isSelected = store.selectedTabIDs.contains(tab.id)
                        let glassCards = store.debug.glassTabCards
                        let innerRadius: CGFloat = glassCards ? 20 : 24
                        // Concentric Liquid Glass card: outerRadius (30) = innerRadius (20) + padding (10)
                        VStack(alignment: .leading, spacing: 10) {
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
                                    .frame(
                                        width: glassCards ? cardWidth - 20 : cardWidth,
                                        height: glassCards ? cardHeight - 20 : cardHeight
                                    )
                                    .opacity(store.hidesPreview(for: tab.id) ? 0 : 1)
                                    .animation(nil, value: store.hidesPreview(for: tab.id))
                                    .contentShape(.rect)
                                    .anchorPreference(key: TabPreviewBounds.self, value: .bounds) { [tab.id: $0] }
                                    .overlay(alignment: .topTrailing) {
                                        if store.isSelectingTabs {
                                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                                .font(.title2)
                                                .foregroundStyle(isSelected ? AtlasColors.control : Color.white)
                                                .padding(12)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tab.isPrivate ? "Open Private Tab" : "Open \(tab.displayTitle)")
                        }
                        .padding(glassCards ? 10 : 0)
                        .frame(width: cardWidth)
                        .modifier(OptionalGlassCard(enabled: glassCards, cornerRadius: 30))
                        .matchedGeometryEffect(id: tab.id, in: tabNamespace)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.88).combined(with: .opacity),
                            removal: .scale(scale: 0.80).combined(with: .opacity)
                        ))
                        .contextMenu { TabCardActions(tab: tab, store: store) }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, max(24, (geometry.size.width - cardWidth) / 2))
                .padding(.vertical, 20)
                .animation(.spring(duration: 0.22, bounce: 0.06), value: store.overviewTabs.map(\.id))
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
        }
    }
}
