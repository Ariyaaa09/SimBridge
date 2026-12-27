import MetalKit
import SwiftUI
import UIKit

/// The moving backgrounds of a conversation, drawn by the graphics chip: clouds that drift, light on water, an aurora.
/// Compiled when first needed: no Metal file in the project, so no Metal toolchain on the Mac that builds it.
final class ChatScenes {
    /// Nil where there is no Metal: the scene's colours are shown as a gradient then.
    static let shared = ChatScenes()

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private static let start = CACurrentMediaTime()

    struct Look {
        /// Four colours of the ground from top to bottom, then two of what moves over it.
        var c: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
        /// Which scene, the time, height by width, how much of it.
        var info: SIMD4<Float>
        var stars: SIMD4<Float>
    }

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.source, options: nil) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "corners"); d.fragmentFunction = library.makeFunction(name: "scene")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: d) else { return nil }
        self.device = device; self.queue = queue; self.pipeline = pipeline
    }

    /// Seconds for the scenes: all of them move on together, and a still one is taken at a good moment.
    static func now(still: Bool) -> Float { still ? 75 : 75 + Float(CACurrentMediaTime() - start) }

    private func encode(_ scene: ChatBackground.Scene, _ pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer, shape: Float, time: Float) {
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        func c(_ i: Int) -> SIMD4<Float> {
            let v = i < scene.colors.count ? scene.colors[i] : 0
            return SIMD4(Float((v >> 16) & 255) / 255, Float((v >> 8) & 255) / 255, Float(v & 255) / 255, 1)
        }
        let kind: Float = scene.kind == .sky ? 0 : scene.kind == .water ? 1 : 2
        var look = Look(c: (c(0), c(1), c(2), c(3), c(4), c(5)), info: SIMD4(kind, time, shape, scene.amount), stars: SIMD4(scene.stars, 0, 0, 0))
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&look, length: MemoryLayout<Look>.stride, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    func draw(_ scene: ChatBackground.Scene, in view: MTKView, still: Bool) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let buffer = queue.makeCommandBuffer() else { return }
        encode(scene, pass, buffer, shape: Float(view.drawableSize.height / max(view.drawableSize.width, 1)), time: Self.now(still: still))
        buffer.present(drawable)
        buffer.commit()
    }

    /// One picture of it, for the choice of backgrounds.
    func still(_ scene: ChatBackground.Scene, width: Int, height: Int) -> UIImage? {
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        t.usage = [.renderTarget, .shaderRead]; t.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: t), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture; pass.colorAttachments[0].loadAction = .dontCare; pass.colorAttachments[0].storeAction = .store
        encode(scene, pass, buffer, shape: Float(height) / Float(width), time: Self.now(still: true))
        buffer.commit(); buffer.waitUntilCompleted()
        guard buffer.status == .completed else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let data = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: PosterLayers.p3,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                               provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static let source = #"""
#include <metal_stdlib>
using namespace metal;
struct Place { float4 at [[position]]; float2 uv; };
struct Look { float4 c[6]; float4 info; float4 stars; };
static float hash21(float2 p) {
    uint h = uint(int(p.x)) * 374761393u + uint(int(p.y)) * 668265263u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return float((h ^ (h >> 16)) & 0xffffffu) / 16777216.0f;
}
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * f * (f * (f * 6.0f - 15.0f) + 10.0f);
    float a = hash21(i), b = hash21(i + float2(1.0f, 0.0f)), c = hash21(i + float2(0.0f, 1.0f)), d = hash21(i + float2(1.0f, 1.0f));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
static float fbm(float2 p, int n) {
    float v = 0.0f, a = 0.5f;
    for (int i = 0; i < n; i++) {
        v += a * noise(p);
        p = float2(1.6f * p.x + 1.2f * p.y, -1.2f * p.x + 1.6f * p.y) + 3.7f;
        a *= 0.5f;
    }
    return v;
}
static float3 fade4(float3 a, float3 b, float3 c, float3 d, float t) {
    float3 r = mix(a, b, smoothstep(0.0f, 0.36f, t));
    r = mix(r, c, smoothstep(0.3f, 0.7f, t));
    return mix(r, d, smoothstep(0.66f, 1.0f, t));
}

