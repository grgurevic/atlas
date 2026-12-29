import SwiftUI
import WebKit

@MainActor
final class WebViewCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIScrollViewDelegate, WKScriptMessageHandler, UIGestureRecognizerDelegate {
    let store: BrowserStore
    let tabID: UUID
    private weak var webView: WKWebView?
    private var observations: [NSKeyValueObservation] = []
    private var previousPanY: CGFloat = 0
    private var previewTask: Task<Void, Never>?
    private var scrollTravel: CGFloat = 0
    private var pinchGesture: UIPinchGestureRecognizer?
    private var scrollPanGesture: UIPanGestureRecognizer?
    private var refreshControl: UIRefreshControl?
    private var canSummarizePinch = false
    private var pinchArmed = false
    private var disabledWebViewPinch = false

    init(store: BrowserStore, tabID: UUID) {
        self.store = store
        self.tabID = tabID
    }

    func attach(to webView: WKWebView) {
        self.webView = webView
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.delegate = self

        let ucc = webView.configuration.userContentController
        ucc.removeScriptMessageHandler(forName: "atlasPicker")
        ucc.add(self, name: "atlasPicker")

        // Two-finger pinch-in on a page triggers Pinch-to-Summarize
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePagePinch(_:)))
        pinch.delegate = self
        webView.addGestureRecognizer(pinch)
        self.pinchGesture = pinch

        // Passive simultaneous pan recognizer catches vertical scroll on ALL sites (including SPA inner CSS divs)
        let scrollPan = UIPanGestureRecognizer(target: self, action: #selector(handleScrollPan(_:)))
        scrollPan.cancelsTouchesInView = false
        scrollPan.delegate = self
        webView.addGestureRecognizer(scrollPan)
        self.scrollPanGesture = scrollPan
        // Native pull-to-refresh on the webview's scroll view
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(handlePullToRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        self.refreshControl = refresh

        observations = [
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] web, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.webView === web, self.store.activeTabID == self.tabID else { return }
                    self.store.canGoBack = web.canGoBack
                }
            },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] web, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.webView === web, self.store.activeTabID == self.tabID else { return }
                    self.store.canGoForward = web.canGoForward
                }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.webView === wv, self.store.activeTabID == self.tabID else { return }
                    self.store.pageLoadingProgress = wv.estimatedProgress
                }
            },
            webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.webView === wv else { return }
                    self.store.didUpdateNavigation(
                        tabID: self.tabID,
                        url: wv.url,
                        title: wv.isLoading ? nil : wv.title,
                        canGoBack: wv.canGoBack,
                        canGoForward: wv.canGoForward
                    )
                }
            },
            webView.observe(\.url, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.webView === wv else { return }
                    self.store.didUpdateNavigation(
                        tabID: self.tabID,
                        url: wv.url,
                        title: nil,
                        canGoBack: wv.canGoBack,
                        canGoForward: wv.canGoForward
                    )
                }
            },
        ]

        Task { @MainActor [weak self, weak webView] in
            guard let self, let webView, self.webView === webView,
                  store.activeTabID == tabID else { return }
            store.canGoBack = webView.canGoBack
            store.canGoForward = webView.canGoForward
            store.pageLoadingProgress = webView.isLoading ? webView.estimatedProgress : 1
            store.isArticleReadable = false
            if !webView.isLoading {
                refreshReadability(in: webView)
            }
        }
    }

    func detach() {
        previewTask?.cancel()
        observations.forEach { $0.invalidate() }
        observations.removeAll()
        guard let webView else { return }
        if disabledWebViewPinch {
            webView.scrollView.pinchGestureRecognizer?.isEnabled = true
            disabledWebViewPinch = false
        }
        if let pinchGesture { webView.removeGestureRecognizer(pinchGesture) }
        pinchGesture = nil
        if let scrollPanGesture { webView.removeGestureRecognizer(scrollPanGesture) }
        scrollPanGesture = nil
        if let refreshControl {
            refreshControl.removeTarget(self, action: #selector(handlePullToRefresh(_:)), for: .valueChanged)
            refreshControl.endRefreshing()
        }
        webView.scrollView.refreshControl = nil
        refreshControl = nil
        if webView.navigationDelegate === self {
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
            webView.scrollView.delegate = nil
            webView.configuration.userContentController.removeScriptMessageHandler(forName: "atlasPicker")
        }
        self.webView = nil
    }

    // MARK: - Pinch to Summarize

    @objc private func handlePagePinch(_ gesture: UIPinchGestureRecognizer) {
        guard !store.hidesBottomToolbar, !store.showsTabOverview,
              let scrollView = webView?.scrollView else { return }
        switch gesture.state {
        case .began:
            canSummarizePinch = store.island.id == nil && !store.isSummarizing && !store.isShowingSummary && scrollView.zoomScale <= scrollView.minimumZoomScale + 0.02
            pinchArmed = false
        case .changed:
            guard canSummarizePinch else { return }
            if gesture.scale < 0.99 {
                // Prevent WKWebView's own pinch gesture from rubber-band zooming the page below 1x
                // (which would reveal grey sidebars around the page during the Island vacuum animation).
                if !disabledWebViewPinch, let wvPinch = scrollView.pinchGestureRecognizer {
                    wvPinch.isEnabled = false
                    disabledWebViewPinch = true
                }
                if scrollView.zoomScale < scrollView.minimumZoomScale {
                    scrollView.setZoomScale(scrollView.minimumZoomScale, animated: false)
                }
                let damped = max(0.80, min(1.0, 1.0 - (1.0 - gesture.scale) * 0.55))
                withAnimation(.interactiveSpring(response: 0.12, dampingFraction: 0.9)) {
                    store.pinchSummarizeScale = damped
                }
            }
            let nowArmed = gesture.scale < 0.80
            if nowArmed && !pinchArmed {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            pinchArmed = nowArmed
        case .ended:
            if disabledWebViewPinch {
                scrollView.pinchGestureRecognizer?.isEnabled = true
                disabledWebViewPinch = false
            }
            let shouldTrigger = canSummarizePinch && pinchArmed
            canSummarizePinch = false
            pinchArmed = false
            if shouldTrigger {
                store.triggerSummarize(fromPinch: true)
            } else if !store.isSummarizing && store.pinchSummarizeScale < 1.0 {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
                    store.pinchSummarizeScale = 1.0
                }
            }
        case .cancelled, .failed:
            if disabledWebViewPinch {
                scrollView.pinchGestureRecognizer?.isEnabled = true
                disabledWebViewPinch = false
            }
            canSummarizePinch = false
            pinchArmed = false
            if !store.isSummarizing && store.pinchSummarizeScale < 1.0 {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
                    store.pinchSummarizeScale = 1.0
                }
            }
        default:
            break
        }
    }

    nonisolated func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    // MARK: - Pull to Refresh

    @objc private func handlePullToRefresh(_ sender: UIRefreshControl) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if store.activeTabID == tabID {
            store.reload()
        } else if let webView {
            webView.reload()
        } else {
            sender.endRefreshing()
        }
    }

    // MARK: - Scroll-Shrinking Toolbar

    // Safari-style interactive scroll tracking: smoothly drives toolbarCollapseProgress (0...1)
    // directly with finger travel during vertical drags, then snaps cleanly on release.
    @objc private func handleScrollPan(_ pan: UIPanGestureRecognizer) {
        guard let webView else { return }
        let translation = pan.translation(in: webView)
        let delta = translation.y - previousPanY
        previousPanY = translation.y

        guard store.pickerMode == .none, store.activeTabID == tabID, !store.showsTabOverview,
              !webView.scrollView.isZooming else {
            scrollTravel = 0
            return
        }

        switch pan.state {
        case .began:
            scrollTravel = 0
        case .changed:
            guard pan.numberOfTouches == 1, abs(translation.y) > abs(translation.x) else { return }
            let sv = webView.scrollView
            let topOffset = -sv.adjustedContentInset.top
            if delta * scrollTravel < 0 { scrollTravel = 0 }
            scrollTravel += delta

            // Small deadzone so micro-taps never jitter the toolbar
            guard abs(scrollTravel) > 4 else { return }

            if delta < 0 {
                // Scrolling down (finger moving up) -> collapse pill (skip top rubber-band overscroll)
                guard sv.contentOffset.y >= topOffset - 1 else { return }
                let next = min(1, store.toolbarCollapseProgress + (-delta / 135))
                store.toolbarCollapseProgress = next
            } else if delta > 0 {
                // Scrolling up (finger moving down) -> expand pill
                let next = max(0, store.toolbarCollapseProgress - (delta / 110))
                store.toolbarCollapseProgress = next
            }
        case .ended, .cancelled, .failed:
            scrollTravel = 0
            let velocityY = pan.velocity(in: webView).y
            let sv = webView.scrollView
            let atTop = sv.contentOffset.y <= -sv.adjustedContentInset.top + 8
            let target: CGFloat
            if atTop {
                target = 0
            } else if velocityY < -550 {
                target = 1
            } else if velocityY > 550 {
                target = 0
            } else {
                target = store.toolbarCollapseProgress >= 0.48 ? 1 : 0
            }
            if abs(store.toolbarCollapseProgress - target) > 0.001 {
                withAnimation(.spring(duration: 0.38, bounce: 0.02)) {
                    store.toolbarCollapseProgress = target
                }
            }
        default:
            break
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.isDecelerating, !scrollView.isDragging,
              store.activeTabID == tabID, !store.showsTabOverview,
              scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top + 2,
              store.toolbarCollapseProgress > 0 else { return }
        withAnimation(.spring(duration: 0.36, bounce: 0.02)) {
            store.toolbarCollapseProgress = 0
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        previewTask?.cancel()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { schedulePreview() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        schedulePreview()
    }

    private func schedulePreview() {
        previewTask?.cancel()
        previewTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard let self, store.activeTabID == tabID, !store.showsTabOverview,
                  let webView, !webView.isLoading, !webView.scrollView.isDragging,
                  !webView.scrollView.isDecelerating else { return }
            await store.captureSnapshot(for: tabID)
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshControl?.endRefreshing()
        store.didUpdateNavigation(
            tabID: tabID,
            url: webView.url,
            title: webView.title,
            canGoBack: webView.canGoBack,
            canGoForward: webView.canGoForward,
            finished: true
        )
        if let tab = store.tabs.first(where: { $0.id == tabID }) {
            store.applyHiddenSelectorsIfNeeded(for: tab, webView: webView)
        }
        refreshReadability(in: webView, allowAutomaticReader: true)
        schedulePreview()
    }

    private func refreshReadability(in webView: WKWebView, allowAutomaticReader: Bool = false) {
        let url = webView.url
        Task {
            let readable = (try? await webView.evaluateJavaScript(
                "document.querySelectorAll('article p, main p, p').length >= 4"
            )) as? Bool
            guard self.webView === webView, store.activeTabID == tabID, webView.url == url else { return }
            store.isArticleReadable = readable ?? false
            if allowAutomaticReader, store.isArticleReadable, store.currentWebsite.reader,
               !store.showsTabOverview, store.activeReaderArticle == nil {
                store.openReaderMode()
            }
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if store.island.tabID == tabID { store.island.clear() }
        store.pageFailures.removeValue(forKey: tabID)
        guard store.activeTabID == tabID else { return }
        store.isArticleReadable = false
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        reportFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        reportFailure(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        refreshControl?.endRefreshing()
        store.pageFailures[tabID] = "The page stopped responding."
    }

    private func reportFailure(_ error: Error) {
        refreshControl?.endRefreshing()
        let failure = error as NSError
        guard !(failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled),
              store.tabs.contains(where: { $0.id == tabID }) else { return }
        store.pageFailures[tabID] = failure.localizedDescription
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        if navigationAction.shouldPerformDownload {
            let decision = OneShotDecision(fallback: WKNavigationActionPolicy.cancel, handler: { decisionHandler($0, preferences) })
            let url = navigationAction.request.url
            store.downloads.requestConfirmation(
                filename: url?.lastPathComponent ?? "",
                url: url,
                expectedBytes: -1,
                mimeType: nil,
                onConfirm: { decision.resolve(.download) },
                onCancel: { decision.resolve(.cancel) }
            )
            return
        }
        if let url = navigationAction.request.url, navigationAction.navigationType == .linkActivated {
            let cleaned = ContentBlockerEngine.shared.stripTrackingParameters(from: url)
            if cleaned != url {
                webView.load(URLRequest(url: cleaned))
                decisionHandler(.cancel, preferences)
                return
            }
        }
        guard navigationAction.targetFrame?.isMainFrame == true,
              let tab = store.tabs.first(where: { $0.id == tabID }) else {
            decisionHandler(.allow, preferences)
            return
        }
        let url = navigationAction.request.url
        Task { @MainActor in
            if store.globalBlockingEnabled {
                _ = await ContentBlockerEngine.shared.compileIfNeeded()
            }
            let options = store.websites.options(for: url, isPrivate: tab.isPrivate)
            preferences.preferredContentMode = options.desktop ? .desktop : .recommended
            WebViewManager.shared.applyContentBlocking(store.globalBlockingEnabled && options.blocking, to: tabID)
            decisionHandler(.allow, preferences)
        }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let tab = store.tabs.first(where: { $0.id == tabID }) else { return }
        webView.pageZoom = store.websites.options(for: webView.url, isPrivate: tab.isPrivate).zoom
    }

    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                 initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        guard let tab = store.tabs.first(where: { $0.id == tabID }) else { return .deny }
        return store.websites.options(for: webView.url, isPrivate: tab.isPrivate).blockCapture ? .deny : .prompt
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) {
        let response = navigationResponse.response
        let isAttachment: Bool = {
            guard let http = response as? HTTPURLResponse,
                  let disposition = http.value(forHTTPHeaderField: "Content-Disposition") else {
                return false
            }
            return disposition.lowercased().contains("attachment")
        }()

        if !navigationResponse.canShowMIMEType || isAttachment {
            let decision = OneShotDecision(fallback: WKNavigationResponsePolicy.cancel, handler: decisionHandler)
            store.downloads.requestConfirmation(
                filename: response.suggestedFilename ?? "",
                url: response.url,
                expectedBytes: response.expectedContentLength,
                mimeType: response.mimeType,
                onConfirm: { decision.resolve(.download) },
                onCancel: { decision.resolve(.cancel) }
            )
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        let isPrivate = store.tabs.first(where: { $0.id == tabID })?.isPrivate ?? store.isViewingPrivate
        store.downloads.attach(download, tabID: tabID, isPrivate: isPrivate)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        let isPrivate = store.tabs.first(where: { $0.id == tabID })?.isPrivate ?? store.isViewingPrivate
        let response = navigationResponse.response
        store.downloads.attach(
            download,
            tabID: tabID,
            isPrivate: isPrivate,
            suggestedFilename: response.suggestedFilename,
            expectedBytes: response.expectedContentLength,
            mimeType: response.mimeType
        )
    }

    // MARK: - WKUIDelegate (Target _blank & Live Link Preview)

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            store.openLinkedTab(url, from: tabID)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
        completionHandler: @escaping @MainActor @Sendable (UIContextMenuConfiguration?) -> Void
    ) {
        guard let linkURL = elementInfo.linkURL else {
            completionHandler(nil)
            return
        }
        let config = UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self, weak webView] _ in
            guard let self else { return nil }
            return UIMenu(children: [
                UIAction(title: "Live Preview", image: UIImage(systemName: "eye")) { _ in
                    Task { @MainActor in
                        self.store.activeLinkPreview = LinkPreviewRequest(
                            url: linkURL,
                            title: linkURL.host ?? linkURL.absoluteString
                        )
                    }
                },
                UIAction(title: "Open in New Tab", image: UIImage(systemName: "plus.square.on.square")) { _ in
                    Task { @MainActor in
                        self.store.openLinkedTab(linkURL, from: self.tabID)
                    }
                },
                UIAction(title: "Download Linked File", image: UIImage(systemName: "arrow.down.circle")) { [weak webView] _ in
                    Task { @MainActor in
                        guard let webView else { return }
                        let isPrivate = self.store.tabs.first(where: { $0.id == self.tabID })?.isPrivate ?? self.store.isViewingPrivate
                        self.store.downloads.startDirectDownload(
                            url: linkURL,
                            in: webView,
                            tabID: self.tabID,
                            isPrivate: isPrivate
                        )
                    }
                },
                UIAction(title: "Copy Link", image: UIImage(systemName: "doc.on.doc")) { _ in
                    Task { @MainActor in
                        UIPasteboard.general.string = linkURL.absoluteString
                        self.store.showToast("Link copied")
                    }
                },
            ])
        }
        completionHandler(config)
    }

    // MARK: - WKScriptMessageHandler (Copy Prompt & Hide Items)

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "atlasPicker", message.frameInfo.isMainFrame,
              store.pickerMode != .none, store.activeTabID == tabID,
              let dict = message.body as? [String: Any] else { return }
        let el = InspectedElement(
            selector: (dict["selector"] as? String) ?? "div",
            breadcrumb: (dict["breadcrumb"] as? [String]) ?? [],
            tagName: (dict["tagName"] as? String) ?? "div",
            textPreview: (dict["textPreview"] as? String) ?? "",
            x: (dict["x"] as? Int) ?? 0,
            y: (dict["y"] as? Int) ?? 0,
            width: (dict["width"] as? Int) ?? 0,
            height: (dict["height"] as? Int) ?? 0,
            viewportWidth: (dict["viewportWidth"] as? Int) ?? 390,
            pageURL: (dict["pageURL"] as? String) ?? ""
        )
        withAnimation(.spring(duration: 0.3, bounce: 0.12)) {
            store.inspectedElement = el
        }
    }
}
