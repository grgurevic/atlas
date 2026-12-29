import CoreHaptics
import SwiftUI

/// First-launch onboarding experience for Atlas, featuring the IconKit-rendered
/// Liquid Glass app icon, continuous morphing 120fps Metal Bayer-dither backdrop,
/// expressive CoreHaptics, and a pull-up-and-release dither reveal into the live browser.
struct OnboardingView: View {
    enum Step: Int, Equatable {
        case splash
        case welcome
        case features
        case defaultBrowser
        case reveal
    }

    let initialStep: Step
    let settings: OnboardingDebugSettings
    /// Called as soon as the reveal wave begins so ContentView can prepare the browser underneath.
    let onBeginReveal: () -> Void
    /// Called when onboarding finishes (either after the dither reveal wave completes or via Reduce Motion).
    let onFinish: () -> Void

    @State private var step: Step
    @State private var navDirection: CGFloat = 1
    @State private var stepPulseTrigger: Int = 0
    @State private var stepAppeared = false
    @State private var showWelcomeCTA = false
    @State private var openedSettings = false
    @State private var iconSquished = false
    @State private var activeShowcaseIndex: Int? = 0
    @State private var highlightedStep: Int?

    // Stage 4 pull-to-reveal & morphing dither state
    @State private var isTouchingTrack = false
    @State private var pullTension: Double = 0
    @State private var isRevealing = false
    @State private var revealOrigin: CGPoint = .zero
    @State private var revealMaskProgress: Double = 0

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        initialStep: Step = .splash,
        settings: OnboardingDebugSettings,
        onBeginReveal: @escaping () -> Void = {},
        onFinish: @escaping () -> Void
    ) {
        self.initialStep = initialStep
        self.settings = settings
        self._step = State(initialValue: initialStep)
        self._showWelcomeCTA = State(initialValue: initialStep == .welcome)
        self.onBeginReveal = onBeginReveal
        self.onFinish = onFinish
    }

    private var veilProgress: Double {
        switch step {
        case .splash, .welcome: 0.0
        case .features, .defaultBrowser, .reveal: 1.0
        }
    }

    private var bottomMorphTarget: Double {
        (step == .reveal && (isTouchingTrack || isRevealing)) ? 1.0 : 0.0
    }

    private var iconSettled: Bool {
        step != .splash
    }

    private var showIcon: Bool {
        step == .splash || step == .welcome
    }

    private var canGoBack: Bool {
        !isRevealing && (step == .features || step == .defaultBrowser || step == .reveal)
    }

    private var stepPageIndex: Int? {
        switch step {
        case .splash: nil
        case .welcome: 0
        case .features: 1
        case .defaultBrowser: 2
        case .reveal: 3
        }
    }

    var body: some View {
        ZStack {
            // Native NavigationStack with normal system toolbar sizing, masked cleanly by
            // the expanding radial cutout during reveal so nothing ever flashes black.
            NavigationStack {
                ZStack {
                    OnboardingDitherBackground(
                        veilProgress: veilProgress,
                        bottomMorph: bottomMorphTarget,
                        tension: pullTension,
                        isRevealing: false,
                        revealOrigin: revealOrigin,
                        stepPulseTrigger: stepPulseTrigger,
                        settings: settings
                    ) {}

                    GeometryReader { viewport in
                        // Floating IconKit-rendered Atlas.icon: dead-center on splash, springs smoothly to top dock on welcome
                        OnboardingIconView(
                            size: settings.heroIconSize,
                            appearance: settings.iconAppearance.iconKitAppearance,
                            animateLight: showIcon && settings.animateIconLight
                        )
                        .scaleEffect(showIcon ? (iconSettled ? settings.dockedIconScale * (iconSquished ? 0.90 : 1.0) : 1.0) : 0.30)
                        .opacity(showIcon ? 1.0 : 0.0)
                        .blur(radius: (!reduceMotion && !showIcon) ? 10 : 0)
                        .position(
                            x: viewport.size.width / 2,
                            y: iconSettled ? 78 : (viewport.size.height * 0.44)
                        )
                        .allowsHitTesting(step == .welcome)
                        .onTapGesture {
                            guard step == .welcome else { return }
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.85)
                            withAnimation(.spring(duration: 0.22, bounce: 0.45)) {
                                iconSquished = true
                            }
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(140))
                                withAnimation(.spring(duration: 0.38, bounce: 0.42)) {
                                    iconSquished = false
                                }
                            }
                        }
                    }

                    VStack(spacing: 0) {
                        Spacer(minLength: step == .welcome ? 96 : (step == .features ? 84 : 112))
                        centerCopyStage
                        Spacer(minLength: step == .features ? 12 : 20)
                    }
                    .padding(.horizontal, step == .features ? 0 : 28)
                    .frame(maxWidth: step == .features ? .infinity : 460)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .safeAreaBar(edge: .bottom, alignment: .center, spacing: 0) {
                    if step != .reveal || reduceMotion {
                        bottomActionStage
                            .frame(maxWidth: 460)
                            .padding(.horizontal, 36)
                            .padding(.vertical, 2)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .toolbar {
                    if canGoBack {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Back", systemImage: "chevron.left") {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                goBack()
                            }
                            .labelStyle(.iconOnly)
                        }
                    }
                    if let pageIndex = stepPageIndex, step != .welcome {
                        ToolbarItem(placement: .principal) {
                            stepProgressDots(activeIndex: pageIndex)
                        }
                    }
                }
            }
            .mask {
                RevealCutoutShape(origin: revealOrigin, progress: revealMaskProgress)
                    .fill(style: FillStyle(eoFill: true))
                    .ignoresSafeArea()
            }
            .allowsHitTesting(!isRevealing)

            // Same Bayer-dither shader renders the expanding golden wave crest right over the cutout edge
            if isRevealing {
                OnboardingDitherBackground(
                    veilProgress: veilProgress,
                    bottomMorph: bottomMorphTarget,
                    tension: pullTension,
                    isRevealing: true,
                    revealOrigin: revealOrigin,
                    crestOnly: true,
                    settings: settings
                ) {
                    onFinish()
                }
                .allowsHitTesting(false)
            }
        }
        .statusBarHidden(false)
        .sensoryFeedback(.impact(weight: .light), trigger: step)
        .task {
            guard step == .splash else { return }
            if reduceMotion {
                step = .welcome
                showWelcomeCTA = true
                return
            }
            try? await Task.sleep(for: .seconds(settings.splashHold))
            guard !Task.isCancelled, step == .splash else { return }
            withAnimation(.spring(duration: settings.springDuration, bounce: settings.springBounce)) {
                step = .welcome
            }
            if settings.ctaDelay > 0 {
                try? await Task.sleep(for: .seconds(settings.ctaDelay))
            }
            guard !Task.isCancelled, step == .welcome else { return }
            withAnimation(.spring(duration: 0.56, bounce: 0.12)) {
                showWelcomeCTA = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && openedSettings {
                openedSettings = false
                advance(to: .reveal)
            }
        }
        .onChange(of: step) { _, _ in
            stepAppeared = false
            Task { @MainActor in
                await Task.yield()
                withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.50, bounce: 0.08)) {
                    stepAppeared = true
                }
            }
        }
        .onAppear {
            stepAppeared = true
        }
    }

    // MARK: - Step Progress Indicator

    private func stepProgressDots(activeIndex: Int) -> some View {
        let dotInk: Color = (colorScheme == .dark && bottomMorphTarget > 0.5) ? .white : .black
        return HStack(spacing: 7) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(index == activeIndex ? dotInk.opacity(0.88) : dotInk.opacity(0.28))
                    .frame(width: index == activeIndex ? 22 : 7, height: 7)
            }
        }
        .padding(.horizontal, 8)
        .animation(.spring(duration: 0.34, bounce: 0.16), value: activeIndex)
        .animation(.easeOut(duration: 0.2), value: bottomMorphTarget)
    }

    // MARK: - Center Copy Stage

    @ViewBuilder
    private var centerCopyStage: some View {
        ZStack {
            if step == .welcome {
                welcomeCopy
                    .transition(copyTransition)
            } else if step == .features {
                featuresCopy
                    .transition(copyTransition)
            } else if step == .defaultBrowser {
                defaultBrowserCopy
                    .transition(copyTransition)
            } else if step == .reveal {
                revealStage
                    .transition(copyTransition)
            }
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.22) : .spring(duration: 0.58, bounce: 0.08),
            value: step
        )
    }

    private var copyTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let dir = navDirection
        return .asymmetric(
            insertion: .modifier(
                active: OnboardingStepMotionModifier(offsetX: dir * 28, blur: 6, scale: 0.97, opacity: 0),
                identity: OnboardingStepMotionModifier(offsetX: 0, blur: 0, scale: 1, opacity: 1)
            ),
            removal: .modifier(
                active: OnboardingStepMotionModifier(offsetX: -dir * 24, blur: 6, scale: 0.97, opacity: 0),
                identity: OnboardingStepMotionModifier(offsetX: 0, blur: 0, scale: 1, opacity: 1)
            )
        )
    }

    // MARK: - Step 1: Welcome

    private var welcomeCopy: some View {
        let heroInk: Color = colorScheme == .dark ? .black : .white
        return Text("Browse fast,\nwithout the noise.")
            .font(.system(size: 38, weight: .bold, design: .default))
            .tracking(-0.9)
            .lineSpacing(1)
            .multilineTextAlignment(.center)
            .foregroundStyle(heroInk)
            .padding(.top, 112)
    }

    // MARK: - Step 2: Interactive Bezel Showcase

    private struct ShowcaseSlide: Identifiable {
        let id: Int
        let imageName: String
        let title: String
    }

    private var showcaseSlides: [ShowcaseSlide] {
        [
            ShowcaseSlide(id: 0, imageName: "OnboardingBrowse", title: "Clean Browsing"),
            ShowcaseSlide(id: 1, imageName: "OnboardingTabs", title: "Tabs at a Glance"),
            ShowcaseSlide(id: 2, imageName: "OnboardingMenu", title: "Everything in Reach"),
            ShowcaseSlide(id: 3, imageName: "OnboardingTabActions", title: "Private in One Tap"),
        ]
    }

    private var activeSlide: ShowcaseSlide {
        let idx = activeShowcaseIndex ?? 0
        return showcaseSlides.indices.contains(idx) ? showcaseSlides[idx] : showcaseSlides[0]
    }

    private var featuresCopy: some View {
        VStack(spacing: 18) {
            Text(activeSlide.title)
                .font(.system(size: 32, weight: .bold, design: .default))
                .tracking(-0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)
                .padding(.horizontal, 28)
                .id(activeSlide.id)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .animation(.snappy(duration: 0.28), value: activeSlide.id)

            GeometryReader { geo in
                let cardHeight = min(440, max(280, geo.size.height - 16))
                let cardWidth = cardHeight * 0.495
                let sideInset = max(24, (geo.size.width - cardWidth) / 2)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 18) {
                        ForEach(showcaseSlides) { slide in
                            Image(slide.imageName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: cardWidth, height: cardHeight)
                                .shadow(
                                    color: colorScheme == .dark
                                        ? Color.black.opacity(0.55)
                                        : Color.black.opacity(0.16),
                                    radius: 22,
                                    y: 12
                                )
                                .id(slide.id)
                                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                    content
                                        .scaleEffect(phase.isIdentity ? 1.0 : 0.88)
                                        .opacity(phase.isIdentity ? 1.0 : 0.45)
                                }
                                .onTapGesture {
                                    guard activeShowcaseIndex != slide.id else { return }
                                    withAnimation(.spring(duration: 0.36, bounce: 0.12)) {
                                        activeShowcaseIndex = slide.id
                                    }
                                }
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 8)
                }
                .contentMargins(.horizontal, sideInset, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $activeShowcaseIndex)
                .onChange(of: activeShowcaseIndex) { oldVal, newVal in
                    guard oldVal != newVal, newVal != nil else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                }
            }
            .frame(maxHeight: 460)
            .opacity(stepAppeared ? 1 : 0)
            .offset(y: (!reduceMotion && !stepAppeared) ? 16 : 0)
            .animation(
                reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.50, bounce: 0.08).delay(0.05),
                value: stepAppeared
            )

            // Mini carousel indicator dots
            HStack(spacing: 6) {
                ForEach(showcaseSlides) { slide in
                    let isCurrent = (activeShowcaseIndex ?? 0) == slide.id
                    Capsule()
                        .fill(isCurrent ? AtlasColors.confirmation : Color.primary.opacity(0.22))
                        .frame(width: isCurrent ? 18 : 6, height: 6)
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.34, bounce: 0.14)) {
                                activeShowcaseIndex = slide.id
                            }
                        }
                }
            }
            .animation(.spring(duration: 0.30, bounce: 0.14), value: activeShowcaseIndex)
        }
    }

    // MARK: - Step 3: Default Browser (Clean Native Text — No Glass Container)

    private var defaultBrowserCopy: some View {
        VStack(spacing: 32) {
            Text("Switch Your\nDefault Browser")
                .font(.system(size: 34, weight: .bold, design: .default))
                .tracking(-0.8)
                .lineSpacing(1)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 20) {
                stepRow(number: 1, prefix: "Go to", emphasis: "Settings")
                stepRow(number: 2, prefix: "Tap", emphasis: "Default Browser App")
                stepRow(number: 3, prefix: "Select", emphasis: "Atlas")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
        }
    }

    private func stepRow(number: Int, prefix: String, emphasis: String) -> some View {
        let active = highlightedStep == number
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
            withAnimation(.spring(duration: 0.28, bounce: 0.35)) {
                highlightedStep = number
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(320))
                if highlightedStep == number {
                    withAnimation(.easeOut(duration: 0.2)) {
                        highlightedStep = nil
                    }
                }
            }
        } label: {
            HStack(spacing: 14) {
                Text("\(number)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.black)
                    .frame(width: 28, height: 28)
                    .background(AtlasColors.confirmation, in: Circle())
                    .scaleEffect(active ? 1.16 : 1.0)

                HStack(spacing: 5) {
                    Text(prefix)
                        .foregroundStyle(.secondary)
                    Text(emphasis)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                }
                .font(.body)

                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(stepAppeared ? 1 : 0)
        .offset(y: (!reduceMotion && !stepAppeared) ? 14 : 0)
        .animation(
            reduceMotion
                ? .easeOut(duration: 0.15)
                : .spring(duration: 0.48, bounce: 0.08).delay(Double(number - 1) * 0.045),
            value: stepAppeared
        )
    }

    // MARK: - Step 4: Pull-Up-to-Reveal Finale

    private var revealStage: some View {
        VStack(spacing: 34) {
            Text("Ready to Browse")
                .font(.system(size: 34, weight: .bold, design: .default))
                .tracking(-0.8)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)

            PullToRevealHandle(
                isTouching: $isTouchingTrack,
                tension: $pullTension,
                liveOrigin: $revealOrigin
            ) { releaseOrigin in
                beginDitherReveal(from: releaseOrigin)
            }
            .opacity(stepAppeared ? 1 : 0)
            .scaleEffect((!reduceMotion && !stepAppeared) ? 0.94 : 1.0)
            .offset(y: (!reduceMotion && !stepAppeared) ? 16 : 0)
            .animation(
                reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.50, bounce: 0.10).delay(0.055),
                value: stepAppeared
            )
        }
    }

    private func beginDitherReveal(from origin: CGPoint) {
        guard !isRevealing else { return }
        revealOrigin = origin
        onBeginReveal()

        if reduceMotion {
            onFinish()
            return
        }

        isRevealing = true
        withAnimation(.linear(duration: 1.15)) {
            revealMaskProgress = 1.0
        }
    }

    // MARK: - Bottom Action Stage

    @ViewBuilder
    private var bottomActionStage: some View {
        VStack(spacing: 12) {
            switch step {
            case .splash:
                primaryButtonPlaceholder
            case .welcome:
                primaryButton(title: "Let's Go") {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
                    advance(to: .features)
                }
                .opacity(showWelcomeCTA ? 1 : 0)
                .offset(y: (!reduceMotion && !showWelcomeCTA) ? 14 : 0)
                .allowsHitTesting(showWelcomeCTA)
            case .features:
                primaryButton(title: "Continue") {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
                    advance(to: .defaultBrowser)
                }
            case .defaultBrowser:
                primaryButton(title: "Open Settings") {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
                    openedSettings = true
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                secondaryButton(title: "Continue") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    advance(to: .reveal)
                }
            case .reveal:
                primaryButton(title: "Enter Atlas") {
                    onFinish()
                }
            }
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.48, bounce: 0.08),
            value: step
        )
    }

    @ViewBuilder
    private func primaryButton(title: String, action: @escaping () -> Void) -> some View {
        switch settings.buttonStyle {
        case .glassProminent:
            Button(action: action) {
                Text(title)
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .fontWeight(.medium)
            .buttonStyle(.glassProminent)
            .tint(AtlasColors.confirmation)
        case .glass:
            Button(action: action) {
                Text(title)
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .fontWeight(.medium)
            .buttonStyle(.glass)
        }
    }

    private func secondaryButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .fontWeight(.medium)
        .buttonStyle(.glass)
    }

    private var primaryButtonPlaceholder: some View {
        Color.clear.frame(height: 50)
    }

    private func advance(to next: Step) {
        navDirection = 1
        stepPulseTrigger += 1
        let animation: Animation = reduceMotion
            ? .easeOut(duration: 0.22)
            : .spring(duration: 0.54, bounce: 0.08)
        withAnimation(animation) {
            step = next
        }
    }

    private func goBack() {
        navDirection = -1
        stepPulseTrigger += 1
        let animation: Animation = reduceMotion
            ? .easeOut(duration: 0.22)
            : .spring(duration: 0.54, bounce: 0.08)
        withAnimation(animation) {
            switch step {
            case .reveal:
                isTouchingTrack = false
                pullTension = 0
                step = .defaultBrowser
            case .defaultBrowser:
                step = .features
            case .features:
                showWelcomeCTA = true
                step = .welcome
            case .splash, .welcome:
                break
            }
        }
    }
}

