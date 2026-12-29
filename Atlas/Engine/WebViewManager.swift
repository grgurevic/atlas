import Foundation
import WebKit
import UIKit

@MainActor
final class WebViewManager {
    static let shared = WebViewManager()

    private var webViews: [UUID: WKWebView] = [:]
    private var spaceDataStores: [UUID: WKWebsiteDataStore] = [:]
    private var privateDataStore: WKWebsiteDataStore = .nonPersistent()

    private init() {}

    func dataStore(for tab: BrowserTab, space: BrowserSpace?) -> WKWebsiteDataStore {
        if tab.isPrivate {
            return privateDataStore
        }
        if let space, space.separateSignIns {
            if let existing = spaceDataStores[space.id] {
                return existing
            }
            let store = WKWebsiteDataStore(forIdentifier: space.id)
            spaceDataStores[space.id] = store
            return store
        }
        return .default()
    }

    func webView(for tab: BrowserTab, space: BrowserSpace?, coordinator: WebViewCoordinator) -> WKWebView {
        if let existing = webViews[tab.id] {
            coordinator.attach(to: existing)
            return existing
        }

        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore(for: tab, space: space)
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        #if DEBUG
        webView.isInspectable = true
        #endif
        webView.isFindInteractionEnabled = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.topEdgeEffect.style = .soft
        webView.scrollView.topEdgeEffect.isHidden = false
        webView.scrollView.bottomEdgeEffect.isHidden = true
        webView.underPageBackgroundColor = nil
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.isOpaque = false

        coordinator.attach(to: webView)
        if let url = tab.url {
            webView.load(URLRequest(url: url))
        }

        webViews[tab.id] = webView
        return webView
    }

    func existingWebView(for tabID: UUID) -> WKWebView? {
        webViews[tabID]
    }

    func removeWebView(for tabID: UUID) {
        if let wv = webViews.removeValue(forKey: tabID) {
            wv.stopLoading()
            wv.navigationDelegate = nil
            wv.uiDelegate = nil
        }
    }

    func resetPrivateDataStore() {
        privateDataStore = .nonPersistent()
    }

    func applyContentBlocking(_ enabled: Bool, to tabID: UUID) {
        guard let wv = webViews[tabID] else { return }
        wv.configuration.userContentController.removeAllContentRuleLists()
        if enabled, let ruleList = ContentBlockerEngine.shared.ruleList {
            wv.configuration.userContentController.add(ruleList)
        }
    }

    func captureSnapshot(for tabID: UUID) async -> UIImage? {
        guard let wv = webViews[tabID], wv.bounds.width > 10, wv.bounds.height > 10 else {
            return nil
        }
        let config = WKSnapshotConfiguration()
        config.afterScreenUpdates = true
        config.snapshotWidth = NSNumber(value: Double(min(wv.bounds.width, 390)))
        guard let image = try? await wv.takeSnapshot(configuration: config) else { return nil }
        if let container = wv.superview as? WebPageContainer {
            container.matchTopEdge(of: wv, snapshot: image)
        }
        return image
    }

    // MARK: - Page Scripts (Summarize, Reader, Copy Prompt, Hide Items, Console)

    static let extractArticleJS = """
    (() => {
      const isVisible = (el) => {
        if (!el) return false;
        let cur = el;
        while (cur && cur.nodeType === 1) {
          const tag = cur.tagName;
          if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT' || tag === 'TEMPLATE') return false;
          if (cur.hasAttribute('hidden') || cur.getAttribute('aria-hidden') === 'true') return false;
          if (tag === 'DIALOG' && !cur.hasAttribute('open')) return false;
          const role = (cur.getAttribute('role') || '').toLowerCase();
          if (role === 'dialog' || role === 'alertdialog') return false;
          const style = window.getComputedStyle(cur);
          if (style.display === 'none' || style.visibility === 'hidden' || parseFloat(style.opacity) === 0) return false;
          cur = cur.parentElement;
        }
        const rect = el.getBoundingClientRect();
        return rect.width > 1 && rect.height > 1;
      };

      const title = (document.title || '').trim();
      const metaDesc = (
        document.querySelector('meta[name="description"]')?.content ||
        document.querySelector('meta[property="og:description"]')?.content ||
        ''
      ).trim();

      const headings = Array.from(document.querySelectorAll('h1, h2, h3'))
        .filter(isVisible)
        .map(h => (h.innerText || '').replace(/\\s+/g, ' ').trim())
        .filter(t => t.length > 2 && t.length < 100)
        .slice(0, 8);

      const root = document.querySelector('article, main, [role="main"]') || document.body;
      const blocks = Array.from(root.querySelectorAll('h1, h2, h3, p, li, blockquote'))
        .filter(isVisible)
        .map(el => (el.innerText || '').replace(/\\s+/g, ' ').trim())
        .filter(t => t.length > 20);

      let paragraphs = blocks.filter(t => t.length > 30);
      let combined = [];
      if (metaDesc && !blocks.some(b => b.includes(metaDesc))) {
        combined.push(metaDesc);
      }
      if (blocks.length >= 2) {
        combined.push(...blocks);
      } else {
        // Fallback for SPAs/landing pages whose copy lives in divs/spans
        const fallback = Array.from(document.body.querySelectorAll('h1, h2, h3, p, section, div'))
          .filter(el => el.children.length <= 3 && isVisible(el))
          .map(el => (el.innerText || '').replace(/\\s+/g, ' ').trim())
          .filter(t => t.length > 15 && t.length < 600);
        const seen = new Set();
        for (const t of fallback) {
          if (!seen.has(t)) {
            seen.add(t);
            combined.push(t);
          }
        }
      }

      const rawText = combined.join('\\n\\n');
      const bylineEl = document.querySelector('[rel="author"], .byline, [class*="author"]');
      const byline = bylineEl && isVisible(bylineEl) ? (bylineEl.innerText || '').trim().slice(0, 80) : '';
      return JSON.stringify({
        title,
        byline,
        headings,
        paragraphs: paragraphs.slice(0, 60),
        rawText: rawText.slice(0, 20000)
      });
    })();
    """

