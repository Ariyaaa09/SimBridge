import MetalKit
import SwiftUI
import UIKit

/// The moving backgrounds of a conversation, drawn by the graphics chip: clouds that drift, water, an aurora, silk.
/// Compiled when first needed: no Metal file in the project, so no Metal toolchain on the Mac that builds it.
final class ChatScenes {
    /// Nil where there is no Metal: the scene's colours are shown as a gradient then.
    static let shared = ChatScenes()

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private static let start = CACurrentMediaTime()

    struct Look {
        var c: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
        var set: SIMD4<Float>
        /// Which scene, the time, height by width.
        var info: SIMD4<Float>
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
    static func now(still: Bool) -> Float { still ? 300 : 300 + Float(CACurrentMediaTime() - start) }

    private func encode(_ scene: ChatBackground.Scene, _ pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer, shape: Float, time: Float) {
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let k = scene.colors
        var look = Look(c: (k[0], k[1], k[2], k[3], k[4], k[5], k[6], k[7]), set: scene.set, info: SIMD4(Float(scene.drawing.rawValue), time, shape, 0))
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

    private let stills = NSCache<NSString, UIImage>()

    /// One picture of it, for the choice of backgrounds; kept, as the page is opened again and again.
    func thumb(_ scene: ChatBackground.Scene, width: Int, height: Int) -> UIImage? {
        let key = "\(scene.hashValue) \(width) \(height)" as NSString
        if let there = stills.object(forKey: key) { return there }
        let made = still(scene, width: width, height: height)
        if let made { stills.setObject(made, forKey: key) }
        return made
    }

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
struct Look { float4 c[8]; float4 set; float4 info; };
// The moving backgrounds of a conversation: sky, water and aurora. Plain Metal, also valid for clang's vector types.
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
// The ground: six colours at equal distances from the top to the bottom, without a kink between them.
static float3 ground(thread const float3 *c, float y) {
    float t = clamp(y, 0.0f, 0.9999f) * 5.0f;
    int i = int(t);
    float f = t - float(i);
    return mix(c[i], c[i + 1], f * f * (3.0f - 2.0f * f));
}
static float star(float2 p, float t, float many) {
    float2 g = p * 26.0f, id = floor(g), f = fract(g) - 0.5f;
    float h = hash21(id);
    float2 o = float2(hash21(id + 71.0f), hash21(id + 33.0f)) * 0.7f - 0.35f;
    float big = hash21(id + 17.0f);
    return step(1.0f - 0.16f * many, h) * smoothstep(0.03f + 0.05f * big, 0.0f, length(f - o)) * (0.25f + 0.75f * big) * (0.7f + 0.3f * sin(t * 0.8f + h * 60.0f));
}

// uv: 0...1 from the top left corner. s: height divided by width. set: how much cloud, stars, where the light is, seed.
static float3 sky(float2 uv, float s, float t, thread const float3 *c, float4 set) {
    float3 col = ground(c, uv.y);
    float2 p = float2(uv.x, uv.y * s) + set.w;
    if (set.y > 0.0f) { col += float3(0.9f, 0.94f, 1.0f) * star(p, t, set.y) * (1.0f - 0.8f * uv.y); }
    // Banks of cloud: long and flat, more of them at some heights, open sky between them.
    float bank = smoothstep(0.30f, 0.56f, fbm(float2(p.x * 0.45f - t * 0.004f, p.y * 1.9f), 3));
    float2 warp = float2(fbm(p * float2(1.3f, 2.6f) + 4.0f + t * 0.006f, 3), fbm(p * float2(1.3f, 2.6f) + 19.0f, 3)) - 0.5f;
    float2 q = float2(p.x * 1.55f - t * 0.014f, p.y * 4.3f) + warp * float2(0.9f, 1.3f);
    float n = fbm(q, 6), big = fbm(q, 3), up = fbm(q + float2(0.06f, 0.42f * set.z), 3);
    float want = 0.80f - set.x * (0.10f + 0.40f * bank);
    float m = smoothstep(want, want + 0.30f, n + 0.22f * (big - 0.5f));
    m = m * (0.55f + 0.45f * bank);
    float light = smoothstep(-0.20f, 0.20f, (up - big) + 0.5f * (n - big));
    return mix(col, mix(c[7], c[6], light), m * 0.93f);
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

// Clear water over sand, seen from above: the light gathers in a net.
static float3 pool(float2 uv, float s, float t, thread const float3 *c, float4 set) {
    float2 p = float2(uv.x, uv.y * s);
    float2 sway = float2(fbm(p * 2.6f + float2(t * 0.05f, 2.0f), 3), fbm(p * 2.6f + float2(5.0f, 7.0f - t * 0.045f), 3)) - 0.5f;
    float3 col = ground(c, uv.y + sway.x * 0.16f);
    float2 w = p + sway * 0.34f;
    float one = exp(-cells(w * 4.2f, t * 0.35f) * 9.0f), two = exp(-cells(w * 5.6f + 13.0f, t * 0.42f + 4.0f) * 8.0f);
    float soft = exp(-cells(w * 2.3f + 31.0f, t * 0.25f) * 4.0f);
    float broad = smoothstep(0.25f, 0.75f, fbm(p * 1.4f + float2(9.0f - t * 0.03f, 1.0f), 3));
    return col + c[6] * ((one * 0.75f + two * 0.5f + one * two * 1.2f) * (0.3f + 0.7f * soft) * (0.35f + 0.9f * broad) + soft * 0.12f) * set.x;
}

// The surface of a lake up to its far shore: long crests, closer together the further away.
static float crest(float2 p, float sharp) {
    float n = noise(p) * 0.72f + noise(p * 2.03f + 7.0f) * 0.28f;
    return pow(max(1.0f - fabs(2.0f * n - 1.0f), 0.0f), sharp);
}
static float3 water(float2 uv, float s, float t, thread const float3 *c, float4 set) {
    float d = 0.13f + uv.y * 0.98f, far = 1.0f / d;
    float x = (uv.x - 0.5f) * (0.5f + 0.32f * far);
    float v = log(d) * 5.2f;
    float lean = (uv.x - 0.5f) * smoothstep(0.05f, 1.0f, uv.y);
    float swell = (fbm(float2(x * 0.7f + t * 0.025f, v * 0.5f - t * 0.045f), 2) - 0.5f) * 1.5f;
    float2 a = float2(x * 0.42f + t * 0.03f, v * 1.55f + lean * 1.7f + swell - t * 0.09f);
    float2 b = float2(x * 0.75f - t * 0.035f + 9.0f, v * 2.9f + lean * 2.4f + swell * 1.3f - t * 0.13f);
    float one = crest(a, 9.0f), two = crest(b, 7.0f), broad = crest(a * float2(0.7f, 0.5f) + 21.0f, 2.0f);
    float near = smoothstep(0.08f, 0.55f, uv.y);
    float3 col = ground(c, uv.y + (broad - 0.4f) * 0.07f);
    col *= 0.90f + 0.17f * broad;
    float patchy = smoothstep(0.22f, 0.78f, noise(float2(x * 1.1f + 3.0f + t * 0.02f, v * 0.7f + t * 0.05f)));
    float shine = (one * (0.18f + 0.42f * near) + two * 0.20f) * (0.25f + 0.95f * patchy) + broad * 0.12f;
    col = mix(col, c[6], clamp(shine * set.x, 0.0f, 1.0f));
    // Fine ripples, and the sun broken into its colours here and there.
    float grain = noise(float2(uv.x * 120.0f + swell * 9.0f, uv.y * s * 170.0f - t * 1.2f)) - 0.5f;
    col += grain * 0.028f * near;
    float spark = smoothstep(0.74f, 0.95f, noise(float2(uv.x * 9.0f + 5.0f, uv.y * s * 13.0f - t * 0.12f))) * one * near;
    col += (0.5f + 0.5f * cos(float3(0.0f, 2.1f, 4.2f) + uv.x * 9.0f + uv.y * 26.0f) - 0.3f) * spark * 0.16f * set.x;
    return col;
}

// Curtains of light, leaning: bright at the foot, thinner upwards. c: ground (0, 1 up to 5), 2, 3, 4 the lights, 6 the brightest.
static float3 aurora(float2 uv, float s, float t, thread const float3 *c, float4 set) {
    float2 p = float2(uv.x, uv.y * s);
    float3 low = mix(c[1], c[5], smoothstep(0.0f, 0.95f, uv.x + 0.25f * noise(p * 1.3f + t * 0.02f)));
    float3 col = mix(c[0], low, smoothstep(0.18f, 1.0f, uv.y + 0.18f * (uv.x - 0.5f)));
    col += float3(0.9f, 0.95f, 1.0f) * star(p + 3.0f, t, 0.35f) * (1.0f - 0.7f * uv.y);
    float x0 = uv.x - (uv.y - 0.5f) * s * 0.2f;
    for (int i = 0; i < 4; i++) {
        float k = float(i), x = x0 * (0.95f + 0.16f * k) + k * 2.7f + set.w;
        float slow = t * (0.030f + 0.006f * k);
        float foot = 0.50f + 0.13f * k + 0.44f * (noise(float2(x * 2.1f + slow, k * 7.0f + t * 0.018f)) - 0.5f);
        float up = foot - uv.y;
        float fine = noise(float2(x * 17.0f + 1.3f * noise(float2(x * 4.0f, t * 0.05f)) - slow * 2.0f, t * 0.10f + k * 9.0f));
        float rays = 0.30f + 0.85f * smoothstep(0.15f, 0.9f, fine) + 0.18f * noise(float2(x * 52.0f, t * 0.15f + k));
        float tall = 0.22f + 0.26f * noise(float2(x * 1.7f + 11.0f, t * 0.04f + k));
        float glow = smoothstep(-0.10f, 0.03f, up) * exp(-max(up, 0.0f) / tall * 1.35f);
        float part = smoothstep(0.30f, 0.72f, noise(float2(x * 2.3f - slow, 20.0f + k * 5.0f + t * 0.012f)));
        float hue = noise(float2(x * 1.6f + 40.0f, k * 3.0f + t * 0.02f));
        float3 tone = mix(mix(c[2], c[3], smoothstep(0.25f, 0.6f, hue)), c[4], smoothstep(0.35f, 1.1f, max(up, 0.0f) / tall + (hue - 0.5f)));
        float hot = pow(glow * rays * part, 2.4f);
        col += (tone * glow * rays * part + c[6] * hot * 0.55f) * set.x * (1.05f - 0.13f * k);
    }
    return col;
}

// Two colours like silk: slow folds across the page, each with one sharp edge. c: the one colour, between, the other, pale.
static float fold(float d, float wide, float thin) { return d > 0.0f ? exp(-d / wide) : exp(d / thin); }
static float3 silk(float2 uv, float s, float t, thread const float3 *c, float4 set) {
    float2 p = float2(uv.x, uv.y * s);
    float e = set.w;
    float w1 = fbm(p * 1.1f + float2(t * 0.030f + e, 3.0f), 3) - 0.5f, w2 = fbm(p * 0.8f + float2(8.0f + e, t * 0.026f), 3) - 0.5f;
    float3 col = mix(c[0], c[3], smoothstep(-0.25f, 0.45f, w1 + 0.21f * sin(p.y * 1.4f + 1.0f + e + t * 0.03f)));
    col = mix(col, c[1], 0.6f * smoothstep(0.0f, 0.5f, w2 + 0.12f));
    for (int i = 0; i < 3; i++) {
        float k = float(i), way = (i == 1) ? -1.0f : 1.0f;
        float slope = way * (0.62f + 0.22f * sin(e * 1.7f + k * 2.0f));
        float line = s * (0.20f + 0.33f * k) + slope * (uv.x - 0.5f) + 0.20f * sin(uv.x * (2.6f + 0.5f * k) + e * 2.0f + k * 1.9f + t * (0.05f - 0.008f * k))
                   + 0.42f * (noise(float2(uv.x * 1.6f + e + k * 5.0f, t * 0.03f)) - 0.5f) + 0.02f * (noise(float2(uv.x * 9.0f + e, k + t * 0.05f)) - 0.5f);
        float d = (p.y - line) * way;
        float power = (i == 1) ? 1.0f : 0.62f;
        float edge = 0.006f + 0.10f * smoothstep(0.35f, 0.75f, noise(float2(uv.x * 2.2f + e + k * 3.0f, 4.0f + t * 0.02f)));
        col = mix(col, c[1], 0.75f * power * fold(d, 0.46f, 0.10f + edge));
        col = mix(col, c[2], power * fold(d, 0.15f + 0.12f * noise(float2(uv.x * 1.9f + e, k * 4.0f + t * 0.025f)), edge));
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
    float3 c[8];
    for (int i = 0; i < 8; i++) { c[i] = l.c[i].xyz; }
    float t = l.info.y, s = l.info.z;
    int kind = int(l.info.x + 0.5f);
    float3 o;
    if (kind == 0) { o = sky(in.uv, s, t, c, l.set); }
    else if (kind == 1) { o = water(in.uv, s, t, c, l.set); }
    else if (kind == 2) { o = pool(in.uv, s, t, c, l.set); }
    else if (kind == 3) { o = aurora(in.uv, s, t, c, l.set); }
    else { o = silk(in.uv, s, t, c, l.set); }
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
