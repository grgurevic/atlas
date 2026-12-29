import SwiftUI

struct TabCardActions: View {
    let tab: BrowserTab
    let store: BrowserStore

    var body: some View {
        if !tab.isPrivate {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: tab.isPinned ? "pin.slash" : "pin") {
                withAnimation(.snappy) { store.togglePinTab(tab.id) }
            }
        }
        Button("Duplicate Tab", systemImage: "plus.square.on.square") {
            store.duplicateTab(tab)
        }
        Button("Copy Link", systemImage: "doc.on.doc") {
            UIPasteboard.general.string = tab.urlString
            store.showToast("Link copied")
        }
        if store.useSpaces && !tab.isPrivate {
            Menu("Move to Space") {
                ForEach(store.spaces) { space in
                    Button(space.name) {
                        if let idx = store.tabs.firstIndex(where: { $0.id == tab.id }) {
                            store.tabs[idx].spaceID = space.id
                            store.saveState()
                        }
                    }
                }
            }
        }
        Divider()
        if store.visibleTabs.contains(where: { $0.id != tab.id && (!$0.isPinned || $0.isPrivate) }) {
            DestructiveMenuAction("Close Other Tabs", systemImage: "rectangle.stack.badge.minus") {
                withAnimation(.snappy) { store.closeOtherTabs(keeping: tab) }
            }
        }
        DestructiveMenuAction("Close Tab", systemImage: "xmark") {
            withAnimation(.spring(duration: 0.32, bounce: 0.16)) {
                store.closeTab(tab)
            }
        }
    }
}
