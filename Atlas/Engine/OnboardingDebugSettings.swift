import IconKit
import SwiftUI

enum OnboardingIconAppearanceOption: String, CaseIterable, Identifiable {
    case light = "Default"
    case dark = "Dark"
    case clearLight = "Clear Light"
    case clearDark = "Clear Dark"
    case tintedLight = "Tinted Light"
    case tintedDark = "Tinted Dark"

    var id: String { rawValue }

    var iconKitAppearance: Appearance {
        switch self {
        case .light: .light
        case .dark: .dark
        case .clearLight: .clearLight
        case .clearDark: .clearDark
        case .tintedLight: .tintedLight
        case .tintedDark: .tintedDark
        }
    }
}

enum OnboardingButtonStyleOption: String, CaseIterable, Identifiable {
    case glassProminent = "Prominent Glass"
    case glass = "Regular Glass"

    var id: String { rawValue }
}

/// Tunable parameters for the onboarding dither shader, IconKit icon, motion, and Liquid Glass CTA.
@MainActor
@Observable
final class OnboardingDebugSettings {
    private enum Key {
        static let cellSize = "atlas.onboarding.cellSize"
        static let speed = "atlas.onboarding.speed"
        static let intensity = "atlas.onboarding.intensity"
        static let veilHeight = "atlas.onboarding.veilHeightV2"
        static let lowerVignette = "atlas.onboarding.lowerVignette"
        static let iconAppearance = "atlas.onboarding.iconAppearance"
        static let heroIconSize = "atlas.onboarding.heroIconSizeV2"
        static let dockedIconScale = "atlas.onboarding.dockedIconScaleV2"
        static let animateIconLight = "atlas.onboarding.animateIconLight"
        static let splashHold = "atlas.onboarding.splashHold"
        static let ctaDelay = "atlas.onboarding.ctaDelay"
        static let springDuration = "atlas.onboarding.springDuration"
        static let springBounce = "atlas.onboarding.springBounce"
        static let buttonStyle = "atlas.onboarding.buttonStyle"
    }

    // Dither shader
    var cellSize: Double = OnboardingDebugSettings.double(Key.cellSize, default: 3.5) {
        didSet { UserDefaults.standard.set(cellSize, forKey: Key.cellSize) }
    }
    var speed: Double = OnboardingDebugSettings.double(Key.speed, default: 1.0) {
        didSet { UserDefaults.standard.set(speed, forKey: Key.speed) }
    }
    var intensity: Double = OnboardingDebugSettings.double(Key.intensity, default: 1.0) {
        didSet { UserDefaults.standard.set(intensity, forKey: Key.intensity) }
    }
    var veilHeight: Double = OnboardingDebugSettings.double(Key.veilHeight, default: 0.24) {
        didSet { UserDefaults.standard.set(veilHeight, forKey: Key.veilHeight) }
    }
    var lowerVignette: Double = OnboardingDebugSettings.double(Key.lowerVignette, default: 0.34) {
        didSet { UserDefaults.standard.set(lowerVignette, forKey: Key.lowerVignette) }
    }

    // IconKit icon
    var iconAppearance: OnboardingIconAppearanceOption = OnboardingDebugSettings.enumValue(Key.iconAppearance, default: .light) {
        didSet { UserDefaults.standard.set(iconAppearance.rawValue, forKey: Key.iconAppearance) }
    }
    var heroIconSize: Double = OnboardingDebugSettings.double(Key.heroIconSize, default: 144) {
        didSet { UserDefaults.standard.set(heroIconSize, forKey: Key.heroIconSize) }
    }
    var dockedIconScale: Double = OnboardingDebugSettings.double(Key.dockedIconScale, default: 0.56) {
        didSet { UserDefaults.standard.set(dockedIconScale, forKey: Key.dockedIconScale) }
    }
    var animateIconLight: Bool = OnboardingDebugSettings.bool(Key.animateIconLight, default: true) {
        didSet { UserDefaults.standard.set(animateIconLight, forKey: Key.animateIconLight) }
    }

    // Motion & timing
    var splashHold: Double = OnboardingDebugSettings.double(Key.splashHold, default: 0.56) {
        didSet { UserDefaults.standard.set(splashHold, forKey: Key.splashHold) }
    }
    var ctaDelay: Double = OnboardingDebugSettings.double(Key.ctaDelay, default: 0.32) {
        didSet { UserDefaults.standard.set(ctaDelay, forKey: Key.ctaDelay) }
    }
    var springDuration: Double = OnboardingDebugSettings.double(Key.springDuration, default: 0.76) {
        didSet { UserDefaults.standard.set(springDuration, forKey: Key.springDuration) }
    }
    var springBounce: Double = OnboardingDebugSettings.double(Key.springBounce, default: 0.14) {
        didSet { UserDefaults.standard.set(springBounce, forKey: Key.springBounce) }
    }

    // Button
    var buttonStyle: OnboardingButtonStyleOption = OnboardingDebugSettings.enumValue(Key.buttonStyle, default: .glassProminent) {
        didSet { UserDefaults.standard.set(buttonStyle.rawValue, forKey: Key.buttonStyle) }
    }

    func resetDefaults() {
        cellSize = 3.5
        speed = 1.0
        intensity = 1.0
        veilHeight = 0.24
        lowerVignette = 0.34
        iconAppearance = .light
        heroIconSize = 144
        dockedIconScale = 0.56
        animateIconLight = true
        splashHold = 0.56
        ctaDelay = 0.32
        springDuration = 0.76
        springBounce = 0.14
        buttonStyle = .glassProminent
    }

    private static func double(_ key: String, default value: Double) -> Double {
        UserDefaults.standard.object(forKey: key) as? Double ?? value
    }

    private static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }

    private static func enumValue<T: RawRepresentable>(_ key: String, default value: T) -> T where T.RawValue == String {
        UserDefaults.standard.string(forKey: key).flatMap(T.init(rawValue:)) ?? value
    }
}
