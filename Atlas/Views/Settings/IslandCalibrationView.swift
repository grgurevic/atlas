import SwiftUI
import UIKit

/// Full-screen calibration tool for measuring the physical Dynamic Island cutout
/// and previewing the live `AtlasIsland` pill directly over the hardware.
struct IslandCalibrationView: View {
    @Bindable var debug: DebugSettings
    @Environment(\.dismiss) private var dismiss

    enum PreviewMode: String, CaseIterable, Identifiable {
        case hardware = "Hardware"
        case summary = "Summary"
        case download = "Download"
        var id: Self { self }
    }

    @State private var previewMode: PreviewMode = .summary
    @State private var showCutoutGuide = true
    @State private var lightBackground = true
    @State private var copied = false

    private var summaryString: String {
        String(
            format: "hardwareHeight=%.1f, hardwareTopY=%.1f, hardwareWidth=%.0f",
            debug.islandHardwareHeight,
            debug.islandHardwareTopY,
            debug.islandHardwareWidth
        )
    }

    var body: some View {
        ZStack {
            (lightBackground ? Color(white: 0.88) : Color(white: 0.12))
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer(minLength: 140)

                VStack(spacing: 14) {
                    Picker("Preview", selection: $previewMode) {
                        ForEach(PreviewMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text(
                            String(
                                format: "H: %.1f pt   Y: %.1f pt   W: %.0f pt",
                                debug.islandHardwareHeight,
                                debug.islandHardwareTopY,
                                debug.islandHardwareWidth
                            )
                        )
                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.primary)

                        Spacer()

                        Button(copied ? "Copied" : "Copy") {
                            UIPasteboard.general.string = summaryString
                            copied = true
                            Task { @MainActor in
                                try? await Task.sleep(for: .seconds(1.5))
                                copied = false
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )

                    VStack(spacing: 12) {
                        sliderRow(
                            title: "Hardware Height",
                            value: $debug.islandHardwareHeight,
                            range: 20...60,
                            step: 0.5,
                            format: "%.1f pt"
                        )
                        sliderRow(
                            title: "Hardware Top Y",
                            value: $debug.islandHardwareTopY,
                            range: 0...30,
                            step: 0.5,
                            format: "%.1f pt"
                        )
                        sliderRow(
                            title: "Hardware Width",
                            value: $debug.islandHardwareWidth,
                            range: 80...180,
                            step: 1,
                            format: "%.0f pt"
                        )
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.regularMaterial)
                    )

                    VStack(spacing: 8) {
                        SettingsSwitch("Show Cutout Guide", isOn: $showCutoutGuide)
                        SettingsSwitch("Light Background", isOn: $lightBackground)
                    }
                    .tint(AtlasColors.control)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.regularMaterial)
                    )

                    HStack(spacing: 12) {
                        Button("Reset") {
                            debug.islandHardwareHeight = 37.5
                            debug.islandHardwareTopY = 11.0
                            debug.islandHardwareWidth = 126.0
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button("Done") {
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .overlay(alignment: .top) {
            liveIslandOverlay
        }
        .statusBarHidden(true)
    }

    @ViewBuilder
    private var liveIslandOverlay: some View {
        ZStack(alignment: .top) {
            switch previewMode {
            case .hardware:
                Color.clear
            case .summary:
                AtlasIsland(
                    debug: debug,
                    shape: .pill,
                    glassGradient: true,
                    featherHalo: true,
                    interactiveGlass: false,
                    paddingStyle: .pillCentered
                ) {
                    Text("Creating a summary.")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .allowsHitTesting(false)
            case .download:
                AtlasIsland(
                    debug: debug,
                    shape: .arbitrary,
                    glassGradient: true,
                    featherHalo: false,
                    interactiveGlass: false,
                    blurContentOnDrag: true,
                    paddingStyle: .standard
                ) {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 24, alignment: .center)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .center, spacing: 8) {
                                Text("atlas-debug-1gb.zip")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: 4)
                                Text("420 MB / 1.0 GB")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.72))
                                    .lineLimit(1)
                            }
                            DownloadProgressBar(
                                progress: 0.42,
                                dithered: debug.ditherDownloadBar,
                                tint: AtlasColors.control,
                                trackColor: .white.opacity(0.24),
                                height: 6.5
                            )
                        }
                    }
                }
                .allowsHitTesting(false)
            }

            if showCutoutGuide || previewMode == .hardware {
                GeometryReader { window in
                    let layout = IslandLayout(window, debug: debug)
                    Capsule()
                        .fill(previewMode == .hardware ? AtlasColors.destructive.opacity(0.35) : .clear)
                        .overlay(
                            Capsule()
                                .strokeBorder(AtlasColors.destructive, lineWidth: 1.5)
                        )
                        .frame(
                            width: layout.hardwareRect.width,
                            height: layout.hardwareRect.height
                        )
                        .position(
                            x: layout.hardwareRect.midX,
                            y: layout.hardwareRect.midY
                        )
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        format: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step)
                .tint(AtlasColors.control)
        }
    }
}
