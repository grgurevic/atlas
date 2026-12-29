import SwiftUI

struct BrowserPageView: View {
    let tab: BrowserTab
    let store: BrowserStore
    let preview: Anchor<CGRect>?
    let insets: EdgeInsets
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let drag: CGSize
    @State private var landingFrame: CGRect?

    var body: some View {
        GeometryReader { proxy in
            let screen = CGRect(origin: .zero, size: proxy.size)
            let measured = preview.map { proxy[$0] }.flatMap { rect in
                rect.width > 0 && rect.height > 0 && rect.intersects(screen) ? rect : nil
            }
            let frozen = store.landingTabID == tab.id ? landingFrame : nil
            let target = frozen ?? measured ?? screen
            // Keep the bottom of the page under the finger. Only aim for the card on release.
            let docked = store.showsTabOverview
            let concealed = docked && (reduceMotion || store.landingTabID != tab.id)
            let drag = reduceMotion || docked ? CGSize.zero : self.drag
            let lift = min(max(0, -drag.height), screen.height * 0.78)
            let top = min(screen.height * 0.16, 112, lift * 0.52)
            let shrink = 1 - (lift + top) / max(1, screen.height)
            let tracking = CGRect(x: screen.midX * (1 - shrink) + min(1, lift / 100) * drag.width * 0.42,
                                  y: top, width: screen.width * shrink, height: screen.height * shrink)
            let opening = store.openingTabID == tab.id
            let frame = (docked || opening) && !reduceMotion ? target : tracking
            let scale = max(frame.width / max(1, screen.width), frame.height / max(1, screen.height))
            let rounding = (docked || opening) ? 1 : min(1, lift / 90)
            let pinch = reduceMotion ? 1 : store.pinchSummarizeScale
            let islandPinch = DeviceCapabilities.hasDynamicIsland && store.debug.islandSummary && !tab.isPrivate
            let glassCards = store.debug.glassTabCards
            let radius: CGFloat = switch store.overviewLayout {
            case .list: 10
            case .grid: glassCards ? 16 : 20
            case .stack: glassCards ? 20 : 24
            }
            let screenRadius: CGFloat = DeviceCapabilities.hasDynamicIsland ? 55 : 38
            let isTransforming = docked || opening || lift > 0 || pinch < 0.999
            let cornerRadius: CGFloat = if !isTransforming {
                0
            } else if docked || opening {
                radius
            } else {
                screenRadius + (radius - screenRadius) * rounding
            }
            let inFlight = (docked || opening || lift > 0) && !concealed

            let activeRadius = cornerRadius + (islandPinch ? 0 : (1 - pinch) * 160)

            // Scale and crop a constant-size viewport. Resizing WKWebView would reflow the page.
            ZStack {
                if pinch < 0.999 && !docked {
                    Color.black
                        .opacity(islandPinch ? min(0.92, (1 - pinch) * 5.2) : min(1.0, (1 - pinch) * 8.0))
                        .frame(width: screen.width, height: screen.height)
                        .allowsHitTesting(false)
                }

                WebViewContainer(
                    tab: tab,
                    store: store,
                    insets: insets,
                    moving: self.drag != .zero,
                    topProgressiveBlur: store.debug.topProgressiveBlur && !docked && !inFlight && pinch > 0.995
                )
                    .equatable()
                    .id(tab.id)
                    .frame(width: screen.width, height: screen.height)
                    .background(Color(.systemBackground))
                    .overlay {
                        if let message = store.pageFailures[tab.id] {
                            ContentUnavailableView {
                                Label("Couldn’t Load Page", systemImage: "globe")
                            } description: {
                                Text(message)
                            } actions: {
                                Button("Try Again") { store.reload() }
                                    .buttonStyle(.borderedProminent)
                                Button("Show Tabs", action: store.openTabOverview)
                                    .tint(AtlasColors.control)
                            }
                            .background(Color(.systemBackground))
                        }
                    }
                    .scaleEffect(scale, anchor: .top)
                    .frame(width: max(1, frame.width), height: max(1, frame.height), alignment: .top)
                    .clipShape(.rect(cornerRadius: activeRadius, style: .continuous))
                    .background {
                        if inFlight && pinch > 0.995 {
                            RoundedRectangle(cornerRadius: activeRadius, style: .continuous)
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.10), radius: 12, y: 6)
                        }
                    }
                    .scaleEffect(islandPinch ? 1 : pinch)
                    .modifier(IslandCaptureFrame(size: screen.size, scale: islandPinch ? pinch : 1))
                    .position(x: frame.midX, y: frame.midY)
            }
                .animation(reduceMotion ? .easeOut(duration: 0.18) : nil) { page in
                    page.opacity(concealed ? 0 : 1)
                }
                .onChange(of: store.landingTabID) { _, id in
                    if id != tab.id { landingFrame = nil }
                }
                .onChange(of: store.showsTabOverview) { _, showing in
                    if !showing { landingFrame = nil }
                }
        }
        .task(id: tab.id) {
            guard store.openingTabID == tab.id else { return }
            await Task.yield()
            guard !Task.isCancelled, store.activeTabID == tab.id, store.openingTabID == tab.id else { return }
            withAnimation(reduceMotion ? nil : store.debug.spring) {
                store.openingTabID = nil
            }
        }
    }
}
