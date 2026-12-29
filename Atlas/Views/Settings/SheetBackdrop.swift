import SwiftUI

extension View {
    func sheetBackdrop(_ settings: DebugSettings) -> some View {
        scrollContentBackground(settings.ditherSheets ? .hidden : .automatic)
            .background {
                if settings.ditherSheets {
                    DitherBackdropView(tint: Color.primary.opacity(0.42), intensity: 0.72,
                                       startYFraction: 0.44, cellSize: 5)
                        .allowsHitTesting(false)
                }
            }
    }
}
