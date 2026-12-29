import SwiftUI

enum IslandShape: Equatable {
    /// True semicircular capsule with curve-safe horizontal insets.
    case pill
    /// Concentric rounded rectangle (`panelRadius`, ~44pt on iPhone) fitting arbitrary child height.
    case arbitrary
    /// Full-height concentric sheet (`maxHeight`).
    case fullscreen
}

enum IslandPaddingStyle: Equatable {
    /// Balanced padding for compact cards/downloads (24pt sides/bottom on DI, 18pt on Notch).
    case standard
    /// Vertically centered on the pill's Y-axis and left-aligned on the X-axis.
    case pillCentered
    /// Spacious reading padding matching Summary (36pt sides/bottom on DI, 18pt on Notch).
    case spacious
    /// Caller manages its own internal padding (e.g. edge-to-edge ScrollView).
    case none
}

/// Unified Dynamic Island & Notch container.
///
/// SwiftUI equivalent of a Svelte layout component with `{@render children()}`:
/// owns hardware cutout clearance, intrinsic child sizing, equal padding, concentric radii,
/// Liquid Glass gradient vs matte black surface, feathered halo, and top-pinned drag physics.
struct AtlasIsland<Content: View, Chrome: View>: View {
    let debug: DebugSettings
    var shape: IslandShape = .arbitrary
    var glassGradient: Bool = true
    var featherHalo: Bool = false
    var interactiveGlass: Bool = false
    var blurContentOnDrag: Bool = false
    var paddingStyle: IslandPaddingStyle = .standard
    var tucked: Bool = false
    var hideWhenTucked: Bool = false
    var explicitHeight: CGFloat? = nil
    var externalPull: CGFloat = 0
    var onTap: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content
    @ViewBuilder var chrome: () -> Chrome

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var dismissing = false
    @State private var measuredHeight: CGFloat = 0
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.34, bounce: 0.16)))
    private var dragY: CGFloat = 0

    private var openSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.42, bounce: 0.15)
    }

    private var closeSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.32, bounce: 0.06)
    }

    private var glassStyle: Glass {
        let base = debug.islandUseRegularGlass ? Glass.regular : Glass.clear
        return interactiveGlass ? base.interactive() : base
    }

    var body: some View {
        GeometryReader { window in
            let layout = IslandLayout(window, debug: debug)
            if layout.hasNotch {
                notchBody(layout: layout)
            } else {
                dynamicIslandBody(layout: layout)
            }
        }
        .onAppear {
            withAnimation(openSpring) {
                appeared = true
            }
        }
    }

    // MARK: - Dynamic Island / Floating Card Presentation

    private func dynamicIslandBody(layout: IslandLayout) -> some View {
        let isTucked = !appeared || dismissing || tucked
        let insets = contentInsets(layout: layout, isNotch: false)

        let rawPull: CGFloat = {
            guard !isTucked, !reduceMotion else { return 0 }
            if externalPull != 0 { return externalPull }
            guard onDismiss != nil else { return 0 }
            return dragY
        }()
        let rubberPull: CGFloat = {
            if externalPull != 0 {
                return rawPull > 0 ? 110 * rawPull / (110 + rawPull) : 64 * rawPull / (64 - rawPull)
            }
            let r = rawPull < 0 ? 44 * rawPull / (44 - rawPull) : 26 * rawPull / (26 + rawPull)
            return r >= 0 ? r : r * 0.35
        }()

        let naturalHeight: CGFloat = {
            if shape == .fullscreen { return layout.maxHeight }
            if let explicitHeight { return explicitHeight }
            let fallback = insets.top + 38 + insets.bottom
            return measuredHeight > 1 ? measuredHeight : fallback
        }()

        let minExpandedHeight: CGFloat = shape == .pill
            ? layout.panelRadius * 2
            : layout.hardwareRect.height + 24
        let expandedHeight = max(minExpandedHeight, min(layout.maxHeight, naturalHeight + rubberPull))
        let currentWidth = isTucked ? layout.hardwareRect.width : layout.panelWidth
        let currentHeight = isTucked ? layout.hardwareRect.height : expandedHeight
        let pillCenterOffset: CGFloat = (shape == .pill && !isTucked && explicitHeight == nil && measuredHeight > 1)
            ? max(0, (expandedHeight - measuredHeight) / 2)
            : 0
        let dragBlur: CGFloat = (blurContentOnDrag && !isTucked && !reduceMotion)
            ? min(3.5, abs(rubberPull) * 0.12)
            : 0
        let currentTopY = isTucked ? layout.hardwareRect.minY : layout.panelTopY
        let radius: CGFloat = {
            if isTucked { return layout.hardwareRect.height / 2 }
            switch shape {
            case .pill:
                return currentHeight / 2
            case .arbitrary, .fullscreen:
                return min(layout.panelRadius, currentHeight / 2)
            }
        }()
        let panelShape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return ZStack(alignment: .top) {
            // 0. Optional feathered blur halo outside the glass panel
            if featherHalo {
                IslandFeatherHalo(width: currentWidth, height: currentHeight, radius: radius)
                    .position(x: layout.screen.midX, y: currentTopY + currentHeight / 2)
                    .opacity(!isTucked && glassGradient && shape != .fullscreen ? 1 : 0)
                    .animation(dismissing ? closeSpring : openSpring, value: isTucked)
                    .animation(openSpring, value: shape)
                    .animation(openSpring, value: naturalHeight)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            // 1. Main Liquid Glass / Matte Black Panel (top edge ALWAYS pinned at currentTopY)
            GlassEffectContainer {
                ZStack(alignment: .top) {
                    if glassGradient && shape != .fullscreen && !isTucked {
                        PureBackdropBlur(radius: 2)
                            .clipShape(panelShape)
                            .allowsHitTesting(false)
                    }

                    IslandTopBlackFade(
                        cap: layout.hardwareBottomInPanel,
                        fadeHeight: layout.glassFadeHeight,
                        opaque: !glassGradient || shape == .fullscreen || dismissing,
                        shape: panelShape
                    )
                    .allowsHitTesting(false)

                    if !isTucked {
                        paddedContent(
                            width: layout.panelWidth,
                            insets: insets,
                            extraTopOffset: pillCenterOffset + (externalPull == 0 ? max(0, rubberPull) * 0.4 : 0)
                        )
                        .blur(radius: dragBlur)
                        .transition(.opacity)
                    }
                }
                .frame(width: currentWidth, height: currentHeight, alignment: .top)
                .glassEffect(glassStyle, in: panelShape)
            }
            // Bound the glass rim to the same inset as the panel and its hit region.
            .frame(width: currentWidth, height: currentHeight)
            .clipShape(panelShape)
            .contentShape(panelShape)
            .opacity(hideWhenTucked && tucked ? 0 : 1)
            .allowsHitTesting(!(hideWhenTucked && tucked) && !dismissing)
            .onTapGesture {
                onTap?()
            }
            .simultaneousGesture(internalDismissGesture, including: onDismiss != nil && externalPull == 0 ? .all : .subviews)
            .position(x: layout.screen.midX, y: currentTopY + currentHeight / 2)
            .animation(dismissing ? closeSpring : openSpring, value: isTucked)
            .animation(openSpring, value: shape)
            .animation(openSpring, value: naturalHeight)

            // 2. Optional external chrome (e.g., Summary grabber + fullscreen toolbar) outside glass container
            if !isTucked {
                chrome()
                    .frame(width: currentWidth, height: currentHeight, alignment: .bottom)
                    .position(x: layout.screen.midX, y: currentTopY + currentHeight / 2)
                    .animation(openSpring, value: shape)
                    .animation(openSpring, value: naturalHeight)
                    .transition(.opacity)
            }

            // 3. Rigid non-interactive black hardware cover welded over the physical cutout
            if layout.hasHardwareCutout && !(hideWhenTucked && tucked) {
                Capsule()
                    .fill(.black)
                    .frame(
                        width: layout.hardwareRect.width + (isTucked ? 0 : 4),
                        height: layout.hardwareRect.height
                    )
                    .position(x: layout.hardwareRect.midX, y: layout.hardwareRect.midY)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Notched iPhone Presentation (iPhone X–14, Bezel-Welded)

    private func notchBody(layout: IslandLayout) -> some View {
        let isTucked = !appeared || dismissing || tucked
        let notchBaseWidth: CGFloat = 172
        let notchBaseHeight: CGFloat = max(30, layout.notchHeight)
        let expandedWidth = min(336, max(240, layout.screen.width - 44))
        // Extend above the top bezel so the Liquid Glass top rim never detaches from the screen edge.
        let topBleed: CGFloat = 44
        let insets = contentInsets(layout: layout, isNotch: true)

        let rubberY: CGFloat = {
            guard !isTucked, !reduceMotion, onDismiss != nil else { return 0 }
            return dragY < 0 ? 44 * dragY / (44 - dragY) : 22 * dragY / (22 + dragY)
        }()
        let downStretch = max(0, rubberY)
        let upOffset = min(0, rubberY)
        let dragBlur: CGFloat = (blurContentOnDrag && !isTucked && !reduceMotion)
            ? min(3.5, abs(rubberY) * 0.12)
            : 0

        let naturalExpandedHeight: CGFloat = {
            if let explicitHeight { return explicitHeight }
            let fallback = notchBaseHeight + 18 + 38 + 18
            return measuredHeight > 1 ? (measuredHeight - topBleed) : fallback
        }()

        let currentWidth = isTucked ? notchBaseWidth : expandedWidth
        let visibleHeight = (isTucked ? notchBaseHeight : naturalExpandedHeight) + downStretch
        let totalHeight = visibleHeight + topBleed
        let bottomRadius: CGFloat = isTucked ? 18 : 26
        let notchShape = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: 0,
            style: .continuous
        )

        return ZStack(alignment: .top) {
            GlassEffectContainer {
                ZStack(alignment: .top) {
                    IslandTopBlackFade(
                        cap: topBleed + notchBaseHeight,
                        fadeHeight: 36,
                        opaque: !glassGradient || dismissing,
                        shape: notchShape
                    )
                    .allowsHitTesting(false)

                    if !isTucked {
                        paddedContent(
                            width: expandedWidth,
                            insets: EdgeInsets(
                                top: topBleed + notchBaseHeight + insets.top,
                                leading: insets.leading,
                                bottom: insets.bottom,
                                trailing: insets.trailing
                            ),
                            extraTopOffset: downStretch * 0.5
                        )
                        .blur(radius: dragBlur)
                        .transition(.opacity)
                    }
                }
                .frame(width: currentWidth, height: totalHeight, alignment: .top)
                .glassEffect(glassStyle, in: notchShape)
            }
            .contentShape(notchShape)
            .onTapGesture {
                onTap?()
            }
            .simultaneousGesture(internalDismissGesture, including: onDismiss != nil ? .all : .subviews)
            .position(x: layout.screen.midX, y: layout.screen.minY - topBleed + totalHeight / 2 + upOffset)
            .animation(dismissing ? closeSpring : openSpring, value: isTucked)
            .animation(openSpring, value: naturalExpandedHeight)
        }
    }

    // MARK: - Child Measurement & Padding

    @ViewBuilder
    private func paddedContent(width: CGFloat, insets: EdgeInsets, extraTopOffset: CGFloat) -> some View {
        if paddingStyle == .none {
            content()
        } else {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, insets.top)
                .padding(.bottom, insets.bottom)
                .padding(.leading, insets.leading)
                .padding(.trailing, insets.trailing)
                .frame(width: width, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    if explicitHeight == nil && dragY == 0 && externalPull == 0 && abs(measuredHeight - newHeight) > 0.5 {
                        measuredHeight = newHeight
                    }
                }
                .offset(y: extraTopOffset)
        }
    }

    private func contentInsets(layout: IslandLayout, isNotch: Bool) -> EdgeInsets {
        switch paddingStyle {
        case .none:
            return EdgeInsets()
        case .standard:
            if isNotch {
                let pad: CGFloat = 18
                return EdgeInsets(top: pad, leading: pad, bottom: pad, trailing: pad)
            }
            if shape == .pill {
                let hPad: CGFloat = 30
                let vPad: CGFloat = 10
                let tPad: CGFloat = layout.hasHardwareCutout ? (layout.hardwareBottomInPanel + vPad) : vPad
                return EdgeInsets(top: tPad, leading: hPad, bottom: vPad, trailing: hPad)
            }
            // Automatically compute one equal inset from the hardware cutout & concentric corner radius
            // so top, bottom, leading, and trailing from the panel edges are identical and clear the hardware.
            let pad: CGFloat = layout.hasHardwareCutout
                ? max(layout.hardwareBottomInPanel, round(layout.panelRadius * 0.76))
                : max(20, round(layout.panelRadius * 0.65))
            return EdgeInsets(top: pad, leading: pad, bottom: pad, trailing: pad)
        case .pillCentered:
            if isNotch {
                let pad: CGFloat = 18
                return EdgeInsets(top: pad, leading: pad, bottom: pad, trailing: pad)
            }
            return EdgeInsets(top: 12, leading: 30, bottom: 12, trailing: 30)
        case .spacious:
            if isNotch {
                let pad: CGFloat = 18
                return EdgeInsets(top: pad, leading: pad, bottom: pad, trailing: pad)
            }
            let pad = layout.contentPadding
            let tPad: CGFloat = layout.hasHardwareCutout ? (layout.hardwareBottomInPanel + pad) : pad
            return EdgeInsets(top: tPad, leading: pad, bottom: pad, trailing: pad)
        }
    }

    // MARK: - Dismiss Gesture

    private var internalDismissGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($dragY) { value, state, transaction in
                transaction.isContinuous = true
                state = value.translation.height
            }
            .onEnded { value in
                guard onDismiss != nil, externalPull == 0 else { return }
                if value.translation.height + value.velocity.height * 0.04 < -42 {
                    triggerDismiss()
                }
            }
    }

    private func triggerDismiss() {
        guard !dismissing, let onDismiss else { return }
        withAnimation(closeSpring, completionCriteria: .logicallyComplete) {
            dismissing = true
        } completion: {
            onDismiss()
        }
    }
}

extension AtlasIsland where Chrome == EmptyView {
    init(
        debug: DebugSettings,
        shape: IslandShape = .arbitrary,
        glassGradient: Bool = true,
        featherHalo: Bool = false,
        interactiveGlass: Bool = false,
        blurContentOnDrag: Bool = false,
        paddingStyle: IslandPaddingStyle = .standard,
        tucked: Bool = false,
        hideWhenTucked: Bool = false,
        explicitHeight: CGFloat? = nil,
        externalPull: CGFloat = 0,
        onTap: (() -> Void)? = nil,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.debug = debug
        self.shape = shape
        self.glassGradient = glassGradient
        self.featherHalo = featherHalo
        self.interactiveGlass = interactiveGlass
        self.blurContentOnDrag = blurContentOnDrag
        self.paddingStyle = paddingStyle
        self.tucked = tucked
        self.hideWhenTucked = hideWhenTucked
        self.explicitHeight = explicitHeight
        self.externalPull = externalPull
        self.onTap = onTap
        self.onDismiss = onDismiss
        self.content = content
        self.chrome = { EmptyView() }
    }
}