private struct OnboardingStepMotionModifier: ViewModifier {
    let offsetX: CGFloat
    let blur: CGFloat
    let scale: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .offset(x: offsetX)
            .blur(radius: blur)
            .opacity(opacity)
    }
}

// MARK: - Inverted Radial Cutout Mask (Syncs Foreground Elements to Dither Reveal Wave)

private nonisolated struct RevealCutoutShape: Shape {
    var origin: CGPoint
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        guard progress > 0.001 else { return path }

        let center = origin == .zero
            ? CGPoint(x: rect.midX, y: rect.height * 0.78)
            : origin
        let maxX = max(center.x, rect.width - center.x)
        let maxY = max(center.y, rect.height - center.y)
        let reach = hypot(maxX, maxY)
        let eased = progress * 0.42 + (progress * progress * (3.0 - 2.0 * progress)) * 0.58
        let radius = max(0, (eased * 1.28 - 0.04) * reach)
        if radius > 0.5 {
            path.addEllipse(in: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
        }
        return path
    }
}

// MARK: - Expressive CoreHaptics Engine for Pull-to-Reveal

@MainActor
private final class PullToRevealHaptics {
    private var engine: CHHapticEngine?
    private var continuousPlayer: CHHapticAdvancedPatternPlayer?
    private var excitedTask: Task<Void, Never>?
    private var supportsHaptics: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    func prepare() {
        guard supportsHaptics, engine == nil else { return }
        do {
            let eng = try CHHapticEngine()
            eng.playsHapticsOnly = true
            eng.isAutoShutdownEnabled = true
            eng.resetHandler = { [weak self] in
                Task { @MainActor in
                    try? self?.engine?.start()
                }
            }
            eng.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    self?.continuousPlayer = nil
                }
            }
            try eng.start()
            engine = eng
        } catch {
            engine = nil
        }
    }

    func startTouch() {
        prepare()
        guard supportsHaptics, let engine else {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
            return
        }
        try? engine.start()

        // Warm tactile grab transient
        playTransient(intensity: 0.45, sharpness: 0.25)

        // Start a continuous elastic tension bed that ramps dynamically as you pull
        do {
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.14),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.22),
                ],
                relativeTime: 0,
                duration: 30
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            continuousPlayer = player
        } catch {
            continuousPlayer = nil
        }
    }

    func updateTension(_ progress: Double) {
        guard supportsHaptics, let player = continuousPlayer else { return }
        let p = Float(min(1.0, max(0.0, progress)))
        let intensity = 0.14 + pow(p, 1.35) * 0.72
        let sharpness = 0.22 + p * 0.68
        let params = [
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: intensity, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: sharpness, relativeTime: 0),
        ]
        try? player.sendParameters(params, atTime: CHHapticTimeImmediate)
    }

    func playNotch(progress: Double, upward: Bool) {
        let p = Float(min(1.0, max(0.0, progress)))
        if supportsHaptics, engine != nil {
            if upward {
                playTransient(intensity: 0.32 + p * 0.68, sharpness: 0.35 + p * 0.60)
            } else {
                playTransient(intensity: 0.18 + p * 0.24, sharpness: 0.20)
            }
        } else {
            UIImpactFeedbackGenerator(style: upward ? .rigid : .soft)
                .impactOccurred(intensity: CGFloat(upward ? (0.35 + p * 0.65) : 0.28))
        }
    }

    func setArmed(_ armed: Bool) {
        if armed {
            guard excitedTask == nil else { return }
            // Juicy double-beat "cocked & ready to pop" confirmation
            if supportsHaptics, engine != nil {
                playTransient(intensity: 0.88, sharpness: 0.72)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(55))
                    self.playTransient(intensity: 1.0, sharpness: 0.92)
                }
            } else {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.95)
            }

            // Excited rhythmic pulse while held taut waiting for release
            excitedTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(160))
                while !Task.isCancelled {
                    self?.playTransient(intensity: 0.52, sharpness: 0.68)
                    try? await Task.sleep(for: .milliseconds(190))
                }
            }
        } else {
            excitedTask?.cancel()
            excitedTask = nil
        }
    }

    func playRecoil(from progress: Double) {
        stopContinuous()
        guard progress > 0.10 else { return }

        if supportsHaptics, let engine {
            let p = Float(min(1.0, progress))
            do {
                let events: [CHHapticEvent] = [
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45 * p),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.30),
                        ],
                        relativeTime: 0
                    ),
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.26 * p),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.22),
                        ],
                        relativeTime: 0.08
                    ),
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.14 * p),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15),
                        ],
                        relativeTime: 0.16
                    ),
                ]
                let pattern = try CHHapticPattern(events: events, parameters: [])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {}
        } else {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
        }
    }

    func playPopReveal() {
        stopContinuous()
        if supportsHaptics, let engine {
            try? engine.start()
            do {
                // Heavy crisp pop + shimmering radial wave sweep decay
                let events: [CHHapticEvent] = [
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.95),
                        ],
                        relativeTime: 0
                    ),
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.92),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.22),
                        ],
                        relativeTime: 0.03
                    ),
                    CHHapticEvent(
                        eventType: .hapticContinuous,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.58),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.45),
                        ],
                        relativeTime: 0.05,
                        duration: 0.55
                    ),
                ]
                let curve = CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: [
                        CHHapticParameterCurve.ControlPoint(relativeTime: 0.05, value: 1.0),
                        CHHapticParameterCurve.ControlPoint(relativeTime: 0.26, value: 0.45),
                        CHHapticParameterCurve.ControlPoint(relativeTime: 0.60, value: 0.0),
                    ],
                    relativeTime: 0
                )
                let pattern = try CHHapticPattern(events: events, parameterCurves: [curve])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {}
        } else {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1.0)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(80))
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }

    func stopAll() {
        stopContinuous()
        engine?.stop()
        engine = nil
    }

    private func stopContinuous() {
        excitedTask?.cancel()
        excitedTask = nil
        try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
        continuousPlayer = nil
    }

    private func playTransient(intensity: Float, sharpness: Float) {
        guard let engine else { return }
        do {
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {}
    }
}

