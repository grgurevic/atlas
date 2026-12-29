import SwiftUI

struct TabCardSurface: View {
    let tab: BrowserTab
    let cornerRadius: CGFloat
    let store: BrowserStore

    var body: some View {
        let isActive = (tab.id == store.activeTabID)
        ZStack {
            if tab.isPrivate {
                ZStack {
                    Color(.secondarySystemGroupedBackground)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    PrivateTabCurtain(isActive: isActive)
                }
            } else if let snapshot = store.snapshots[tab.id] {
                Color(.secondarySystemGroupedBackground)
                    .overlay {
                        GeometryReader { geometry in
                            Image(uiImage: snapshot)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        }
                    }
            } else {
                ZStack(alignment: .topLeading) {
                    Color(.systemBackground)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            FaviconView(url: tab.faviconURL, size: 18)
                            Text(tab.displayHost)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Text(tab.displayTitle)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(3)
                        Spacer()
                        Capsule()
                            .fill(Color.primary.opacity(0.10))
                            .frame(width: 72, height: 6)
                    }
                    .padding(14)
                }
            }
        }
        .contentShape(.rect)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .shadow(color: .black.opacity(0.10), radius: 12, y: 6)
    }
}
