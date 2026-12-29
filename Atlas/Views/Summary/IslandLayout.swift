import SwiftUI

/// The expanded processing pill, full summary panel, hardware shield, and flight screenshot
/// all share coordinates relative to the safe area's origin.
struct IslandLayout {
    let screen: CGRect
    let expandedPill: CGRect
    let hardwareRect: CGRect
    let panelTopY: CGFloat
    let panelWidth: CGFloat
    let panelRadius: CGFloat
    let hardwareBottomInPanel: CGFloat
    let topTextInset: CGFloat
    let contentPadding: CGFloat
    let maxHeight: CGFloat
    let glassFadeHeight: CGFloat
    let hasHardwareCutout: Bool
    let hasNotch: Bool
    let notchHeight: CGFloat
    let displayCornerRadius: CGFloat

    @MainActor
    init(_ window: GeometryProxy, debug: DebugSettings) {
        let edges = window.safeAreaInsets
        let width = window.size.width + edges.leading + edges.trailing
        let height = window.size.height + edges.top + edges.bottom
        let screen = CGRect(x: -edges.leading, y: -edges.top, width: width, height: height)
        self.screen = screen

        let margin = CGFloat(debug.islandOuterMargin)
        let portraitPhone = height > width && width < 600
        hasHardwareCutout = portraitPhone && edges.top >= 54
        hasNotch = portraitPhone && edges.top >= 44 && edges.top < 54
        notchHeight = hasNotch ? 32 : 0

        // Physical Dynamic Island cutout: 126x37.5pt at y=11pt (14 Pro–15 Pro Max / 16) or y=14pt (16 Pro / Pro Max, safeAreaTop >= 62)
        let hwHeight = CGFloat(debug.islandHardwareHeight)
        let defaultTopY: CGFloat = edges.top >= 62 ? 14.0 : 11.0
        let calibratedTopY = debug.islandHardwareTopY == 11.0 ? defaultTopY : CGFloat(debug.islandHardwareTopY)
        let hwTopY: CGFloat = hasHardwareCutout ? calibratedTopY : (edges.top + margin)
        let hwWidth = CGFloat(debug.islandHardwareWidth)
        hardwareRect = CGRect(
            x: screen.midX - hwWidth / 2,
            y: screen.minY + hwTopY,
            width: hwWidth,
            height: hwHeight
        )

        // Derive the panel from one inset rectangle so all three edges share a margin.
        let top = portraitPhone ? min(margin, hwTopY) : edges.top + margin
        let side = portraitPhone ? top : margin + max(edges.leading, edges.trailing)
        let panel = screen.insetBy(dx: side, dy: top)
        panelTopY = panel.minY
        panelWidth = max(1, min(560, panel.width))

        // Full-width expanded Dynamic Island processing pill (96pt -> y=48 center clears 39pt hardware cleanly)
        let pillHeight: CGFloat = 96
        expandedPill = CGRect(
            x: screen.midX - panelWidth / 2,
            y: panelTopY,
            width: panelWidth,
            height: pillHeight
        )

        // Full-screen height with matching outer margin at the bottom
        maxHeight = max(pillHeight + 60, height - top - margin)

        // Exact bottom of the physical Dynamic Island hardware inside the panel
        hardwareBottomInPanel = hasHardwareCutout ? (hwTopY - top + hwHeight) : 0
        contentPadding = CGFloat(debug.islandContentPadding)
        topTextInset = hasHardwareCutout
            ? hwHeight + CGFloat(debug.islandTopTextGap)
            : contentPadding
        glassFadeHeight = CGFloat(debug.islandGlassFadeHeight)

        if #available(iOS 27, *),
           let radii = window.concentricCornerRadii(in: screen),
           max(radii.topLeading, radii.topTrailing) > 0 {
            displayCornerRadius = max(radii.topLeading, radii.topTrailing)
        } else {
            displayCornerRadius = portraitPhone ? 55 : 38
        }

        if debug.islandCornerRadius > 0 {
            panelRadius = CGFloat(debug.islandCornerRadius)
        } else {
            let panelTop = CGRect(x: screen.midX - panelWidth / 2, y: panelTopY, width: panelWidth, height: maxHeight)
            if #available(iOS 27, *),
               let radii = window.concentricCornerRadii(in: panelTop),
               max(radii.topLeading, radii.topTrailing) > 0 {
                panelRadius = max(radii.topLeading, radii.topTrailing)
            } else {
                panelRadius = max(12, displayCornerRadius - margin)
            }
        }
    }
}
