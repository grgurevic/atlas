import SwiftUI

struct LinkPreviewCard: View {
    let request: LinkPreviewRequest
    let store: BrowserStore

    var body: some View {
        LivePreviewWebView(url: request.url, dataStore: store.previewDataStore)
            .id(request.id)
            .clipShape(.rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
    }
}
