import SwiftUI

struct PrivateTabCurtain: View {
    let isActive: Bool

    var body: some View {
        IncognitoIcon(size: 32)
            .opacity(isActive ? 0.9 : 0.65)
            .accessibilityHidden(true)
    }
}
