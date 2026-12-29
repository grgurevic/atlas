import SwiftUI

/// Download status indicator rendered inside the unified `AtlasIsland` container.
/// Automatically adapts between Dynamic Island (icon + title + progress bar)
/// and notched iPhones (no icon + title + progress bar + Open button on completion).
struct DownloadIslandPill: View {
    let item: DownloadItem
    let debug: DebugSettings
    let onTapPill: () -> Void
    let onCancel: () -> Void
    let onOpen: () -> Void
    let onRetry: () -> Void
    let onDismiss: () -> Void
    let queueCount: Int
    let additionalItems: [DownloadItem]

    private var iconName: String {
        switch item.status {
        case .inProgress: return "arrow.down.to.line"
        case .completed: return "checkmark"
        case .failed, .cancelled: return "exclamationmark.triangle"
        }
    }

    private var iconColor: Color {
        switch item.status {
        case .inProgress: return .white
        case .completed: return .white
        case .failed, .cancelled: return AtlasColors.destructive
        }
    }

    private var barTint: Color {
        switch item.status {
        case .inProgress, .completed: return .white
        case .failed, .cancelled: return AtlasColors.destructive
        }
    }

    private var titleText: String {
        switch item.status {
        case .inProgress:
            return item.filename.isEmpty ? "Downloading…" : item.filename
        case .completed:
            return item.filename.isEmpty ? "Downloaded" : item.filename
        case .failed:
            return "Download failed"
        case .cancelled:
            return "Download cancelled"
        }
    }

    private var barProgress: Double? {
        switch item.status {
        case .inProgress: return item.progress
        case .completed: return 1.0
        case .failed, .cancelled: return item.progress ?? 0.0
        }
    }

    var body: some View {
        let isNotch = !DeviceCapabilities.hasDynamicIsland && hasNotchDevice
        AtlasIsland(
            debug: debug,
            shape: .arbitrary,
            glassGradient: true,
            featherHalo: false,
            interactiveGlass: false,
            blurContentOnDrag: true,
            paddingStyle: .standard,
            onTap: {
                if queueCount == 1 && item.status == .completed && item.fileExists {
                    onOpen()
                } else {
                    onTapPill()
                }
            },
            onDismiss: onDismiss
        ) {
            VStack(spacing: 12) {
                primaryRow(isNotch: isNotch)
                ForEach(additionalItems) { extra in
                    VStack(spacing: 5) {
                        HStack {
                            DownloadName(name: extra.filename)
                            Spacer(minLength: 4)
                            if extra.status == .inProgress {
                                if let progress = extra.progress {
                                    Text(progress, format: .percent.precision(.fractionLength(0)))
                                        .monospacedDigit()
                                } else {
                                    Image(systemName: "arrow.down")
                                }
                            } else {
                                Image(systemName: extra.status == .completed ? "checkmark" : "exclamationmark.triangle")
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        DownloadProgressBar(progress: extra.status == .completed ? 1 : extra.progress,
                                            dithered: debug.ditherDownloadBar, tint: .white,
                                            trackColor: .white.opacity(0.24), height: 5)
                    }
                }
            }
        }
    }

    private func primaryRow(isNotch: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if !isNotch {
                Image(systemName: iconName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 24, alignment: .center)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    DownloadName(name: titleText)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .accessibilityHint(item.errorMessage ?? "")

                    if queueCount > 1 {
                        Button(action: onTapPill) {
                            Text("+\(queueCount - 1)")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(.white.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show all \(queueCount) downloads")
                    }

                    trailingControl(isNotch: isNotch)
                        .layoutPriority(1)
                }

                DownloadProgressBar(
                    progress: barProgress,
                    dithered: debug.ditherDownloadBar,
                    tint: barTint,
                    trackColor: .white.opacity(0.24),
                    height: 6.5
                )
            }
        }
    }

    @ViewBuilder
    private func trailingControl(isNotch: Bool) -> some View {
        switch item.status {
        case .inProgress:
            HStack(spacing: 8) {
                Text(item.formattedProgress)
                    .font(.caption.monospacedDigit())
                    .minimumScaleFactor(0.78)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)

                Button("Cancel Download", systemImage: "xmark", action: onCancel)
                    .labelStyle(.iconOnly)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 22, height: 22)
                    .contentShape(.circle)
                    .buttonStyle(.plain)
            }
        case .completed:
            Text(item.formattedProgress)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
            if isNotch {
                Button("Open", action: onOpen)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color.white))
                    .buttonStyle(.plain)
            }
        case .failed, .cancelled:
            Button("Retry", systemImage: "arrow.clockwise", action: onRetry)
                .labelStyle(.iconOnly)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 24, height: 24)
                .contentShape(.circle)
                .buttonStyle(.plain)
        }
    }

    private var hasNotchDevice: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return false }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            for window in scene.windows {
                let top = window.safeAreaInsets.top
                if top >= 44 && top < 54 { return true }
            }
        }
        return false
    }
}
