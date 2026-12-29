import MetalKit
import SwiftUI

/// Pre-compiled singleton Metal pipeline for the continuous morphing Bayer-dither
/// onboarding backdrop & radial browser reveal.
@MainActor
final class OnboardingDitherPipeline {
    static let shared = OnboardingDitherPipeline()

    let device: MTLDevice?
    let commandQueue: MTLCommandQueue?
    let pipelineState: MTLRenderPipelineState?

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.commandQueue = dev?.makeCommandQueue()

        guard let dev else {
            self.pipelineState = nil
            return
        }

        do {
            let library = try dev.makeLibrary(source: Self.metalSource, options: nil)
            guard let vfn = library.makeFunction(name: "onboardingDitherVertex"),
                  let ffn = library.makeFunction(name: "onboardingDitherFragment") else {
                self.pipelineState = nil
                return
            }

            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vfn
            desc.fragmentFunction = ffn
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].alphaBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            self.pipelineState = try dev.makeRenderPipelineState(descriptor: desc)
        } catch {
            self.pipelineState = nil
        }
    }

    private static let metalSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
    };

    struct Uniforms {
        float2 resolution;
        float2 revealOrigin;   // pixel-space origin for bottom excitement & radial reveal
        float phase;           // smoothly integrated animation phase (never jumps on speed change)
        float veil;            // 0.0 = full-screen hero, 1.0 = retracted top band
        float bottomMorph;     // 0.0 = top band, 1.0 = morphed to bottom ("excited" on touch)
        float tension;         // 0.0..1.0 pull tension while holding track
        float revealProgress;  // 0.0 = opaque onboarding, 0..1 = expanding dither wave revealing browser
        float isDark;          // 0.0 = light mode, 1.0 = dark mode
        float scale;           // display contentScaleFactor
        float cellSizePt;      // logical cell size in points
        float intensity;       // field contrast / brightness multiplier
        float veilHeight;      // vertical reach of top veil (kept above title)
        float lowerVignette;   // lower-band softening on welcome hero
        float crestOnly;       // 1.0 = transparent overlay showing only the expanding Bayer-dither crest
        float stepPulse;       // 0..1 brief golden swell/ripple in top band on step transitions
    };

    vertex VertexOut onboardingDitherVertex(uint vid [[vertex_id]]) {
        float2 pos[3] = {
            float2(-1.0, -1.0),
            float2( 3.0, -1.0),
            float2(-1.0,  3.0)
        };
        VertexOut out;
        out.position = float4(pos[vid], 0.0, 1.0);
        return out;
    }

    static inline float hash21(float2 p) {
        p = fract(p * float2(127.1, 311.7));
        p += dot(p, p + 34.12);
        return fract(p.x * p.y);
    }

    static inline float valueNoise(float2 p) {
        float2 i = floor(p);
        float2 f = fract(p);
        float2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash21(i), hash21(i + float2(1.0, 0.0)), u.x),
            mix(hash21(i + float2(0.0, 1.0)), hash21(i + float2(1.0, 1.0)), u.x),
            u.y
        );
    }

    static inline float fbm(float2 p) {
        float v = 0.0;
        float a = 0.52;
        for (int i = 0; i < 3; i++) {
            v += a * valueNoise(p);
            p = p * 2.03 + float2(13.7, -9.2);
            a *= 0.48;
        }
        return v;
    }

    // Classic 4x4 Bayer ordered dither threshold centered in [0.5/16, 15.5/16]
    // Centered thresholds ensure zero/near-zero densities never light up a 1-in-16 dot grid.
    static inline float bayer4x4(int2 cell) {
        const float m[16] = {
             0.5/16.0,  8.5/16.0,  2.5/16.0, 10.5/16.0,
            12.5/16.0,  4.5/16.0, 14.5/16.0,  6.5/16.0,
             3.5/16.0, 11.5/16.0,  1.5/16.0,  9.5/16.0,
            15.5/16.0,  7.5/16.0, 13.5/16.0,  5.5/16.0
        };
        int x = cell.x & 3;
        int y = cell.y & 3;
        return m[y * 4 + x];
    }

    fragment float4 onboardingDitherFragment(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 res = max(u.resolution, float2(1.0));
        float cellSize = max(2.0, round(u.cellSizePt * u.scale));
        int2 cellCoord = int2(floor(in.position.xy / cellSize));
        float2 cellCenter = (float2(cellCoord) + 0.5) * cellSize;
        float2 uv = cellCenter / res;

        float aspect = res.x / res.y;
        float2 p = float2((uv.x - 0.5) * aspect, uv.y - 0.5);

        float t = u.phase;
        float excite = saturate(u.bottomMorph * (0.45 + 0.55 * u.tension));

        // Continuous organic field shared across every slide — never swaps or crossfades
        float2 c1 = float2(sin(t * 0.85) * 0.34, cos(t * 0.62) * 0.28 - 0.08 + u.bottomMorph * 0.28);
        float2 c2 = float2(cos(t * 0.71 + 1.4) * 0.36, sin(t * 0.54 + 0.8) * 0.28 + 0.14 + u.bottomMorph * 0.22);
        float2 c3 = float2(sin(t * 0.48 + 3.1) * 0.28, cos(t * 0.79 + 2.2) * 0.26 - 0.22 + u.bottomMorph * 0.36);

        float b1 = exp(-dot(p - c1, p - c1) * 4.2);
        float b2 = exp(-dot(p - c2, p - c2) * 3.6);
        float b3 = exp(-dot(p - c3, p - c3) * 4.8);

        float2 warp = float2(
            fbm(p * 2.1 + float2(t * 0.42, -t * 0.28)),
            fbm(p * 2.1 + float2(-t * 0.31, t * 0.38) + 4.3)
        );
        float ridge = fbm(p * 2.4 + (warp - 0.5) * (1.35 + excite * 0.45) + float2(0.0, -t * (0.18 + excite * 0.32)));

        float baseField = saturate((0.14 + 0.52 * b1 + 0.44 * b2 + 0.36 * b3 + (ridge - 0.45) * 0.52) * u.intensity);

        // Compute ONE morphed spatial density envelope before Bayer quantization
        // 1) Welcome hero coverage (keeps the brightest point anchored behind the center title at all times)
        float2 heroCenter = float2(0.0, 0.04);
        float centerSpotlight = exp(-dot(p - heroCenter, p - heroCenter) * 4.4);
        float heroEnv = saturate(baseField * (1.0 - smoothstep(0.54, 0.96, uv.y) * u.lowerVignette) + centerSpotlight * 0.62);

        // 2) Top band coverage (retracted high above the title, swells briefly on step transitions)
        float topReach = clamp(u.veilHeight + u.stepPulse * 0.055, 0.14, 0.44);
        float topFalloff = 1.0 - smoothstep(0.02, topReach, uv.y + (ridge - 0.5) * 0.075);
        float pulseWave = sin(uv.y * 22.0 - t * 6.0) * 0.12 * u.stepPulse * topFalloff;
        float topEnv = saturate(topFalloff * (0.48 + 0.76 * baseField + u.stepPulse * 0.24) + pulseWave);

        // 3) Bottom excited coverage when finger touches & pulls track
        float pulse = 0.5 + 0.5 * sin(t * 8.5 + ridge * 5.0);
        float bottomReach = mix(0.24, 0.54, u.tension) + pulse * (0.02 + 0.045 * u.tension);
        float bottomY = 1.0 - uv.y;
        float bottomFalloff = 1.0 - smoothstep(0.01, bottomReach, bottomY + (ridge - 0.5) * (0.09 + 0.05 * u.tension));

        // Radial focus boost around the bottom track / finger anchor
        float2 originUV = u.revealOrigin / res;
        float2 dOrigin = float2((uv.x - originUV.x) * aspect, uv.y - originUV.y);
        float originGlow = exp(-dot(dOrigin, dOrigin) * mix(9.0, 3.6, u.tension)) * (0.38 + 0.52 * u.tension);
        float excitedRipple = sin(length(dOrigin) * 26.0 - t * 11.0) * 0.14 * excite * bottomFalloff;
        float bottomEnv = saturate((bottomFalloff * (0.52 + 0.85 * baseField) + originGlow + excitedRipple) * (1.0 + 0.25 * u.tension));

        // Smoothly morph spatial envelope: Full Hero -> High Top Band -> Excited Bottom
        float slideEnv = mix(heroEnv, topEnv, smoothstep(0.0, 1.0, u.veil));
        float density = mix(slideEnv, bottomEnv, smoothstep(0.0, 1.0, u.bottomMorph));

        // 4) Expanding radial dither reveal after release
        float outAlpha = 1.0;
        if (u.revealProgress > 0.0005) {
            float rev = saturate(u.revealProgress);
            float eased = mix(rev, smoothstep(0.0, 1.0, rev), 0.58);
            float reach = max(1.0, length(max(u.revealOrigin, res - u.revealOrigin)));
            float2 d = (cellCenter - u.revealOrigin) / reach;
            float organic = (ridge - 0.5) * 0.09 + (valueNoise(d * 14.0 - t * 0.9) - 0.5) * 0.03;
            float r = length(d) + organic;
            float front = mix(-0.04, 1.24, eased);
            float distFromFront = r - front;

            // Luminous Bayer-dithered crest sweeping outward along the reveal ring
            float bandWidth = mix(0.11, 0.17, eased);
            float band = distFromFront / bandWidth;
            float crest = exp(-band * band);
            float endFade = 1.0 - smoothstep(0.86, 1.0, rev);
            float waveDensity = saturate(crest * (0.78 + 0.34 * baseField) * endFade);

            // Ahead of the wave: onboarding surface stays opaque (alpha = 1)
            // Behind the wave: dissolves cleanly to transparent (alpha = 0) revealing the browser
            float surfaceAlpha = (u.crestOnly > 0.5) ? 0.0 : (smoothstep(-0.06, 0.07, distFromFront) * endFade);
            float crestAlpha = smoothstep(0.06, 0.22, waveDensity);

            density = (u.crestOnly > 0.5) ? waveDensity : saturate(max(density * surfaceAlpha, waveDensity));
            outAlpha = clamp(max(surfaceAlpha, crestAlpha), 0.0, 1.0);
        } else if (u.crestOnly > 0.5) {
            return float4(0.0);
        }

        if (outAlpha < 0.004) {
            return float4(0.0);
        }

        // Single unified 4x4 Bayer ordered dither quantization
        float threshold = bayer4x4(cellCoord);
        float scaled = saturate(density) * 3.0;
        float idx = clamp(floor(scaled) + (fract(scaled) > threshold ? 1.0 : 0.0), 0.0, 3.0);

        float3 atlasGold = float3(0.980, 0.729, 0.000);
        float3 surface = u.isDark > 0.5 ? float3(0.0, 0.0, 0.0) : float3(1.0, 1.0, 1.0);

        float3 color;
        if (u.isDark > 0.5) {
            float3 heroBase   = mix(float3(0.068, 0.058, 0.038), surface, smoothstep(0.0, 1.0, u.veil));
            float3 bronze     = mix(float3(0.490, 0.310, 0.030), float3(0.390, 0.250, 0.025), u.veil);
            float3 sunlitGold = float3(1.000, 0.885, 0.460);

            color = heroBase;
            if (idx > 2.5) {
                color = sunlitGold;
            } else if (idx > 1.5) {
                color = atlasGold;
            } else if (idx > 0.5) {
                color = bronze;
            }
        } else {
            float3 heroBase  = mix(float3(1.000, 0.976, 0.902), surface, smoothstep(0.0, 1.0, u.veil));
            float3 softCream = mix(float3(1.000, 0.895, 0.480), float3(1.000, 0.945, 0.740), u.veil);
            float3 richAmber = float3(0.880, 0.560, 0.000);

            color = heroBase;
            if (idx > 2.5) {
                color = richAmber;
            } else if (idx > 1.5) {
                color = atlasGold;
            } else if (idx > 0.5) {
                color = softCream;
            }
        }

        // Pure transparent reveal crest: zero black or dark bronze — only luminous golden dither dots over clear alpha
        if (u.crestOnly > 0.5) {
            if (idx < 0.5) {
                return float4(0.0);
            }
            float3 crestColor = (idx > 2.5)
                ? float3(1.000, 0.885, 0.460)
                : ((idx > 1.5) ? atlasGold : float3(0.980, 0.780, 0.180));
            float crestDotAlpha = (idx < 1.5) ? (outAlpha * 0.55) : outAlpha;
            return float4(crestColor, crestDotAlpha);
        }

        // During the reveal crest, keep only the golden dither dots opaque where the surface has dissolved
        if (u.revealProgress > 0.0005 && idx < 0.5) {
            float rev = saturate(u.revealProgress);
            float eased = mix(rev, smoothstep(0.0, 1.0, rev), 0.58);
            float reach = max(1.0, length(max(u.revealOrigin, res - u.revealOrigin)));
            float2 d = (cellCenter - u.revealOrigin) / reach;
            float organic = (ridge - 0.5) * 0.09 + (valueNoise(d * 14.0 - t * 0.9) - 0.5) * 0.03;
            float distFromFront = (length(d) + organic) - mix(-0.04, 1.24, eased);
            float endFade = 1.0 - smoothstep(0.86, 1.0, rev);
            outAlpha = smoothstep(-0.04, 0.06, distFromFront) * endFade;
        }

        return float4(color, outAlpha);
    }
    """
}

/// 120fps GPU Metal moving Bayer-dither backdrop that morphs smoothly between slides,
/// gathers excitedly at the bottom on track touch, and expands radially to reveal the browser.
struct OnboardingDitherBackground: View {
    let veilProgress: Double
    let bottomMorph: Double
    let tension: Double
    let isRevealing: Bool
    let revealOrigin: CGPoint
    var crestOnly: Bool = false
    var stepPulseTrigger: Int = 0
    let settings: OnboardingDebugSettings
    let onRevealComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion || OnboardingDitherPipeline.shared.pipelineState == nil {
            if !crestOnly {
                staticFallback
            }
        } else {
            OnboardingDitherMetalView(
                targetVeil: veilProgress,
                targetBottomMorph: bottomMorph,
                targetTension: tension,
                isRevealing: isRevealing,
                revealOrigin: revealOrigin,
                crestOnly: crestOnly,
                stepPulseTrigger: stepPulseTrigger,
                isDark: colorScheme == .dark,
                cellSize: settings.cellSize,
                speed: settings.speed,
                intensity: settings.intensity,
                veilHeight: settings.veilHeight,
                lowerVignette: settings.lowerVignette,
                onRevealComplete: onRevealComplete
            )
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var staticFallback: some View {
        ZStack {
            if veilProgress < 0.5 {
                (colorScheme == .dark
                    ? Color(red: 0.068, green: 0.058, blue: 0.038)
                    : Color(red: 1.0, green: 0.976, blue: 0.902))
                    .ignoresSafeArea()
                DitherBackdropView(
                    tint: AtlasColors.confirmation,
                    intensity: 1.0,
                    startYFraction: 0.0,
                    cellSize: 4.5,
                    dotsOnly: true
                )
                .ignoresSafeArea()
            } else {
                Color(.systemBackground)
                    .ignoresSafeArea()
                DitherBackdropView(
                    tint: AtlasColors.confirmation,
                    intensity: 0.9,
                    startYFraction: 0.0,
                    cellSize: 4.5,
                    dotsOnly: true
                )
                .scaleEffect(y: -1)
                .frame(maxHeight: .infinity, alignment: .top)
                .mask(
                    LinearGradient(
                        colors: [.black, .black.opacity(0.35), .clear],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.28)
                    )
                )
                .ignoresSafeArea()
            }
        }
        .animation(.easeInOut(duration: 0.35), value: veilProgress)
    }
}

private struct OnboardingDitherMetalView: UIViewRepresentable {
    let targetVeil: Double
    let targetBottomMorph: Double
    let targetTension: Double
    let isRevealing: Bool
    let revealOrigin: CGPoint
    let crestOnly: Bool
    let stepPulseTrigger: Int
    let isDark: Bool
    let cellSize: Double
    let speed: Double
    let intensity: Double
    let veilHeight: Double
    let lowerVignette: Double
    let onRevealComplete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            targetVeil: targetVeil,
            targetBottomMorph: targetBottomMorph,
            targetTension: targetTension,
            isRevealing: isRevealing,
            revealOrigin: revealOrigin,
            crestOnly: crestOnly,
            stepPulseTrigger: stepPulseTrigger,
            isDark: isDark,
            cellSize: cellSize,
            speed: speed,
            intensity: intensity,
            veilHeight: veilHeight,
            lowerVignette: lowerVignette,
            onRevealComplete: onRevealComplete
        )
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = OnboardingDitherPipeline.shared.device
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 120
        view.enableSetNeedsDisplay = false
        view.isUserInteractionEnabled = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        let c = context.coordinator
        c.targetVeil = Float(targetVeil)
        c.targetBottomMorph = Float(targetBottomMorph)
        c.targetTension = Float(targetTension)
        c.revealOrigin = revealOrigin
        c.crestOnly = crestOnly
        if stepPulseTrigger != c.lastStepPulseTrigger {
            c.lastStepPulseTrigger = stepPulseTrigger
            c.stepPulse = 1.0
        }
        c.isDark = isDark
        c.cellSize = Float(cellSize)
        c.speed = Float(speed)
        c.intensity = Float(intensity)
        c.veilHeight = Float(veilHeight)
        c.lowerVignette = Float(lowerVignette)
        c.onRevealComplete = onRevealComplete

        if isRevealing && c.revealStartTime == nil {
            c.revealStartTime = CACurrentMediaTime()
            c.didNotifyRevealComplete = false
        } else if !isRevealing {
            c.revealStartTime = nil
            c.didNotifyRevealComplete = false
        }
    }

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        struct Uniforms {
            var resolution: SIMD2<Float>
            var revealOrigin: SIMD2<Float>
            var phase: Float
            var veil: Float
            var bottomMorph: Float
            var tension: Float
            var revealProgress: Float
            var isDark: Float
            var scale: Float
            var cellSizePt: Float
            var intensity: Float
            var veilHeight: Float
            var lowerVignette: Float
            var crestOnly: Float
            var stepPulse: Float
        }

        var targetVeil: Float
        var targetBottomMorph: Float
        var targetTension: Float
        var revealOrigin: CGPoint
        var crestOnly: Bool
        var lastStepPulseTrigger: Int
        var stepPulse: Float = 0
        var isDark: Bool
        var cellSize: Float
        var speed: Float
        var intensity: Float
        var veilHeight: Float
        var lowerVignette: Float
        var onRevealComplete: () -> Void

        var revealStartTime: CFTimeInterval?
        var didNotifyRevealComplete = false
        private let revealDuration: CFTimeInterval = 1.15

        private var currentVeil: Float
        private var currentBottomMorph: Float
        private var currentTension: Float
        private var phase: Float = 0
        private var lastFrameTime = CACurrentMediaTime()

        init(
            targetVeil: Double,
            targetBottomMorph: Double,
            targetTension: Double,
            isRevealing: Bool,
            revealOrigin: CGPoint,
            crestOnly: Bool,
            stepPulseTrigger: Int,
            isDark: Bool,
            cellSize: Double,
            speed: Double,
            intensity: Double,
            veilHeight: Double,
            lowerVignette: Double,
            onRevealComplete: @escaping () -> Void
        ) {
            self.targetVeil = Float(targetVeil)
            self.currentVeil = Float(targetVeil)
            self.targetBottomMorph = Float(targetBottomMorph)
            self.currentBottomMorph = Float(targetBottomMorph)
            self.targetTension = Float(targetTension)
            self.currentTension = Float(targetTension)
            self.revealOrigin = revealOrigin
            self.crestOnly = crestOnly
            self.lastStepPulseTrigger = stepPulseTrigger
            self.isDark = isDark
            self.cellSize = Float(cellSize)
            self.speed = Float(speed)
            self.intensity = Float(intensity)
            self.veilHeight = Float(veilHeight)
            self.lowerVignette = Float(lowerVignette)
            self.onRevealComplete = onRevealComplete
            if isRevealing {
                self.revealStartTime = CACurrentMediaTime()
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let dt = Float(min(0.05, max(0.001, now - lastFrameTime)))
            lastFrameTime = now

            // Critically-damped smooth morphing at 120Hz
            let veilAlpha = 1.0 - exp(-dt * 6.0)
            currentVeil += (targetVeil - currentVeil) * veilAlpha
            if abs(targetVeil - currentVeil) < 0.001 { currentVeil = targetVeil }

            let morphAlpha = 1.0 - exp(-dt * 7.5)
            currentBottomMorph += (targetBottomMorph - currentBottomMorph) * morphAlpha
            if abs(targetBottomMorph - currentBottomMorph) < 0.001 { currentBottomMorph = targetBottomMorph }

            let tensionAlpha = 1.0 - exp(-dt * 14.0)
            currentTension += (targetTension - currentTension) * tensionAlpha
            if abs(targetTension - currentTension) < 0.001 { currentTension = targetTension }

            // Smooth decay of step transition ripple impulse
            if stepPulse > 0.001 {
                stepPulse *= exp(-dt * 4.8)
                if stepPulse < 0.002 { stepPulse = 0 }
            }

            // Smoothly integrate wave phase so excitement speeds up organically without jumping
            let excitementBoost = 1.0 + currentBottomMorph * (1.2 + currentTension * 2.4) + stepPulse * 0.9
            phase += dt * 0.34 * max(0.05, speed) * excitementBoost

            var revealProgress: Float = 0
            if let start = revealStartTime {
                let raw = min(1.0, max(0.0, (now - start) / revealDuration))
                revealProgress = Float(raw)
                if raw >= 1.0 && !didNotifyRevealComplete {
                    didNotifyRevealComplete = true
                    let callback = onRevealComplete
                    Task { @MainActor in
                        callback()
                    }
                }
            }

            guard let pipelineState = OnboardingDitherPipeline.shared.pipelineState,
                  let commandQueue = OnboardingDitherPipeline.shared.commandQueue,
                  let drawable = view.currentDrawable,
                  let passDesc = view.currentRenderPassDescriptor,
                  let cmd = commandQueue.makeCommandBuffer(),
                  let enc = cmd.makeRenderCommandEncoder(descriptor: passDesc) else { return }

            let scale = Float(max(1.0, view.contentScaleFactor))
            let fallbackOrigin = SIMD2<Float>(
                Float(view.drawableSize.width) * 0.5,
                Float(view.drawableSize.height) * 0.80
            )
            let originPx: SIMD2<Float> = revealOrigin == .zero
                ? fallbackOrigin
                : SIMD2<Float>(Float(revealOrigin.x) * scale, Float(revealOrigin.y) * scale)

            var uniforms = Uniforms(
                resolution: SIMD2<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height)),
                revealOrigin: originPx,
                phase: phase,
                veil: currentVeil,
                bottomMorph: currentBottomMorph,
                tension: currentTension,
                revealProgress: revealProgress,
                isDark: isDark ? 1.0 : 0.0,
                scale: scale,
                cellSizePt: cellSize,
                intensity: intensity,
                veilHeight: veilHeight,
                lowerVignette: lowerVignette,
                crestOnly: crestOnly ? 1.0 : 0.0,
                stepPulse: stepPulse
            )

            enc.setRenderPipelineState(pipelineState)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
            cmd.present(drawable)
            cmd.commit()
        }
    }
}
