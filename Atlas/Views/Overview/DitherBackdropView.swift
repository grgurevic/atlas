import SwiftUI

/// Procedural Bayer 4x4 ordered-dither halftone backdrop matching The Browser iOS's
/// signature Space-tinted dot matrix in the Tab Overview and Summarize transition.
struct DitherBackdropView: View {
    let tint: Color
    var intensity: Double = 1.0
    var startYFraction: Double = 0.42
    var cellSize: CGFloat = 5.5
    var dotsOnly = false

    // Classic 4x4 Bayer threshold matrix normalized to 0..<1
    private static let bayer4x4: [[Double]] = [
        [ 0/16.0,  8/16.0,  2/16.0, 10/16.0],
        [12/16.0,  4/16.0, 14/16.0,  6/16.0],
        [ 3/16.0, 11/16.0,  1/16.0,  9/16.0],
        [15/16.0,  7/16.0, 13/16.0,  5/16.0],
    ]

    var body: some View {
        ZStack {
            if !dotsOnly {
                Color(.systemGroupedBackground)
                    .overlay(tint.opacity(0.055 * intensity))
            }

            Canvas { context, size in
                let cols = Int(ceil(size.width / cellSize))
                let rows = Int(ceil(size.height / cellSize))
                let startRow = Int(floor(Double(rows) * startYFraction))

                var path = Path()
                for row in max(0, startRow)..<rows {
                    let yNorm = (Double(row) / Double(max(rows, 1)) - startYFraction) / max(0.01, 1.0 - startYFraction)
                    // Smooth ease-in density toward the bottom toolbar
                    let density = pow(min(max(yNorm, 0), 1), 1.45) * 0.68 * intensity
                    let bRow = row & 3
                    let y = CGFloat(row) * cellSize

                    for col in 0..<cols {
                        let threshold = Self.bayer4x4[bRow][col & 3]
                        if density > threshold {
                            let x = CGFloat(col) * cellSize
                            let dot = cellSize * 0.72
                            path.addRect(CGRect(x: x, y: y, width: dot, height: dot))
                        }
                    }
                }
                context.fill(path, with: .color(tint.opacity(0.32 * intensity)))
            }
        }
        .ignoresSafeArea(edges: dotsOnly ? [] : .all)
    }
}
