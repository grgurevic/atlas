import SwiftUI

/// Keeps the spatial blur from UIKit's backdrop and discards material color treatments.
struct PureBackdropBlur: UIViewRepresentable {
    let radius: CGFloat

    func makeUIView(context: Context) -> BlurView {
        BlurView(radius: radius)
    }

    func updateUIView(_ uiView: BlurView, context: Context) {
        uiView.radius = radius
        uiView.setNeedsLayout()
    }

    final class BlurView: UIVisualEffectView {
        var radius: CGFloat

        init(radius: CGFloat) {
            self.radius = radius
            super.init(effect: UIBlurEffect(style: .systemUltraThinMaterial))
            backgroundColor = .clear
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            keepGaussianBlur()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            keepGaussianBlur()
        }

        private func keepGaussianBlur() {
            // UIKit owns this hierarchy. Hide the material if its blur filter can't
            // be isolated on this OS, so the fallback never introduces a tint.
            for view in subviews where view !== contentView {
                let gaussian = view.layer.filters?.first { filter in
                    guard let filter = filter as? NSObject,
                          filter.responds(to: NSSelectorFromString("type")) else { return false }
                    return filter.value(forKey: "type") as? String == "gaussianBlur"
                } as? NSObject

                guard let gaussian else {
                    view.isHidden = true
                    continue
                }
                apply(gaussian, to: view)
            }
        }

        private func apply(_ filter: NSObject, to view: UIView) {
            view.backgroundColor = .clear
            view.layer.backgroundFilters = nil
            view.layer.compositingFilter = nil
            filter.setValue(radius, forKey: "inputRadius")
            filter.setValue(true, forKey: "inputNormalizeEdges")
            view.layer.filters = [filter]
            view.isHidden = false
        }
    }
}

/// Smooth cubic ease-in-out gradient from solid black over the hardware cutout to clear Liquid Glass.
struct IslandTopBlackFade<S: Shape>: View {
    let cap: CGFloat
    let fadeHeight: CGFloat
    let opaque: Bool
    let shape: S

    var body: some View {
        GeometryReader { panel in
            let h = max(1, panel.size.height)
            let stop = min(1, cap / h)
            let fadeStart = max(stop, min(0.95, 1 - fadeHeight / h))
            let steps = 10
            let easedStops: [Gradient.Stop] = [.init(color: .black, location: 0)]
                + (0...steps).map { i in
                    let t = Double(i) / Double(steps)
                    // Smoothstep cubic ease-in-out: 3t^2 - 2t^3
                    let eased = t * t * (3 - 2 * t)
                    let alpha = max(0, 1 - eased)
                    let span = max(0.001, 1 - stop)
                    let ratio = fadeStart > stop ? (fadeStart - stop) / span : 0
                    let location = stop + span * (ratio * (t * 0.35) + t * (1 - ratio * 0.35))
                    return .init(color: .black.opacity(alpha), location: location)
                }
            LinearGradient(stops: easedStops, startPoint: .top, endPoint: .bottom)
                .overlay {
                    Color.black.opacity(opaque ? 1 : 0)
                }
                .clipShape(shape)
        }
    }
}

/// Colorless progressive blur halo surrounding the Island (interior punched out, zero gray tint).
struct IslandFeatherHalo: View {
    let width: CGFloat
    let height: CGFloat
    let radius: CGFloat

    var body: some View {
        let halo: CGFloat = 30
        let pad: CGFloat = 60
        PureBackdropBlur(radius: 12)
            .frame(width: width + pad * 2, height: height + pad * 2)
            .mask {
                ZStack {
                    RoundedRectangle(cornerRadius: radius + halo * 0.5, style: .continuous)
                        .fill(.black)
                        .frame(width: width + halo * 1.45, height: height + halo * 1.45)
                        .blur(radius: 16)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(.black)
                        .frame(width: max(1, width - 2), height: max(1, height - 2))
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            }
    }
}
