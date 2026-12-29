import SwiftUI
import WebKit

struct WebViewContainer: UIViewRepresentable, Equatable {
    // The parent transforms the page. Intermediate drag positions never change WebKit's layout.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.store === rhs.store && lhs.tab == rhs.tab &&
            lhs.insets == rhs.insets && lhs.moving == rhs.moving &&
            lhs.topProgressiveBlur == rhs.topProgressiveBlur
    }

    let tab: BrowserTab
    let store: BrowserStore
    let insets: EdgeInsets
    let moving: Bool
    let topProgressiveBlur: Bool

    func makeCoordinator() -> WebViewCoordinator {
        WebViewCoordinator(store: store, tabID: tab.id)
    }

    func makeUIView(context: Context) -> UIView {
        let container = WebPageContainer(frame: .zero)
        container.backgroundColor = .clear
        container.isOpaque = false
        attachWebView(to: container, coordinator: context.coordinator)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let webView = uiView.subviews.first as? WKWebView {
            webView.scrollView.topEdgeEffect.style = .soft
            webView.scrollView.topEdgeEffect.isHidden = !topProgressiveBlur
        }
        guard !moving, !store.showsTabOverview, !store.hidesBottomToolbar, !store.isShowingSummary,
              let container = uiView as? WebPageContainer else { return }
        let bottomBarClearance: CGFloat = 56
        container.pageInsets = UIEdgeInsets(top: insets.top, left: insets.leading,
                                            bottom: insets.bottom + bottomBarClearance, right: insets.trailing)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: WebViewCoordinator) {
        coordinator.detach()
        uiView.subviews.forEach { $0.removeFromSuperview() }
    }

    private func attachWebView(to container: UIView, coordinator: WebViewCoordinator) {
        let space = store.spaces.first(where: { $0.id == tab.spaceID })
        let webView = WebViewManager.shared.webView(
            for: tab,
            space: space,
            coordinator: coordinator
        )
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
    }
}
