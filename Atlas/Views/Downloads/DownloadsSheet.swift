import SwiftUI

struct DownloadsSheet: View {
    @Bindable var store: BrowserStore

    var body: some View {
        NavigationStack {
            DownloadsListView(store: store)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", systemImage: "checkmark") {
                            store.isShowingDownloads = false
                        }
                        .labelStyle(.iconOnly)
                        .tint(AtlasColors.control)
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}
