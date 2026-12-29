import SwiftUI

/// Atlas primary triangle mark from favicon.svg (downward-pointing equilateral triangle).
struct AtlasLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // Matches favicon.svg: M1024,76.35 L512.5,949.5 L0.5,75.5 Z
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.074))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.074))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.927))
        path.closeSubpath()
        return path
    }
}