// uv: 0...1 from the top left corner. s: height divided by width.
static float3 sky(float2 uv, float s, float t, float3 a, float3 b, float3 c, float3 d, float3 lit, float3 shade, float cover, float stars) {
    float3 col = fade4(a, b, c, d, uv.y);
    if (stars > 0.0f) {
        float2 g = float2(uv.x, uv.y * s) * 34.0f;
        float2 id = floor(g), f = fract(g) - 0.5f;
        float h = hash21(id);
        float2 o = float2(hash21(id + 71.0f), hash21(id + 33.0f)) * 0.7f - 0.35f;
        float r = length(f - o), on = step(0.86f, h);
        float tw = 0.65f + 0.35f * sin(t * 0.9f + h * 60.0f);
        col += float3(0.9f, 0.94f, 1.0f) * on * tw * stars * smoothstep(0.075f, 0.0f, r) * (0.35f + 0.65f * hash21(id + 17.0f)) * (1.0f - 0.75f * uv.y);
    }
    // Clouds lie flat and grow towards the top, as if seen from below.
    float depth = 1.0f / (0.55f + 0.6f * (1.0f - uv.y));
    float2 p = float2((uv.x - 0.5f) * depth * 1.5f + 3.0f, uv.y * s * 1.25f) + float2(t * 0.011f, 0.0f);
    float2 warp = float2(fbm(p * 1.1f + 4.0f, 3), fbm(p * 1.1f + 9.2f, 3)) - 0.5f;
    float2 q = p * float2(1.25f, 2.1f) + warp * 0.55f + float2(t * 0.005f, 0.0f);
    float n = fbm(q, 6), big = fbm(q, 4), up = fbm(q + float2(0.07f, -0.16f), 4);
    float m = smoothstep(1.0f - cover, 1.0f - cover + 0.3f, n);
    float light = smoothstep(-0.16f, 0.14f, big - up);
    float3 cl = mix(shade, lit, light * 0.8f + 0.2f * (1.0f - m));
    return mix(col, cl, m * (0.92f - 0.2f * uv.y));
}

// Distance to the nearest edge between moving cells: light bent by waves gathers along such lines.
static float cells(float2 p, float t) {
    float2 i = floor(p), f = p - i;
    float a = 9.0f, b = 9.0f;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        float2 g = float2(float(x), float(y)), id = i + g;
        float h = hash21(id) * 6.2831853f, k = hash21(id + 57.0f) * 6.2831853f;
        float2 r = g + 0.5f + 0.42f * float2(sin(t + h), cos(t * 0.83f + k)) - f;
        float d = length(r);
        if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
    }
    return b - a;
}
static float3 water(float2 uv, float s, float t, float3 a, float3 b, float3 c, float3 d, float3 lit, float amount) {
    float2 p = float2(uv.x, uv.y * s);
    float2 sway = float2(fbm(p * 2.6f + float2(t * 0.05f, 2.0f), 3), fbm(p * 2.6f + float2(5.0f, 7.0f - t * 0.045f), 3)) - 0.5f;
    float3 col = fade4(a, b, c, d, clamp(uv.y + sway.x * 0.16f, 0.0f, 1.0f));
    // The ripples of the sand below.
    float sand = sin(p.y * 30.0f + fbm(p * float2(2.0f, 5.0f) + 3.0f, 3) * 10.0f + sway.y * 5.0f);
    col *= 1.0f + 0.02f * sand;
    float2 w = p + sway * 0.34f;
    float one = exp(-cells(w * 4.2f, t * 0.35f) * 9.0f), two = exp(-cells(w * 5.6f + 13.0f, t * 0.42f + 4.0f) * 8.0f);
    float soft = exp(-cells(w * 2.3f + 31.0f, t * 0.25f) * 4.0f);
    float broad = smoothstep(0.25f, 0.75f, fbm(p * 1.4f + float2(9.0f - t * 0.03f, 1.0f), 3));
    float q = (one * 0.75f + two * 0.5f + one * two * 1.2f) * (0.3f + 0.7f * soft) * (0.35f + 0.9f * broad) + soft * 0.12f;
    return col + lit * q * amount;
}