// MARK: - Reversed Rubber-Band Pull-Up-to-Reveal Control

private struct PullToRevealHandle: View {
    @Binding var isTouching: Bool
    @Binding var tension: Double
    @Binding var liveOrigin: CGPoint
    let onReleasePop: (CGPoint) -> Void

    @State private var rawDrag: CGFloat = 0
    @State private var lastNotch: Int = -1
    @State private var didPop = false
    @State private var isArmed = false
    @State private var puckGlobalCenter: CGPoint = .zero
    @State private var haptics = PullToRevealHaptics()

    private let trackHeight: CGFloat = 236
    private let puckSize: CGFloat = 72
    private let snapThreshold: CGFloat = 175
    private let armThreshold: Double = 0.80
    private let notches: [Double] = [0.06, 0.14, 0.22, 0.31, 0.40, 0.50, 0.60, 0.70, 0.80, 0.89, 0.96]

    private var progress: Double {
        min(1.0, max(0.0, Double(rawDrag / snapThreshold)))
    }

    /// Elastic rubber-band resistance curve as you pull UP from the bottom anchor.
    private var visualTravel: CGFloat {
        let maxTravel = trackHeight - puckSize - 16
        return maxTravel * (1.0 - exp(-rawDrag / 110.0))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Vertical Liquid Glass slider capsule with static upward chevrons at the top
            Capsule()
                .fill(.clear)
                .frame(width: puckSize + 18, height: trackHeight)
                .glassEffect(.regular, in: .capsule)
                .overlay(alignment: .top) {
                    VStack(spacing: -2) {
                        ForEach(0..<3, id: \.self) { idx in
                            Image(systemName: "chevron.compact.up")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(
                                    progress > 0.5
                                        ? AtlasColors.confirmation.opacity(0.45 + Double(idx) * 0.24)
                                        : Color.secondary.opacity(0.32 + Double(idx) * 0.16)
                                )
                        }
                    }
                    .padding(.top, 22)
                    .opacity(max(0.15, 1.0 - progress * 0.85))
                }

            // Clean borderless Liquid Glass slider thumb (no border, no progress ring, minimal arrow)
            Image(systemName: "arrow.up")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isArmed ? AtlasColors.confirmation : .primary)
                .scaleEffect(1.0 + progress * 0.12)
                .frame(width: puckSize, height: puckSize)
                .glassEffect(.regular.interactive(), in: .circle)
                .scaleEffect(
                    x: 1.0 - progress * 0.08,
                    y: 1.0 + progress * 0.13
                )
                .padding(.bottom, 9 + visualTravel)
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .global)
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { center in
                    puckGlobalCenter = center
                    if !didPop {
                        liveOrigin = center
                    }
                }
        }
        .contentShape(.capsule)
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    guard !didPop else { return }
                    if !isTouching {
                        isTouching = true
                        haptics.startTouch()
                    }

                    // Reversed direction: pull UP (negative translation.height)
                    let drag = max(0, -value.translation.height)
                    rawDrag = drag
                    let p = progress
                    tension = p
                    haptics.updateTension(p)

                    // Progressive rubber-band notch clicks
                    let currentNotch = notches.lastIndex(where: { p >= $0 }) ?? -1
                    if currentNotch > lastNotch {
                        haptics.playNotch(progress: p, upward: true)
                        lastNotch = currentNotch
                    } else if currentNotch < lastNotch {
                        haptics.playNotch(progress: p, upward: false)
                        lastNotch = currentNotch
                    }

                    // Arm when pulled past threshold — wait for release to pop!
                    let nowArmed = p >= armThreshold
                    if nowArmed != isArmed {
                        isArmed = nowArmed
                        haptics.setArmed(nowArmed)
                    }
                }
                .onEnded { _ in
                    guard !didPop else { return }
                    if progress >= armThreshold {
                        triggerReleasePop()
                    } else {
                        let releaseProgress = progress
                        isTouching = false
                        isArmed = false
                        lastNotch = -1
                        haptics.playRecoil(from: releaseProgress)
                        withAnimation(.spring(duration: 0.44, bounce: 0.38)) {
                            rawDrag = 0
                            tension = 0
                        }
                    }
                }
        )
        .onAppear {
            haptics.prepare()
        }
        .onDisappear {
            haptics.stopAll()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pull up and release to reveal Atlas")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            triggerReleasePop()
        }
    }

    private func triggerReleasePop() {
        guard !didPop else { return }
        didPop = true
        isArmed = false
        tension = 1.0
        haptics.playPopReveal()

        let origin = puckGlobalCenter == .zero
            ? CGPoint(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.height * 0.78)
            : puckGlobalCenter
        onReleasePop(origin)
    }
}
