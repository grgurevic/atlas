import SwiftUI

struct OnboardingDebugView: View {
    @Bindable var store: BrowserStore

    var body: some View {
        @Bindable var config = store.debug.onboarding
        Form {
            Section("Preview") {
                Button("Replay from Splash", systemImage: "play.fill") {
                    store.replayOnboarding(from: .splash)
                }
                Button("Jump to Welcome", systemImage: "sparkles") {
                    store.replayOnboarding(from: .welcome)
                }
                Button("Jump to Features", systemImage: "text.aligncenter") {
                    store.replayOnboarding(from: .features)
                }
                Button("Jump to Default Browser", systemImage: "gearshape") {
                    store.replayOnboarding(from: .defaultBrowser)
                }
                Button("Jump to Pull to Reveal", systemImage: "arrow.up.circle") {
                    store.replayOnboarding(from: .reveal)
                }
                Button("Reset First-Launch Flag", systemImage: "arrow.counterclockwise") {
                    store.hasCompletedOnboarding = false
                    store.showToast("Onboarding will show on next launch")
                }
            }

            Section("Dither Shader") {
                sliderRow("Cell Size", value: $config.cellSize, range: 2.0...8.0, step: 0.25, format: "%.2f pt")
                sliderRow("Wave Speed", value: $config.speed, range: 0.1...2.5, step: 0.05, format: "%.2fx")
                sliderRow("Wave Intensity", value: $config.intensity, range: 0.5...1.6, step: 0.05, format: "%.2f")
                sliderRow("Top Veil Height", value: $config.veilHeight, range: 0.14...0.45, step: 0.02, format: "%.2f")
                sliderRow("Lower Vignette", value: $config.lowerVignette, range: 0.0...0.65, step: 0.02, format: "%.2f")
            }

            Section("App Icon (IconKit)") {
                Picker("Appearance", selection: $config.iconAppearance) {
                    ForEach(OnboardingIconAppearanceOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                sliderRow("Hero Size", value: $config.heroIconSize, range: 80...160, step: 4, format: "%.0f pt")
                sliderRow("Docked Scale", value: $config.dockedIconScale, range: 0.35...0.65, step: 0.02, format: "%.2fx")
                SettingsSwitch("Animate Glass Light", isOn: $config.animateIconLight)
            }

            Section("Motion & Timing") {
                sliderRow("Splash Hold", value: $config.splashHold, range: 0.15...1.5, step: 0.05, format: "%.2f s")
                sliderRow("CTA Delay", value: $config.ctaDelay, range: 0.0...0.8, step: 0.05, format: "%.2f s")
                sliderRow("Spring Duration", value: $config.springDuration, range: 0.35...1.2, step: 0.05, format: "%.2f s")
                sliderRow("Spring Bounce", value: $config.springBounce, range: 0.0...0.35, step: 0.02, format: "%.2f")
            }

            Section("Bottom Button") {
                Picker("Liquid Glass Style", selection: $config.buttonStyle) {
                    ForEach(OnboardingButtonStyleOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
            }

            Section {
                Button("Reset All Onboarding Tweaks", role: .destructive) {
                    config.resetDefaults()
                }
            }
        }
        .navigationTitle("Onboarding Debug")
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        format: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step)
                .tint(AtlasColors.confirmation)
        }
    }
}
