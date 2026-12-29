import SwiftUI

/// The live viewport and its frozen copy share the same screen-relative crop.
struct IslandCaptureFrame: ViewModifier {
    let size: CGSize
    let scale: CGFloat

    func body(content: Content) -> some View {
        let inset = min(size.width, size.height) * (1 - scale) / 2
        let width = size.width - 2 * inset
        let height = size.height - 2 * inset
        content
            .frame(width: size.width, height: size.height)
            .scaleEffect(max(width / max(1, size.width), height / max(1, size.height)))
            .frame(width: width, height: height)
            .clipShape(.rect(corners: .concentric))
            .padding(inset)
    }
}
