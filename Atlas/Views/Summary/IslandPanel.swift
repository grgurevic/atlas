import SwiftUI

/// Page Summary rendered inside the unified `AtlasIsland` container.
/// Transitions seamlessly from processing shimmer → core sentence → section detents → dedicated chat view.
struct IslandPanel: View {
    let island: IslandSummary
    let debug: DebugSettings
    let onExpandToView: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.38, bounce: 0.2)))
    private var drag = CGSize.zero
    /// Dynamic block-based detents:
    /// 0 = Core lead sentence only
    /// 1...sectionCount = Core lead + first `detentIndex` sections
    /// Expanding past `sectionCount` opens `IslandSummaryChatView`.
    @State private var detentIndex: Int = 0
    @State private var minimized = false
    @State private var closing = false
    @State private var contentHeight: CGFloat = 0
    @State private var isScrolledDown = false
    @State private var shimmerPhase: CGFloat = -0.6

    private var sectionCount: Int { island.result?.sections.count ?? 0 }

    private var spring: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.44, bounce: 0.14)
    }

    private var closeSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.06)
    }

    var body: some View {
        GeometryReader { window in
            let layout = IslandLayout(window, debug: debug)
            let ready = island.result != nil && island.screenshot == nil && contentHeight > 0 && !closing && !minimized
            let sidePadding = layout.contentPadding
            let topInset = layout.topTextInset
            let bottomPadding = layout.contentPadding

            let compactLimit = layout.maxHeight * (detentIndex == 0 ? 0.42 : 0.72)
            let natural = topInset + contentHeight + bottomPadding
            let resting = min(compactLimit, natural)

            let activePull = reduceMotion || closing || island.screenshot != nil ? 0 : drag.height
            let rubberPull = activePull > 0
                ? (ready ? 110 * activePull / (110 + activePull) : 26 * activePull / (26 + activePull))
                : 64 * activePull / (64 - activePull)
            let livePanelHeight = ready
                ? max(layout.hardwareRect.height + 24, min(layout.maxHeight, resting + rubberPull))
                : layout.expandedPill.height

            AtlasIsland(
                debug: debug,
                shape: ready ? .arbitrary : .pill,
                glassGradient: !closing,
                featherHalo: !closing,
                interactiveGlass: ready,
                blurContentOnDrag: !ready,
                paddingStyle: ready ? .none : .pillCentered,
                tucked: island.screenshot != nil || closing,
                hideWhenTucked: island.screenshot != nil,
                explicitHeight: ready ? resting : nil,
                externalPull: activePull
            ) {
                ZStack(alignment: .topLeading) {
                    if let result = island.result {
                        summary(
                            result,
                            panelWidth: layout.panelWidth,
                            availableHeight: max(1, livePanelHeight - topInset - bottomPadding),
                            sidePadding: sidePadding
                        )
                        .padding(.top, topInset)
                        .padding(.bottom, bottomPadding)
                        .contentShape(.rect)
                        .onTapGesture(count: 2) {
                            onExpandToView()
                        }
                        .simultaneousGesture(pullGesture, including: natural <= resting ? .all : .subviews)
                        .allowsHitTesting(ready)
                        .blur(radius: closing ? 10 : 0)
                        .opacity(ready ? 1 : 0)
                        .scaleEffect(closing ? 0.88 : 1, anchor: .top)
                        .offset(y: ready ? 0 : (closing ? -12 : 10))
                        .accessibilityHidden(!ready)
                    }

                    // Soft top blackout curtain ONLY while scrolling down so scrolled text fades before DI hardware
                    if ready && isScrolledDown {
                        VStack(spacing: 0) {
                            topHardwareBlackout(height: topInset + 26)
                            Spacer(minLength: 0)
                        }
                        .frame(width: layout.panelWidth, height: livePanelHeight)
                        .allowsHitTesting(false)
                    }

                    // Processing state (auto-sized & padded by AtlasIsland with `.spacious` padding)
                    if island.screenshot == nil && !ready && !closing {
                        processingContent
                            .contentShape(.rect)
                            .simultaneousGesture(pullGesture)
                            .transition(.opacity)
                    }
                }
                .accessibilityAction(.escape, dismiss)
                .accessibilityAction(named: Text("Dismiss summary"), dismiss)
            } chrome: {
                if ready {
                    grabber
                        .transition(.opacity)
                }
            }
        }
    }

    // MARK: - Processing State

    private var processingContent: some View {
        HStack(alignment: .center, spacing: 10) {
            shimmerLabel(minimized ? "Summary ready." : "Creating a summary.")

            Spacer(minLength: 0)

            if minimized {
                Button("Show summary", systemImage: "chevron.down") {
                    withAnimation(spring) { minimized = false }
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.white.opacity(0.14)))
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func shimmerLabel(_ text: String) -> some View {
        let label = Text(text)
            .font(.title3)
            .lineLimit(1)

        if reduceMotion || minimized {
            label.foregroundStyle(.white)
        } else {
            label
                .foregroundStyle(.white.opacity(0.42))
                .overlay {
                    GeometryReader { geo in
                        let width = max(1, geo.size.width)
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .white.opacity(0.95), location: 0.5),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: width * 0.55)
                        .offset(x: shimmerPhase * width)
                    }
                    .mask(label)
                }
                .onAppear {
                    shimmerPhase = -0.6
                    withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                        shimmerPhase = 1.2
                    }
                }
        }
    }

    // MARK: - Summary Content & Chrome

    private func topHardwareBlackout(height: CGFloat) -> some View {
        let solidStop = isScrolledDown ? 0.56 : 0.85
        return LinearGradient(
            stops: [
                .init(color: .black, location: 0.0),
                .init(color: .black, location: solidStop),
                .init(color: .black.opacity(0.65), location: (solidStop + 1.0) / 2),
                .init(color: .clear, location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: max(1, height))
    }

    private func summary(_ result: PageSummaryResult, panelWidth: CGFloat, availableHeight: CGFloat, sidePadding: CGFloat) -> some View {
        let needsScroll = contentHeight > availableHeight + 0.5
        let visibleSections: [SummarySection] = Array(result.sections.prefix(min(detentIndex, result.sections.count)))
        let textWidth = max(120, panelWidth - sidePadding * 2)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(result.lead.isEmpty ? result.title : result.lead)
                    .font(.title3).lineSpacing(2)
                if !visibleSections.isEmpty {
                    ForEach(visibleSections) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.heading).font(.headline)
                            Text(section.body).font(.body)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .frame(width: textWidth, alignment: .leading)
            .padding(.horizontal, sidePadding)
            .padding(.bottom, needsScroll ? 18 : 0)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { value in
                withAnimation(spring) { contentHeight = value }
            }
        }
        .scrollDisabled(!needsScroll)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > 4
        } action: { _, scrolled in
            if isScrolledDown != scrolled {
                withAnimation(.easeOut(duration: 0.16)) {
                    isScrolledDown = scrolled
                }
            }
        }
        .mask {
            let topStops: [Gradient.Stop] = (needsScroll && isScrolledDown) ? [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: 0.03),
                .init(color: .black, location: 0.14),
            ] : [
                .init(color: .black, location: 0.0),
            ]
            let bottomStops: [Gradient.Stop] = needsScroll ? [
                .init(color: .black, location: 0.92),
                .init(color: .black.opacity(0.45), location: 0.97),
                .init(color: .clear, location: 1.0),
            ] : [
                .init(color: .black, location: 1.0),
            ]
            LinearGradient(stops: topStops + bottomStops, startPoint: .top, endPoint: .bottom)
        }
        .frame(height: availableHeight, alignment: .top)
    }

    private var grabber: some View {
        Button {
            if detentIndex >= sectionCount {
                onExpandToView()
            } else {
                withAnimation(spring) {
                    detentIndex += 1
                }
            }
        } label: {
            Capsule()
                .fill(.white.opacity(0.76))
                .frame(width: 42, height: 5)
                .shadow(color: .black.opacity(0.65), radius: 2.5, y: 1)
                .padding(.bottom, 9)
                .frame(width: 220, height: 56, alignment: .bottom)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detentIndex >= sectionCount ? "Open full summary and chat" : "Expand summary")
        .highPriorityGesture(pullGesture)
    }

    private var pullGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($drag) { value, state, transaction in
                transaction.isContinuous = true
                state = value.translation
            }
            .onEnded { value in
                let travel = value.translation.height + value.velocity.height * 0.04
                if travel < -85 {
                    if detentIndex <= 0 {
                        dismiss()
                    } else {
                        withAnimation(spring) { detentIndex = max(0, detentIndex - 1) }
                    }
                } else if travel > 95 {
                    if detentIndex >= sectionCount || travel > 260 {
                        onExpandToView()
                    } else {
                        withAnimation(spring) {
                            minimized = false
                            detentIndex = min(sectionCount, detentIndex + 1)
                        }
                    }
                }
            }
    }

    private func dismiss() {
        guard !closing, let id = island.id else { return }
        withAnimation(closeSpring, completionCriteria: .logicallyComplete) {
            closing = true
            detentIndex = 0
        } completion: {
            if island.id == id { island.clear() }
        }
    }
}
