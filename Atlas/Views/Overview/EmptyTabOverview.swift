import SwiftUI

struct EmptyTabOverview: View {
    let store: BrowserStore

    var body: some View {
        ContentUnavailableView {
            VStack(spacing: 12) {
                if store.isViewingPrivate {
                    IncognitoIcon(size: 38)
                        .opacity(0.65)
                } else {
                    Image(systemName: store.tabSegment == .pinned ? "pin" : "square.on.square")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.title3.weight(.semibold))
            }
        } description: {
            Text(instructions)
        }
    }

    private var title: String {
        switch store.tabSegment {
        case .regular: "No Open Tabs"
        case .pinned: "No Pinned Tabs"
        case .privateTabs: "No Private Tabs"
        }
    }

    private var instructions: String {
        switch store.tabSegment {
        case .regular: "Tap + below to browse a page."
        case .pinned: "Touch and hold a tab, then choose Pin Tab."
        case .privateTabs: "Tap + below to open a private tab."
        }
    }
}
