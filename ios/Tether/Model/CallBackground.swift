import CoreImage
import ImageIO
import TetherCore
import UIKit

/// SimBridge: what is behind a call with somebody who has no poster: the owner's wallpaper, blurred as iOS blurs it behind
/// its own calls. iOS lets no app read the wallpaper, so its photo is chosen once in Settings. Only the blurred picture is
/// kept, on this iPhone.
@MainActor
final class CallBackground: ObservableObject {
    static let shared = CallBackground(dir: AppModel.demoMode || AppModel.runningTests
        ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])

    @Published private(set) var picture: UIImage?
    /// Off: the violet, as before; the picture stays for the next time.
    @Published var on: Bool { didSet { if keeps { UserDefaults.standard.set(!on, forKey: Self.offKey) } } }

    /// What a call shows, or nil for the violet.
    var shown: UIImage? { on ? picture : nil }

    private static let offKey = "register.callBackground.off"
    private let file: URL
    private let keeps = !(AppModel.demoMode || AppModel.runningTests)

    init(dir: URL) {
        file = dir.appendingPathComponent("call-background.png")
        on = AppModel.demoMode || AppModel.runningTests || !UserDefaults.standard.bool(forKey: Self.offKey)
        load()
    }

    /// Again when a call shows: iOS may have started the app before the phone was first unlocked, when the file is closed.
    func load() {
        guard picture == nil, let data = try? Data(contentsOf: file) else { return }
        picture = UIImage(data: data)
    }

    /// Blurs and keeps this photo; false when it is none.
    @discardableResult func choose(_ data: Data) async -> Bool {
        let made = await Task.detached(priority: .userInitiated) { Self.blurred(data) }.value
        guard let made else { return false }
        picture = made; on = true
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Not a JPEG: it would bring the stripes back that the grain below prevents.
        try? made.pngData()?.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return true
    }

    func remove() {
        picture = nil; on = true
        try? FileManager.default.removeItem(at: file)
    }

    nonisolated static let width = 660, height = 1434   // half the pixels of the largest iPhone: there is no detail in it

    /// The middle of the photo in the screen's shape, very soft, a little more colourful, and never so bright that the
    /// white letters are lost (measured on iOS's own call screen: about 0.53 at most).
    nonisolated static func blurred(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                          kCGImageSourceThumbnailMaxPixelSize: 1200] as CFDictionary) else { return nil }
        let w = CGFloat(width), h = CGFloat(height), area = CGRect(x: 0, y: 0, width: w, height: h)
        let k = max(w / CGFloat(photo.width), h / CGFloat(photo.height))
        let soft = CIImage(cgImage: photo).transformed(by: CGAffineTransform(scaleX: k, y: k))
            .transformed(by: CGAffineTransform(translationX: (w - CGFloat(photo.width) * k) / 2, y: (h - CGFloat(photo.height) * k) / 2))
            .cropped(to: area).clampedToExtent().applyingGaussianBlur(sigma: w * 0.13).cropped(to: area)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.25])
        var p = [Float](repeating: 0, count: width * height * 4)
        p.withUnsafeMutableBytes {
            PosterLayers.context.render(soft, toBitmap: $0.baseAddress!, rowBytes: width * 16, bounds: area, format: .RGBAf, colorSpace: PosterLayers.p3)
        }
        var lights: [Float] = []
        for i in stride(from: 0, to: p.count, by: 4 * 997) { lights.append(0.2125 * p[i] + 0.7154 * p[i + 1] + 0.0721 * p[i + 2]) }
        lights.sort()
        let brightest = lights[lights.count * 95 / 100], dim = min(1, 0.53 / max(brightest, 0.001))
        // From fractions to 256 steps with a grain too fine to see: without it a slow fade shows stripes.
        var out = [UInt8](repeating: 255, count: p.count), seed: UInt32 = 2_463_534_242
        for i in 0..<p.count where i % 4 != 3 {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            out[i] = UInt8(min(max(p[i] * dim * 255 + Float(seed >> 8) / Float(1 << 24), 0), 255))
        }
        guard let bytes = CGDataProvider(data: Data(out) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: PosterLayers.p3,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: bytes, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}

#if DEBUG
extension CallBackground {
    /// A made-up wallpaper for the Simulator's pictures: a green sky, an orange hill, a white sun.
    nonisolated static let demo: Data = {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let size = CGSize(width: 1000, height: 2000)
        return UIGraphicsImageRenderer(size: size, format: format).pngData { ctx in
            let c = ctx.cgContext
            UIColor(red: 0.35, green: 0.62, blue: 0.6, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor.white.setFill(); c.fillEllipse(in: CGRect(x: 620, y: 260, width: 260, height: 260))
            UIColor(red: 0.95, green: 0.5, blue: 0.08, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 1300, width: 1000, height: 700))
        }
    }()
}
#endif