    static func scrollToPassageJS(anchor: String) -> String {
        let escaped = anchor
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        return """
        (() => {
          const needle = "\(escaped)".toLowerCase();
          if (!needle) return false;
          const nodes = document.querySelectorAll('p, li, h1, h2, h3, h4, blockquote, div');
          for (const el of nodes) {
            if (el.children.length > 4) continue;
            const text = (el.innerText || '').toLowerCase();
            if (text.includes(needle)) {
              el.scrollIntoView({ behavior: 'smooth', block: 'center' });
              const prevBg = el.style.backgroundColor;
              const prevTrans = el.style.transition;
              el.style.transition = 'background-color 0.35s ease';
              el.style.backgroundColor = 'rgba(107, 124, 245, 0.25)';
              setTimeout(() => {
                el.style.backgroundColor = prevBg;
                setTimeout(() => { el.style.transition = prevTrans; }, 400);
              }, 1600);
              return true;
            }
          }
          return false;
        })();
        """
    }

    static func startElementPickerJS(mode: String) -> String {
        """
        (() => {
          if (window.__atlasPickerCleanup) window.__atlasPickerCleanup();
          const box = document.createElement('div');
          box.id = '__atlas_picker_box';
          box.style.cssText = 'position:fixed;pointer-events:none;z-index:2147483647;border:2px solid #2F6BFF;background:rgba(47,107,255,0.12);border-radius:6px;transition:all 80ms ease;display:none;';
          document.documentElement.appendChild(box);

          function shortSelector(el) {
            if (!el || el.nodeType !== 1) return '';
            let s = el.tagName.toLowerCase();
            if (el.id) s += '#' + el.id;
            else if (el.classList && el.classList.length) {
              const cls = Array.from(el.classList).filter(c => !c.startsWith('__atlas')).slice(0, 2);
              if (cls.length) s += '.' + cls.join('.');
            }
            return s;
          }

          function breadcrumb(el) {
            const parts = [];
            let cur = el;
            while (cur && cur.nodeType === 1 && parts.length < 4) {
              parts.unshift(shortSelector(cur));
              cur = cur.parentElement;
            }
            return parts;
          }

          function inspect(el) {
            if (!el || el === box || el === document.documentElement || el === document.body) return;
            const r = el.getBoundingClientRect();
            box.style.display = 'block';
            box.style.left = r.left + 'px';
            box.style.top = r.top + 'px';
            box.style.width = r.width + 'px';
            box.style.height = r.height + 'px';
            const payload = {
              mode: '\(mode)',
              selector: shortSelector(el),
              breadcrumb: breadcrumb(el),
              tagName: el.tagName.toLowerCase(),
              textPreview: (el.innerText || el.getAttribute('aria-label') || '').trim().replace(/\\s+/g, ' ').slice(0, 60),
              x: Math.round(r.left),
              y: Math.round(r.top),
              width: Math.round(r.width),
              height: Math.round(r.height),
              viewportWidth: Math.round(window.innerWidth),
              pageURL: window.location.href
            };
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.atlasPicker) {
              window.webkit.messageHandlers.atlasPicker.postMessage(payload);
            }
          }

          function onTap(e) {
            e.preventDefault();
            e.stopPropagation();
            const t = document.elementFromPoint(e.clientX, e.clientY);
            inspect(t);
          }

          function onTouchMove(e) {
            if (!e.touches || !e.touches.length) return;
            e.preventDefault();
            const touch = e.touches[0];
            const t = document.elementFromPoint(touch.clientX, touch.clientY);
            inspect(t);
          }

          document.addEventListener('click', onTap, true);
          document.addEventListener('touchmove', onTouchMove, { capture: true, passive: false });

          window.__atlasPickerCleanup = () => {
            document.removeEventListener('click', onTap, true);
            document.removeEventListener('touchmove', onTouchMove, true);
            box.remove();
            delete window.__atlasPickerCleanup;
          };
        })();
        """
    }

    static let stopElementPickerJS = """
    (() => { if (window.__atlasPickerCleanup) window.__atlasPickerCleanup(); })();
    """

    static func hideSelectorsJS(_ selectors: [String]) -> String {
        let joined = selectors.joined(separator: ", ")
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return """
        (() => {
          let style = document.getElementById('__atlas_hidden_items');
          if (!style) {
            style = document.createElement('style');
            style.id = '__atlas_hidden_items';
            document.head.appendChild(style);
          }
          style.textContent = "\(joined) { display: none !important; }";
        })();
        """
    }
}
