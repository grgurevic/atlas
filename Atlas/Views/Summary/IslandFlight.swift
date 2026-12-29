import MetalKit
import SwiftUI

/// Pre-compiled singleton Metal pipeline for the 120fps Genie/Vacuum suction shader into the Dynamic Island.
@MainActor
private final class IslandVacuumPipeline {
    static let shared = IslandVacuumPipeline()

    let device: MTLDevice?
    let commandQueue: MTLCommandQueue?
    let pipelineState: MTLRenderPipelineState?
    let samplerState: MTLSamplerState?

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.commandQueue = dev?.makeCommandQueue()

        guard let dev else {
            self.pipelineState = nil
            self.samplerState = nil
            return
        }

        let samplerDesc = MTLSamplerDescriptor()
        samplerDesc.minFilter = .linear
        samplerDesc.magFilter = .linear
        samplerDesc.sAddressMode = .clampToEdge
        samplerDesc.tAddressMode = .clampToEdge
        self.samplerState = dev.makeSamplerState(descriptor: samplerDesc)

        do {
            let library = try dev.makeLibrary(source: Self.metalSource, options: nil)
            guard let vfn = library.makeFunction(name: "vacuumVertex"),
                  let ffn = library.makeFunction(name: "vacuumFragment") else {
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

    struct VacuumUniforms {
        float2 screenSize;
        float2 drawableSize;
        float4 startRect;   // x, y, w, h in points
        float4 targetRect;  // x, y, w, h in points (tiny 126x37 hardware pill)
        float startRadius;
        float progress;
        float _pad0;
        float _pad1;
    };

    vertex VertexOut vacuumVertex(uint vid [[vertex_id]]) {
        float2 pos[3] = {
            float2(-1.0, -1.0),
            float2( 3.0, -1.0),
            float2(-1.0,  3.0)
        };
        VertexOut out;
        out.position = float4(pos[vid], 0.0, 1.0);
        return out;
    }

    static inline float sdRoundedRect(float2 p, float2 halfSize, float r) {
        float2 q = abs(p) - halfSize + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    fragment float4 vacuumFragment(
        VertexOut in [[stage_in]],
        constant VacuumUniforms &u [[buffer(0)]],
        texture2d<float> snapshot [[texture(0)]],
        sampler linearSampler [[sampler(0)]]
    ) {
        float2 pos = (in.position.xy / max(u.drawableSize, float2(1.0))) * u.screenSize;
        float p = clamp(u.progress, 0.0, 1.0);

        // Ballot-box slot sits right through the center of the tiny 126x37pt Dynamic Island pill.
        float slotCenterX = u.targetRect.x + u.targetRect.z * 0.5;
        float slotY = u.targetRect.y + u.targetRect.w * 0.52;
        float slotHalfW = u.targetRect.z * 0.42;

        // Hard ballot-box slot clip: anything above the slit has already slid inside the Island!
        if (pos.y < slotY) {
            return float4(0.0);
        }

        // Paper slides upward straight through the ballot-box slot (top enters first, bottom follows).
        float pSlide = p * p * (3.0 - 2.0 * p);
        float startTop = u.startRect.y;
        float startH = max(1.0, u.startRect.w);
        float travelDistance = (startTop + startH) - slotY;
        float paperTop = startTop - pSlide * travelDistance;
        float paperBottom = paperTop + startH;

        if (pos.y > paperBottom + 2.0) {
            return float4(0.0);
        }

        float v = clamp((pos.y - paperTop) / startH, 0.0, 1.0);

        // Smooth paper taper into the ballot-box slot width as rows approach the slit (no round circle!).
        float distFromSlot = max(0.0, pos.y - slotY);
        float nearSlot = 1.0 - smoothstep(0.0, max(160.0, u.screenSize.y * 0.42), distFromSlot);
        float pinchT = clamp(pSlide * 0.72 + nearSlot * pSlide * 0.58, 0.0, 1.0);
        float pinch = pinchT * pinchT * (3.0 - 2.0 * pinchT);

        float startCenterX = u.startRect.x + u.startRect.z * 0.5;
        float startHalfW = max(1.0, u.startRect.z * 0.5);
        float rowCenterX = mix(startCenterX, slotCenterX, pinch);
        float curHalfW = mix(startHalfW, slotHalfW, pinch);
        float dx = pos.x - rowCenterX;

        if (abs(dx) > curHalfW + 2.0) {
            return float4(0.0);
        }

        float uCoord = clamp(0.5 + dx / max(1.0, curHalfW * 2.0), 0.0, 1.0);

        // Keep crisp paper corners (never collapses into a giant black circle).
        float cornerR = mix(u.startRadius, 12.0, pinch);
        float2 localP = float2(dx, pos.y - (paperTop + startH * 0.5));
        float dist = sdRoundedRect(localP, float2(curHalfW, startH * 0.5), min(cornerR, curHalfW));
        float shapeAlpha = 1.0 - smoothstep(-1.0, 1.2, dist);
        if (shapeAlpha <= 0.001) {
            return float4(0.0);
        }

        // 7-tap upward directional motion blur accelerating as the sheet slides into the slot.
        float blurStrength = smoothstep(0.05, 0.65, p) * (0.45 + 0.55 * nearSlot);
        float blurV = blurStrength * 0.055;
        float blurU = blurStrength * 0.012 * (uCoord - 0.5);

        const float weights[7] = { 0.06, 0.12, 0.19, 0.26, 0.19, 0.12, 0.06 };
        const float offsets[7] = { -1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0 };

        float4 acc = float4(0.0);
        for (int i = 0; i < 7; i++) {
            float2 uv = float2(
                clamp(uCoord + offsets[i] * blurU, 0.001, 0.999),
                clamp(v + offsets[i] * blurV, 0.001, 0.999)
            );
            acc += snapshot.sample(linearSampler, uv) * weights[i];
        }

        // Clean fade right at the ballot-box slit (no dark horizontal bar)
        float slitEdge = smoothstep(0.0, 6.0, distFromSlot);

        return float4(acc.rgb, acc.a * shapeAlpha * slitEdge);
    }
    """
}

private struct VacuumUniforms {
    var screenSize: SIMD2<Float>
    var drawableSize: SIMD2<Float>
    var startRect: SIMD4<Float>
    var targetRect: SIMD4<Float>
    var startRadius: Float
    var progress: Float
    var pad0: Float = 0
    var pad1: Float = 0
}

struct IslandFlight: View {
    let image: UIImage
    let initialScale: CGFloat
    let debug: DebugSettings
    let completion: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let layout = IslandLayout(proxy, debug: debug)
            let screen = layout.screen
            let inset = min(screen.width, screen.height) * (1 - initialScale) / 2
            let start = CGRect(
                x: inset,
                y: inset,
                width: screen.width - 2 * inset,
                height: screen.height - 2 * inset
            )
            let target = CGRect(
                x: layout.hardwareRect.minX - screen.minX,
                y: layout.hardwareRect.minY - screen.minY,
                width: layout.hardwareRect.width,
                height: layout.hardwareRect.height
            )
            let startRadius = max(8, layout.displayCornerRadius - inset)

            if reduceMotion {
                Color.clear
                    .onAppear { completion() }
            } else {
                IslandVacuumMetalView(
                    image: image,
                    screenSize: screen.size,
                    startRect: start,
                    targetRect: target,
                    startRadius: startRadius,
                    completion: completion
                )
                .frame(width: screen.width, height: screen.height)
                .position(x: screen.midX, y: screen.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct IslandVacuumMetalView: UIViewRepresentable {
    let image: UIImage
    let screenSize: CGSize
    let startRect: CGRect
    let targetRect: CGRect
    let startRadius: CGFloat
    let completion: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            image: image,
            screenSize: screenSize,
            startRect: startRect,
            targetRect: targetRect,
            startRadius: startRadius,
            completion: completion
        )
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: IslandVacuumPipeline.shared.device)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 120
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.screenSize = screenSize
        context.coordinator.startRect = startRect
        context.coordinator.targetRect = targetRect
        context.coordinator.startRadius = startRadius
    }

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        var screenSize: CGSize
        var startRect: CGRect
        var targetRect: CGRect
        var startRadius: CGFloat
        private let completion: () -> Void
        private let texture: MTLTexture?
        private let startTime: CFTimeInterval
        private let duration: CFTimeInterval = 0.46
        private var finished = false

        init(
            image: UIImage,
            screenSize: CGSize,
            startRect: CGRect,
            targetRect: CGRect,
            startRadius: CGFloat,
            completion: @escaping () -> Void
        ) {
            self.screenSize = screenSize
            self.startRect = startRect
            self.targetRect = targetRect
            self.startRadius = startRadius
            self.completion = completion
            self.startTime = CACurrentMediaTime()

            if let device = IslandVacuumPipeline.shared.device, let cgImage = image.cgImage {
                self.texture = Self.makeTexture(from: cgImage, device: device)
            } else {
                self.texture = nil
            }
        }

        private static func makeTexture(from cgImage: CGImage, device: MTLDevice) -> MTLTexture? {
            let width = cgImage.width
            let height = cgImage.height
            guard width > 0, height > 0 else { return nil }
            let bytesPerRow = width * 4
            var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
            guard let context = CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return nil }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: width,
                height: height,
                mipmapped: false
            )
            desc.storageMode = .shared
            desc.usage = .shaderRead
            guard let tex = device.makeTexture(descriptor: desc) else { return nil }
            tex.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: pixels,
                bytesPerRow: bytesPerRow
            )
            return tex
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let elapsed = CACurrentMediaTime() - startTime
            let rawT = min(1.0, max(0.0, elapsed / duration))
            // Smooth ease-in-out curve for fluid vacuum acceleration into the tiny Island
            let easedT = rawT < 0.5
                ? 2.0 * rawT * rawT
                : 1.0 - pow(-2.0 * rawT + 2.0, 2.0) / 2.0

            if let pipeline = IslandVacuumPipeline.shared.pipelineState,
               let queue = IslandVacuumPipeline.shared.commandQueue,
               let sampler = IslandVacuumPipeline.shared.samplerState,
               let texture,
               let drawable = view.currentDrawable,
               let pass = view.currentRenderPassDescriptor,
               let commandBuffer = queue.makeCommandBuffer(),
               let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) {
                var uniforms = VacuumUniforms(
                    screenSize: SIMD2(Float(max(1, screenSize.width)), Float(max(1, screenSize.height))),
                    drawableSize: SIMD2(Float(max(1, view.drawableSize.width)), Float(max(1, view.drawableSize.height))),
                    startRect: SIMD4(Float(startRect.minX), Float(startRect.minY), Float(startRect.width), Float(startRect.height)),
                    targetRect: SIMD4(Float(targetRect.minX), Float(targetRect.minY), Float(targetRect.width), Float(targetRect.height)),
                    startRadius: Float(startRadius),
                    progress: Float(easedT)
                )
                encoder.setRenderPipelineState(pipeline)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<VacuumUniforms>.stride, index: 0)
                encoder.setFragmentTexture(texture, index: 0)
                encoder.setFragmentSamplerState(sampler, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                encoder.endEncoding()
                commandBuffer.present(drawable)
                commandBuffer.commit()
            }

            if rawT >= 1.0 && !finished {
                finished = true
                view.isPaused = true
                completion()
            }
        }
    }
}
