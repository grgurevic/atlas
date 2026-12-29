import SwiftUI

/// Non-movable Apple Music-style horizontal capsule progress bar with a 4x4 Bayer
/// ordered-dither fill option (matching Atlas's `DitherBackdropView`) and a Classic solid mode.
struct DownloadProgressBar: View {
    let progress: Double?
    var dithered: Bool = true
    var tint: Color = AtlasColors.control
    var trackColor: Color = .white.opacity(0.24)
    var height: CGFloat = 7.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Classic 4x4 Bayer threshold matrix normalized to 0..<1
    private static let bayer4x4: [[Double]] = [
        [ 0/16.0,  8/16.0,  2/16.0, 10/16.0],
        [12/16.0,  4/16.0, 14/16.0,  6/16.0],
        [ 3/16.0, 11/16.0,  1/16.0,  9/16.0],
        [15/16.0,  7/16.0, 13/16.0,  5/16.0],
    ]

    var body: some View {
        Group {
            if let progress {
                determinateBar(fraction: min(1.0, max(0.0, progress)))
            } else {
                indeterminateBar
            }
        }
        .frame(height: height)
        .clipShape(.capsule)
        .accessibilityValue(progress.map { "\(Int(($0 * 100).rounded()))%" } ?? "In progress")
    }

    @ViewBuilder
    private func determinateBar(fraction: Double) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(trackColor)

            if dithered {
                Canvas { context, size in
                    drawDitheredFill(
                        in: &context,
                        size: size,
                        startX: 0,
                        endX: size.width * fraction,
                        fadeLeading: false,
                        fadeTrailing: fraction > 0.01 && fraction < 0.995
                    )
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: fraction)
            } else {
                GeometryReader { geo in
                    let fillWidth = fraction > 0 ? max(height, geo.size.width * fraction) : 0
                    Capsule()
                        .fill(tint)
                        .frame(width: min(geo.size.width, fillWidth), height: geo.size.height)
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: fraction)
            }
        }
    }

    private var indeterminateBar: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let period = 1.45
            let t = reduceMotion ? 0.5 : (timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period)
            ZStack(alignment: .leading) {
                Capsule().fill(trackColor)

                if dithered {
                    Canvas { context, size in
                        let bandWidth = max(48, size.width * 0.36)
                        let travel = size.width + bandWidth
                        let startX = CGFloat(t) * travel - bandWidth
                        drawDitheredFill(
                            in: &context,
                            size: size,
                            startX: startX,
                            endX: startX + bandWidth,
                            fadeLeading: true,
                            fadeTrailing: true
                        )
                    }
                } else {
                    GeometryReader { geo in
                        let bandWidth = max(44, geo.size.width * 0.34)
                        let travel = geo.size.width + bandWidth
                        Capsule()
                            .fill(tint)
                            .frame(width: bandWidth, height: geo.size.height)
                            .offset(x: CGFloat(t) * travel - bandWidth)
                    }
                }
            }
        }
    }

    private func drawDitheredFill(
        in context: inout GraphicsContext,
        size: CGSize,
        startX: CGFloat,
        endX: CGFloat,
        fadeLeading: Bool,
        fadeTrailing: Bool
    ) {
        let cell: CGFloat = 2.0
        let cols = Int(ceil(size.width / cell))
        let rows = Int(ceil(size.height / cell))
        let feather: CGFloat = min(30, max(14, size.width * 0.14))

        var path = Path()
        for row in 0..<rows {
            let bRow = row & 3
            let y = CGFloat(row) * cell
            for col in 0..<cols {
                let x = CGFloat(col) * cell
                if x + cell < startX || x > endX + (fadeTrailing ? feather : 0) {
                    continue
                }

                var density = 0.92
                if fadeLeading && x < startX + feather {
                    let u = max(0, min(1, (x - startX) / feather))
                    density = min(density, Double(u) * 0.92)
                }
                if fadeTrailing && x > endX - feather * 0.35 {
                    let fadeStart = endX - feather * 0.35
                    let fadeSpan = feather * 1.35
                    let u = 1.0 - max(0, min(1, (x - fadeStart) / fadeSpan))
                    density = min(density, Double(u) * 0.92)
                }

                if density > Self.bayer4x4[bRow][col & 3] {
                    path.addRect(CGRect(x: x, y: y, width: cell * 0.86, height: cell * 0.86))
                }
            }
        }
        context.fill(path, with: .color(tint))
    }
}
