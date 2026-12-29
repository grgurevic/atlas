import SwiftUI
import WebKit

struct LivePreviewWebView: UIViewRepresentable {
    let url: URL
    let dataStore: WKWebsiteDataStore

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        let wv = WKWebView(frame: .zero, configuration: configuration)
        wv.load(URLRequest(url: url))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
