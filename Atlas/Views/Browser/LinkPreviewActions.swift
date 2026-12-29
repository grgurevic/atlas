import SwiftUI

struct LinkPreviewActions: View {
    let request: LinkPreviewRequest
    let store: BrowserStore

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            menuRow("Hide Preview", icon: "eye.slash") {
                store.activeLinkPreview = nil
            }
            Divider().padding(.vertical, 4)
            menuRow("Open in New Tab", icon: "plus.square.on.square") {
                store.openURLOrQuery(request.url.absoluteString, inNewTab: true)
                store.activeLinkPreview = nil
            }
            menuRow("Open in Background", icon: "square.stack") {
                let tab = BrowserTab(
                    id: UUID(),
                    spaceID: store.activeSpaceID,
                    urlString: request.url.absoluteString,
                    title: request.title,
                    isPrivate: store.isViewingPrivate,
                    isPinned: false,
                    isArchived: false,
                    lastAccessed: Date(),
                    blockingEnabled: true
                )
                store.tabs.append(tab)
                store.saveState()
                store.showToast("Opened in background")
                store.activeLinkPreview = nil
            }
            menuRow("Copy Link", icon: "doc.on.doc") {
                UIPasteboard.general.string = request.url.absoluteString
                store.showToast("Link copied")
                store.activeLinkPreview = nil
            }
            menuRow("Save to Bookmarks", icon: "bookmark") {
                store.bookmarks.insert(
                    BookmarkItem(
                        id: UUID(),
                        urlString: request.url.absoluteString,
                        title: request.title,
                        folder: store.activeSpace.name,
                        createdAt: Date()
                    ),
                    at: 0
                )
                store.saveState()
                store.showToast("Saved to Bookmarks")
                store.activeLinkPreview = nil
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(.systemBackground).opacity(0.86))
        )
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
    }

    private func menuRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                Spacer()
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
