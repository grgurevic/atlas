import MetalKit
import SwiftUI

/// Pre-compiled singleton Metal pipeline so Summary opens with zero shader compilation lag.
@MainActor
final class SummaryMetalPipeline {
    static let shared = SummaryMetalPipeline()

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
            guard let vfn = library.makeFunction(name: "summaryVertex"),
                  let ffn = library.makeFunction(name: "summaryFragment") else {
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
        float2 origin;
        float progress;
        float time;
        float isDark;
        float scale;
    };

    vertex VertexOut summaryVertex(uint vid [[vertex_id]]) {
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

    fragment float4 summaryFragment(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 pixelPos = in.position.xy;
        float2 res = max(u.resolution, float2(1.0));
        // Measure the sweep in viewport units, from the actual thumbnail to the far corner.
        float cell = 3.5 * u.scale;
        float2 center = (floor(pixelPos / cell) + 0.5) * cell;
        float reach = max(1.0, length(max(u.origin, res - u.origin)));
        float2 d = (center - u.origin) / reach;
        float n = valueNoise(d * 6.0 + float2(u.time * 0.26, -u.time * 0.34));
        float fine = valueNoise(d * 19.0 - u.time * 0.25);
        float r = length(d) + (n - 0.5) * 0.085 + (fine - 0.5) * 0.025;
        float t = saturate(u.progress);
        float eased = mix(t, smoothstep(0.0, 1.0, t), 0.55);
        float distFromRing = r - mix(-0.035, 1.18, eased);
        float3 paper = u.isDark > 0.5 ? float3(0.0) : float3(1.0);
        float endFade = 1.0 - smoothstep(0.86, 1.0, t);
        float veilAlpha = smoothstep(-0.1, 0.09, distFromRing) * endFade;

        // A refracted lattice separates into warm and cool edges near the wave front.
        float2 radial = d / max(length(d), 0.0001);
        float band = distFromRing / mix(0.115, 0.18, eased);
        float crest = exp(-band * band);
        float tail = band + 1.48;
        float echo = exp(-tail * tail * 8.0) * 0.24;
        float intensity = saturate((crest + echo) * (0.66 + 0.24 * n + 0.12 * fine) * endFade);
        float ripple = sin(12.0 * band + fine * 2.0) * intensity * 0.15;
        float2 lattice = pixelPos / cell + radial * ripple;
        float2 split = radial * intensity * (0.12 + 0.13 * fine);
        float3 distances = float3(length(fract(lattice - split) - 0.5),
                                  length(fract(lattice) - 0.5),
                                  length(fract(lattice + split) - 0.5));
        float aa = 0.8 / max(cell, 1.0);
        float radius = 0.43 * intensity;
        float3 channels = (1.0 - smoothstep(float3(radius - aa), float3(radius + aa), distances))
                        * smoothstep(0.025, 0.18, intensity);
        float dotAlpha = max(channels.r, max(channels.g, channels.b));
        float core = min(channels.r, min(channels.g, channels.b));
        float3 gold = float3(250.0, 186.0, 0.0) / 255.0;
        float3 fringe = mix(float3(0.25, 0.84, 1.0), float3(1.0, 0.28, 0.36),
                            saturate(0.5 + 0.5 * (channels.r - channels.b)));
        float3 dotColor = mix(fringe, gold, saturate(core + 0.38 * channels.g));
        float glint = pow(saturate(hash21(center / cell)), 16.0) * crest;
        dotColor = mix(dotColor, float3(1.0, 0.98, 0.82), glint * 0.9);

        float outAlpha = clamp(max(veilAlpha, dotAlpha), 0.0, 1.0);
        if (outAlpha < 0.003) {
            return float4(0.0);
        }
        float3 outRGB = mix(paper, dotColor, clamp(dotAlpha / max(outAlpha, 0.001), 0.0, 1.0));
        return float4(outRGB, outAlpha);
    }
    """
}

/// 120fps GPU Metal radial halftone ripple overlay for PageSummaryView.
struct SummaryWaveMetalView: UIViewRepresentable {
    let isDark: Bool
    let origin: CGPoint
    let onComplete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isDark: isDark, origin: origin, onComplete: onComplete)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = SummaryMetalPipeline.shared.device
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
        context.coordinator.isDark = isDark
        context.coordinator.origin = origin
    }

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        struct Uniforms {
            var resolution: SIMD2<Float>
            var origin: SIMD2<Float>
            var progress: Float
            var time: Float
            var isDark: Float
            var scale: Float
        }

        var origin: CGPoint
        var isDark: Bool
        private let onComplete: () -> Void
        private let startTime = CACurrentMediaTime()
        private let duration: CFTimeInterval = 1.65
        private var didNotifyComplete = false

        init(isDark: Bool, origin: CGPoint, onComplete: @escaping () -> Void) {
            self.origin = origin
            self.isDark = isDark
            self.onComplete = onComplete
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let elapsed = CACurrentMediaTime() - startTime
            let raw = min(1.0, max(0.0, elapsed / duration))

            if raw >= 1.0 {
                view.isPaused = true
                if !didNotifyComplete {
                    didNotifyComplete = true
                    onComplete()
                }
                return
            }

            guard let pipelineState = SummaryMetalPipeline.shared.pipelineState,
                  let commandQueue = SummaryMetalPipeline.shared.commandQueue,
                  let drawable = view.currentDrawable,
                  let passDesc = view.currentRenderPassDescriptor,
                  let cmd = commandQueue.makeCommandBuffer(),
                  let enc = cmd.makeRenderCommandEncoder(descriptor: passDesc) else { return }

            var uniforms = Uniforms(
                resolution: SIMD2<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height)),
                origin: SIMD2(Float(origin.x), Float(origin.y)) * Float(view.contentScaleFactor),
                progress: Float(raw),
                time: Float(elapsed),
                isDark: isDark ? 1.0 : 0.0,
                scale: Float(max(1.0, view.contentScaleFactor))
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
