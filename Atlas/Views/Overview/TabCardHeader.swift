import SwiftUI

struct TabCardHeader: View {
    let tab: BrowserTab
    let store: BrowserStore

    var body: some View {
        HStack(spacing: 6) {
            if tab.isPrivate {
                IncognitoIcon(size: 13)
                    .opacity(0.75)
            } else {
                FaviconView(url: tab.faviconURL, size: 15)
            }
            Text(tab.isPrivate ? "Private tab" : tab.displayTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if !store.isSelectingTabs {
                Button("Close Tab", systemImage: "xmark") {
                    withAnimation(.spring(duration: 0.22, bounce: 0.06)) {
                        store.closeTab(tab)
                    }
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .background { Circle().fill(Color.primary.opacity(0.07)).frame(width: 24, height: 24) }
                .frame(width: 36, height: 36)
                .contentShape(.rect)
                .buttonStyle(IconHitStyle(size: 36))
            } else {
                Color.clear.frame(width: 36, height: 36)
            }
        }
        .padding(.horizontal, 2)
    }
}
