import SwiftUI

struct PageSummaryView: View {
    let store: BrowserStore
    let snapshot: UIImage?
    let onJumpToPassage: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var slot = CGRect.zero
    @State private var swingStart = Date.now
    @State private var settledInCorner = false
    @State private var showRadialShader = false
    @State private var shaderFinished = false

    private var isLoading: Bool {
        store.activeSummary == nil
    }

    private var isExpandingBack: Bool {
        store.isDismissingSummary
    }

    private var isDockedAtTopLeft: Bool {
        settledInCorner && !isExpandingBack
    }

    var body: some View {
        GeometryReader { geo in
            let fullSize = geo.size
            let topInset = geo.safeAreaInsets.top
            let targetWidth: CGFloat = 84
            let targetHeight: CGFloat = 108
            let fullFrame = CGRect(x: 0, y: -topInset, width: fullSize.width,
                                   height: fullSize.height + topInset + geo.safeAreaInsets.bottom)
            let frame = isDockedAtTopLeft || reduceMotion ? slot : fullFrame

            ZStack(alignment: .topLeading) {
                // Opaque backdrop stays up during expand-back so the live webview never duplicates behind the thumbnail
                Color(.systemBackground)
                    .ignoresSafeArea()
                    .opacity(isDockedAtTopLeft || isExpandingBack ? 1 : 0)

                // Summary text content (aligned with the docked top-left thumbnail)
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text("Summary")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)

                        HStack(spacing: 14) {
                            // Space reserved for the animated top-left hero thumbnail
                            Color.clear
                                .frame(width: targetWidth, height: targetHeight)
                                .onGeometryChange(for: CGRect.self) { proxy in
                                    proxy.frame(in: .named("summary"))
                                } action: { bounds in
                                    slot = bounds
                                    if !settledInCorner && !bounds.isEmpty {
                                        swingStart = .now
                                        settledInCorner = true
                                    }
                                }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(store.activeSummary?.title ?? store.activeTab?.displayTitle ?? "")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                Text(store.activeSummary?.domain ?? store.activeTab?.displayHost ?? "")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary)
                                if let words = store.activeSummary?.wordCount {
                                    Text("\(words) words")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.tertiary)
                                        .padding(.top, 2)
                                } else {
                                    Text("Summarizing…")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 2)
                                }
                            }
                            Spacer()
                        }

                        if let summary = store.activeSummary {
                            VStack(alignment: .leading, spacing: 20) {
                                Text(summary.lead)
                                    .font(.system(size: 20, weight: .regular))
                                    .lineSpacing(4)
                                    .foregroundStyle(.primary)

                                ForEach(summary.sections) { section in
                                    Button {
                                        onJumpToPassage(section.anchorText)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(section.heading)
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(.primary)
                                            Text(section.body)
                                                .font(.system(size: 16))
                                                .lineSpacing(3.5)
                                                .foregroundStyle(.primary.opacity(0.86))
                                                .multilineTextAlignment(.leading)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                }

                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Select a point to find the original passage.")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)

                                    Label(
                                        summary.usedAppleIntelligence
                                            ? "Summarized on this device with Apple Intelligence. Nothing left your device."
                                            : "Key passages extracted on this device. Nothing about the page leaves it.",
                                        systemImage: "iphone.gen3"
                                    )
                                    .font(.system(size: 12))
                                    .foregroundStyle(.tertiary)
                                }
                                .padding(.top, 6)
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 96)
                }
                .scrollEdgeEffectStyle(.soft, for: .all)
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    geo.contentOffset.y + geo.contentInsets.top
                } action: { _, offset in
                    if offset < -105 && isDockedAtTopLeft && !store.isDismissingSummary {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.dismissSummary()
                    }
                }
                .opacity(isDockedAtTopLeft ? 1 : 0)

                // 120fps Radial GPU Metal Halftone Ripple emanating from the top-left thumbnail
                if showRadialShader && !shaderFinished && !reduceMotion && isDockedAtTopLeft {
                    SummaryWaveMetalView(isDark: colorScheme == .dark,
                                         origin: CGPoint(x: slot.midX, y: slot.midY + topInset)) {
                        shaderFinished = true
                    }
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 1)
                        ], startPoint: UnitPoint(x: 0, y: (slot.midY + topInset) / max(1, fullFrame.height)),
                           endPoint: UnitPoint(x: 0, y: (slot.maxY + topInset) / max(1, fullFrame.height)))
                    }
                    .frame(width: fullFrame.width, height: fullFrame.height)
                    .position(x: fullFrame.midX, y: fullFrame.midY)
                    .allowsHitTesting(false)
                }

                heroThumbnail(width: frame.width, height: frame.height,
                              cornerRadius: isDockedAtTopLeft ? 14 : 0)
                    .contentShape(.rect(cornerRadius: isDockedAtTopLeft ? 14 : 0))
                    .onTapGesture {
                        if isDockedAtTopLeft {
                            store.dismissSummary()
                        }
                    }
                    .position(x: frame.midX, y: frame.midY)
                    .allowsHitTesting(isDockedAtTopLeft)
                    .accessibilityLabel("Return to page")
                    .accessibilityAddTraits(isDockedAtTopLeft ? .isButton : [])
                    .accessibilityHidden(!isDockedAtTopLeft)
            }
            .overlay(alignment: .bottom) {
                if isDockedAtTopLeft {
                    Button("Close Summary", systemImage: "xmark", action: store.dismissSummary)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(.circle)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .buttonStyle(IconHitStyle(size: 48))
                        .padding(.bottom, 18)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .coordinateSpace(name: "summary")
            .animation(reduceMotion ? nil : .spring(duration: 0.44, bounce: 0.04), value: settledInCorner)
        }
        .onAppear {
            if store.activeSummary != nil {
                showRadialShader = true
            }
        }
        .onChange(of: store.activeSummary?.id) { _, newID in
            if newID != nil {
                shaderFinished = false
                showRadialShader = true
            }
        }
    }

    private func heroThumbnail(width: CGFloat, height: CGFloat, cornerRadius: CGFloat) -> some View {
        TimelineView(.animation(paused: !isLoading || !isDockedAtTopLeft || reduceMotion)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(swingStart))
            let phase = elapsed * 2 * Double.pi / 1.65
            let swing = isLoading && isDockedAtTopLeft && !reduceMotion ? sin(phase) : 0

            Group {
                if let snapshot {
                    Image(uiImage: snapshot)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(.secondarySystemBackground)
                        .overlay {
                            Image(systemName: "doc.text")
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .frame(width: width, height: height, alignment: .top)
            .clipShape(.rect(cornerRadius: cornerRadius))
            .shadow(color: .black.opacity(isDockedAtTopLeft ? 0.16 : 0), radius: 12, y: 5)
            .rotationEffect(.degrees(-3.2 * swing), anchor: .top)
            .offset(x: 4.5 * swing, y: -1.6 * swing * swing)
            .animation(.smooth(duration: 0.32), value: isLoading)
        }
        .frame(width: width, height: height)
    }
}
