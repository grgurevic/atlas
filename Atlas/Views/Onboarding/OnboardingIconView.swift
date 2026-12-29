import IconKit
import SwiftUI

/// Renders Atlas's `.icon` composer document directly via IconKit with Liquid Glass
/// highlights and an optional gentle ambient light sweep.
struct OnboardingIconView: View {
    let size: CGFloat
    var appearance: Appearance = .light
    var animateLight: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lightSweep = false

    private static let iconURL: URL? = Bundle.main.url(
        forResource: "Atlas",
        withExtension: "icon",
        subdirectory: "Icons"
    )

    var body: some View {
        Group {
            if let url = Self.iconURL {
                IconView(
                    url,
                    appearance: appearance,
                    tint: appearance == .tintedLight || appearance == .tintedDark ? AtlasColors.confirmation.opacity(0.65) : nil,
                    light: (animateLight && !reduceMotion && lightSweep) ? .degrees(24) : .degrees(-16),
                    on: appearance == .clearLight || appearance == .clearDark || appearance == .tintedLight || appearance == .tintedDark ? .glass : .plate
                )
                .frame(width: size, height: size)
                .animation(
                    animateLight && !reduceMotion
                        ? .easeInOut(duration: 3.4).repeatForever(autoreverses: true)
                        : nil,
                    value: lightSweep
                )
                .onAppear {
                    guard animateLight && !reduceMotion else { return }
                    lightSweep = true
                }
            } else {
                fallbackIcon
            }
        }
        .shadow(color: Color.black.opacity(0.28), radius: size * 0.16, y: size * 0.08)
        .accessibilityLabel("Atlas App Icon")
    }

    private var fallbackIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(AtlasColors.confirmation.gradient)
            AtlasLogoShape()
                .fill(Color.white)
                .frame(width: size * 0.56, height: size * 0.56)
                .offset(y: size * 0.03)
        }
        .frame(width: size, height: size)
    }
}