static float3 aurora(float2 uv, float s, float t, float3 a, float3 d, float3 low, float3 mid, float3 high, float amount) {
    float3 col = mix(a, d, smoothstep(0.0f, 1.0f, uv.y));
    float2 g = float2(uv.x, uv.y * s) * 36.0f;
    float2 id = floor(g), f = fract(g) - 0.5f;
    float h = hash21(id);
    float2 o = float2(hash21(id + 71.0f), hash21(id + 33.0f)) * 0.7f - 0.35f;
    col += step(0.88f, h) * smoothstep(0.07f, 0.0f, length(f - o)) * (0.2f + 0.6f * hash21(id + 17.0f)) * (0.7f + 0.3f * sin(t + h * 50.0f));
    // Three curtains behind each other; each has a bright foot and rays that thin out upwards.
    for (int i = 0; i < 3; i++) {
        float k = float(i), x = uv.x * (1.15f + 0.35f * k) + k * 3.1f;
        float foot = 0.52f + 0.13f * k + 0.17f * (noise(float2(x * 1.5f + t * 0.035f, k * 7.0f + t * 0.02f)) - 0.5f) * 2.0f
                   + 0.045f * sin(x * 5.0f + t * 0.11f + k);
        float up = foot - uv.y;                        // above the foot > 0
        float rays = 0.45f + 0.55f * noise(float2(x * 15.0f + 1.4f * noise(float2(x * 3.0f, t * 0.06f)), t * 0.12f + k * 9.0f))
                   * (0.7f + 0.6f * noise(float2(x * 46.0f, t * 0.2f + k)));
        float tall = 0.26f + 0.16f * noise(float2(x * 2.0f + 11.0f, t * 0.05f + k));
        float glow = smoothstep(-0.035f, 0.02f, up) * exp(-max(up, 0.0f) / tall * 1.9f) * rays;
        float part = 0.35f + 0.9f * noise(float2(x * 1.1f - t * 0.03f, 20.0f + k * 5.0f));
        float3 tone = mix(low, mix(mid, high, smoothstep(0.35f, 1.0f, up / tall)), smoothstep(0.0f, 0.55f, up / tall));
        col += tone * glow * part * amount * (1.0f - 0.22f * k);
    }
    return col;
}

vertex Place corners(uint i [[vertex_id]]) {
    float2 p = float2(float((i << 1) & 2), float(i & 2));
    Place o;
    o.at = float4(p.x * 2.0f - 1.0f, 1.0f - p.y * 2.0f, 0.0f, 1.0f);
    o.uv = p;
    return o;
}
fragment float4 scene(Place in [[stage_in]], constant Look &l [[buffer(0)]]) {
    float3 a = l.c[0].xyz, b = l.c[1].xyz, c = l.c[2].xyz, d = l.c[3].xyz, e = l.c[4].xyz, f = l.c[5].xyz;
    float t = l.info.y, s = l.info.z, amount = l.info.w;
    float3 o;
    if (l.info.x < 0.5f) { o = sky(in.uv, s, t, a, b, c, d, e, f, amount, l.stars.x); }
    else if (l.info.x < 1.5f) { o = water(in.uv, s, t, a, b, c, d, e, amount); }
    else { o = aurora(in.uv, s, t, a, b, c, d, e, amount); }
    // A grain too fine to see: without it a slow fade shows stripes.
    o += (hash21(floor(in.at.xy)) - 0.5f) / 255.0f;
    return float4(clamp(o, 0.0f, 1.0f), 1.0f);
}
"""#
}

/// A scene that moves, slowly and with little work: 24 pictures a second at half the screen's points, none while the app
/// is not in front, and a still one with Reduce Motion or Low Power Mode.
struct MovingScene: UIViewRepresentable {
    let scene: ChatBackground.Scene
    var moving = true

    func makeUIView(context: Context) -> SceneMTKView { SceneMTKView(scene: scene) }
    func updateUIView(_ v: SceneMTKView, context: Context) { v.scene = scene; v.moving = moving; v.settle() }
}

final class SceneMTKView: MTKView, MTKViewDelegate {
    var scene: ChatBackground.Scene { didSet { if scene != oldValue { setNeedsDisplay() } } }
    var moving = true
    private var still = true

    init(scene: ChatBackground.Scene) {
        self.scene = scene
        super.init(frame: .zero, device: ChatScenes.shared?.device)
        colorPixelFormat = .bgra8Unorm
        (layer as? CAMetalLayer)?.colorspace = PosterLayers.p3
        autoResizeDrawable = false
        preferredFramesPerSecond = 24
        isUserInteractionEnabled = false
        delegate = self
        let n = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     UIAccessibility.reduceMotionStatusDidChangeNotification, .NSProcessInfoPowerStateDidChange] {
            n.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        settle()
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not from a nib") }

    @objc private func changed(_ n: Notification) {
        if n.name == UIApplication.willResignActiveNotification || n.name == UIApplication.didEnterBackgroundNotification { isPaused = true; return }
        DispatchQueue.main.async { self.settle() }   // the power state's news comes on another thread
    }

    func settle() {
        still = !moving || UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-TetherDemoNoAnimations") { still = true }
        #endif
        enableSetNeedsDisplay = still
        isPaused = still || UIApplication.shared.applicationState == .background || window == nil
        if still { setNeedsDisplay() }
    }

    override func didMoveToWindow() { super.didMoveToWindow(); settle() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = CGSize(width: (bounds.width * 1.5).rounded(), height: (bounds.height * 1.5).rounded())
        if size.width > 0, size.height > 0, size != drawableSize { drawableSize = size; setNeedsDisplay() }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) { ChatScenes.shared?.draw(scene, in: self, still: still) }
}
