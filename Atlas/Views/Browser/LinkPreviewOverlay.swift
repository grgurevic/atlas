import SwiftUI
import WebKit

struct LinkPreviewOverlay: View {
    let request: LinkPreviewRequest
    @Bindable var store: BrowserStore
    @Environment(\.horizontalSizeClass) private var hSizeClass

    var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture {
                    store.activeLinkPreview = nil
                }

            if hSizeClass == .regular {
                // iPad wide layout: live scrollable preview beside floating glass menu (ipad.mp4)
                HStack(alignment: .top, spacing: 18) {
                    LinkPreviewCard(request: request, store: store)
                        .frame(maxWidth: 440, maxHeight: 580)
                    LinkPreviewActions(request: request, store: store)
                        .frame(width: 240)
                }
                .padding(28)
            } else {
                // iPhone layout: stacked live preview + compact menu
                VStack(spacing: 14) {
                    LinkPreviewCard(request: request, store: store)
                        .frame(maxHeight: 460)
                    LinkPreviewActions(request: request, store: store)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 32)
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
}
