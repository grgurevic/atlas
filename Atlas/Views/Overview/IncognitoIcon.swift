import SwiftUI

/// Crisp anonymous incognito icon (man with fedora hat and glasses)
/// matching classic private browsing iconography at any scale.
struct IncognitoIcon: View {
    var size: CGFloat = 16

    var body: some View {
        IncognitoShape()
            .fill(.primary, style: FillStyle(eoFill: true))
            .frame(width: size * 1.15, height: size)
            .accessibilityHidden(true)
    }
}

struct IncognitoShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        // 1. Fedora Crown (trapezoid with subtle top dent)
        path.move(to: CGPoint(x: w * 0.24, y: h * 0.44))
        path.addLine(to: CGPoint(x: w * 0.31, y: h * 0.14))
        path.addQuadCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.17),
            control: CGPoint(x: w * 0.40, y: h * 0.09)
        )
        path.addQuadCurve(
            to: CGPoint(x: w * 0.69, y: h * 0.14),
            control: CGPoint(x: w * 0.60, y: h * 0.09)
        )
        path.addLine(to: CGPoint(x: w * 0.76, y: h * 0.44))
        path.closeSubpath()

        // 2. Fedora Brim (sleek horizontal pill)
        let brimRect = CGRect(x: w * 0.06, y: h * 0.43, width: w * 0.88, height: h * 0.11)
        path.addRoundedRect(in: brimRect, cornerSize: CGSize(width: h * 0.055, height: h * 0.055))

        // 3. Left Glasses Lens (ring)
        let lensD = min(w * 0.31, h * 0.34)
        let leftOuter = CGRect(x: w * 0.15, y: h * 0.60, width: lensD, height: lensD)
        let stroke = max(1.4, lensD * 0.22)
        path.addEllipse(in: leftOuter)
        path.addEllipse(in: leftOuter.insetBy(dx: stroke, dy: stroke))

        // 4. Right Glasses Lens (ring)
        let rightOuter = CGRect(x: w * 0.85 - lensD, y: h * 0.60, width: lensD, height: lensD)
        path.addEllipse(in: rightOuter)
        path.addEllipse(in: rightOuter.insetBy(dx: stroke, dy: stroke))

        // 5. Glasses Bridge
        let bridgeY = h * 0.60 + lensD * 0.38
        let bridgeRect = CGRect(
            x: leftOuter.maxX - stroke * 0.4,
            y: bridgeY,
            width: (rightOuter.minX - leftOuter.maxX) + stroke * 0.8,
            height: stroke
        )
        path.addRoundedRect(in: bridgeRect, cornerSize: CGSize(width: stroke * 0.5, height: stroke * 0.5))

        return path
    }
}
