import SwiftUI
import WebKit

struct NavigationHistoryMenu: View {
    let store: BrowserStore

    var body: some View {
        if let web = store.currentWebView {
            Section("Forward") { entries(web.backForwardList.forwardList, in: web) }
            Section("Back") { entries(Array(web.backForwardList.backList.reversed()), in: web) }
        }
    }

    private func entries(_ items: [WKBackForwardListItem], in web: WKWebView) -> some View {
        ForEach(items, id: \.self) { item in
            Button(item.title ?? item.url.host ?? item.url.absoluteString) { web.go(to: item) }
        }
    }
}
