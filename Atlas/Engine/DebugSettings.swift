import SwiftUI
import UIKit

@MainActor
enum DeviceCapabilities {
    /// True on Dynamic Island iPhones (safeAreaInsets.top >= 54pt in portrait).
    static var hasDynamicIsland: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return false }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            for window in scene.windows where window.safeAreaInsets.top >= 54 {
                return true
            }
        }
        return false
    }
}

@MainActor @Observable
final class DebugSettings {
    // Static tuned animation & sheet defaults
    let duration = 0.38
    let bounce = 0.0
    let response = 0.08
    let threshold = 30.0

    // Dynamic Island geometry & glass parameters (hardware dimensions tunable in Debug Calibration)
    let islandOuterMargin = 8.0
    let islandContentPadding = 36.0
    let islandTopTextGap = 0.0 // 0 = gap equals exact Dynamic Island height
    let islandCornerRadius = 0.0 // 0 = automatic concentric device radius
    var islandHardwareHeight = 37.5
    var islandHardwareTopY = 11.0
    var islandHardwareWidth = 126.0
    let islandGlassFadeHeight = 56.0
    let islandUseRegularGlass = false

    // User-facing Appearance preferences
    var islandSummary = UserDefaults.standard.object(forKey: "atlas.islandSummary") as? Bool ?? true {
        didSet { UserDefaults.standard.set(islandSummary, forKey: "atlas.islandSummary") }
    }
    var glassTabCards = UserDefaults.standard.object(forKey: "atlas.glassTabCards") as? Bool ?? true {
        didSet { UserDefaults.standard.set(glassTabCards, forKey: "atlas.glassTabCards") }
    }
    var topProgressiveBlur = UserDefaults.standard.object(forKey: "atlas.topProgressiveBlur") as? Bool ?? true {
        didSet { UserDefaults.standard.set(topProgressiveBlur, forKey: "atlas.topProgressiveBlur") }
    }
    var ditherSheets = UserDefaults.standard.object(forKey: "atlas.ditherSheets") as? Bool ?? true {
        didSet { UserDefaults.standard.set(ditherSheets, forKey: "atlas.ditherSheets") }
    }
    var ditherDownloadBar = UserDefaults.standard.object(forKey: "atlas.ditherDownloadBar") as? Bool ?? true {
        didSet { UserDefaults.standard.set(ditherDownloadBar, forKey: "atlas.ditherDownloadBar") }
    }
    var fixedBookmarks = UserDefaults.standard.object(forKey: "atlas.fixedBookmarks") as? Bool ?? false {
        didSet { UserDefaults.standard.set(fixedBookmarks, forKey: "atlas.fixedBookmarks") }
    }
    var delaySummaryResponse = false
    let onboarding = OnboardingDebugSettings()

    var spring: Animation { .spring(duration: duration, bounce: bounce) }
}
