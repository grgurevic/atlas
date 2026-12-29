import SwiftUI

/// Size the interactive label itself, including the space surrounding the symbol.
struct IconHitStyle: ButtonStyle {
    var size: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size, height: size)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}
