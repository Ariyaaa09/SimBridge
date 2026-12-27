import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import TetherCore
import UIKit

/// SimBridge: what is behind a conversation, as in Messages since iOS 26: a photo, or a drawing that moves: silk in two
/// colours, a sky, water, an aurora. Texts carry none: only this iPhone shows it.
struct ChatBackground: Codable, Equatable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable { case photo, color, sky, water, aurora; var id: String { rawValue } }

    var kind: Kind
    /// Which of the kind's styles.
    var style = 0
    /// Color: two colours of one's own (0…255, Display P3).
    var colors: [[Double]]?
    /// Photo: the file it is kept in.
    var photo: String?
    /// Photo: whether it is bright, so the small letters on it are dark.
    var bright: Bool?

    /// Which of the drawings (ChatScenes).
    enum Drawing: Int { case sky, water, pool, aurora, silk }

    struct Scene: Equatable, Hashable {
        let name: String
        let drawing: Drawing
        /// Eight colours; what each is for says the drawing.
        let colors: [SIMD4<Float>]
        let set: SIMD4<Float>
        /// Bright enough that the small letters on it are dark.
        let bright: Bool

        init(_ name: String, _ drawing: Drawing, _ hex: [Int], _ set: SIMD4<Float>, bright: Bool = false) {
            self.name = name; self.drawing = drawing; self.set = set; self.bright = bright
            var c: [SIMD4<Float>] = hex.map { v in
                let r = Float((v >> 16) & 255), g = Float((v >> 8) & 255), b = Float(v & 255)
                return SIMD4<Float>(r / 255, g / 255, b / 255, 1)
            }
            while c.count < 8 { c.append(SIMD4<Float>(0, 0, 0, 1)) }
            colors = c
        }
    }

    static let skyStyles: [Scene] = [
        Scene("Dusk", .sky, [0x0a0a1c, 0x0c0a1e, 0x0b1a3e, 0x1d4260, 0xa49a78, 0x6e2418, 0x96403c, 0x120d18], SIMD4<Float>(0.95, 0.25, -1, 2.0)),
        Scene("Haze", .sky, [0x4a6172, 0x6f8c99, 0x98b0ab, 0xb9d2bd, 0xe6deb4, 0xe6d9a4, 0xf0c79c, 0xa59c8f], SIMD4<Float>(1.05, 0, 1, 5.3)),
        Scene("Sunset", .sky, [0x1f3a52, 0x2c5a72, 0x4a7e84, 0x8f9384, 0xd08d74, 0xb67f68, 0xf2714e, 0x5a4652], SIMD4<Float>(1.05, 0, -1, 8.1)),
        Scene("Clear Sky", .sky, [0x3058b8, 0x3f74cf, 0x5b9ae8, 0x80bcf8, 0x86c2f0, 0x8fc6e2, 0xffffff, 0xa9cdf0], SIMD4<Float>(1.05, 0, 1, 11.7)),
        Scene("Sunrise", .sky, [0xb4cee0, 0xdfe9ee, 0xf8f1df, 0xf4d3a2, 0xdf9c6c, 0xb25c46, 0xf0b9a0, 0x8a6f7c], SIMD4<Float>(0.95, 0, -1, 3.6), bright: true),
        Scene("Dawn", .sky, [0xa287a9, 0x97a6c0, 0x9dc2c2, 0xd6b0a4, 0xe58d80, 0x84526a, 0xe9a0a8, 0xab6f92], SIMD4<Float>(1.00, 0, 1, 14.2)),
        Scene("Night", .sky, [0x04060f, 0x070d22, 0x0c1836, 0x13264c, 0x1c365e, 0x24406a, 0x3f5580, 0x0c1630], SIMD4<Float>(0.90, 1, 1, 9.4)),
    ]
    static let waterStyles: [Scene] = [
        Scene("Light", .water, [0x2f6a94, 0x4a9dba, 0x9ab9cf, 0xb4bccb, 0xa3adc0, 0x7f92ad, 0xf6f2f4, 0], SIMD4<Float>(1.0, 0, 0, 0)),
        Scene("Dark", .water, [0x04101f, 0x10293c, 0x1f4456, 0x2f4a5c, 0x344858, 0x1c2a38, 0x8f9fc0, 0], SIMD4<Float>(0.8, 0, 0, 0)),
        Scene("Pool", .pool, [0x9fe3e0, 0x7fd2d8, 0x62c2d0, 0x4bb0c8, 0x3fa2bf, 0x3796b8, 0xf2fff8, 0], SIMD4<Float>(0.5, 0, 0, 0), bright: true),
        Scene("Deep", .pool, [0x0e6d8c, 0x0c5e80, 0x0a5276, 0x084468, 0x073a5c, 0x052540, 0x9fe6f0, 0], SIMD4<Float>(0.5, 0, 0, 0)),
    ]
    static let auroraStyles: [Scene] = [
        Scene("Green", .aurora, [0x04060f, 0x0c3450, 0x2fd6b0, 0x35a8f2, 0x1c5a78, 0x34308c, 0x9cf6ff, 0], SIMD4<Float>(0.92, 0, 0, 0.0)),
        Scene("Purple", .aurora, [0x06061a, 0x1e1258, 0x8a4cf0, 0xc04af0, 0x4a1070, 0x35067c, 0xe0e4ff, 0], SIMD4<Float>(0.92, 0, 0, 4.4)),
        Scene("Pink", .aurora, [0x0c0a18, 0x3a1226, 0xe0508c, 0xc040c0, 0x6a1c30, 0x4a0c3a, 0xffe2cc, 0], SIMD4<Float>(0.92, 0, 0, 7.9)),
    ]

    /// Color: the one colour, the one between, the other, a pale one, and how the folds lie.
    struct Silk { let name: String; let a, mid, b, pale: Int; let lie: Float }
    static let silks: [Silk] = [
        Silk(name: "Apricot", a: 0xdcc6f0, mid: 0xf2a4b8, b: 0xf4b04a, pale: 0xc9c2e4, lie: 0),
        Silk(name: "Berry", a: 0xd8e6f0, mid: 0xb79ae6, b: 0xe8504e, pale: 0xb8c0ec, lie: 2.3),
        Silk(name: "Ocean", a: 0x9ad8ee, mid: 0x5a9cf0, b: 0x2848c8, pale: 0xc4ecf0, lie: 4.1),
        Silk(name: "Forest", a: 0xd4ecc0, mid: 0x74c4a0, b: 0x1f7a6a, pale: 0xf0f2c8, lie: 5.7),
        Silk(name: "Violet", a: 0xc4b0fa, mid: 0x8e66ec, b: 0x4a24b0, pale: 0xe8dcff, lie: 3.2),
        Silk(name: "Ink", a: 0x2c3044, mid: 0x3a3f6c, b: 0x7a86e0, pale: 0x15171f, lie: 7.2),
    ]

    /// The names of a kind's styles.
    static func styles(_ kind: Kind) -> [String] {
        switch kind {
        case .photo: return ChatPhoto.styles
        case .color: return silks.map(\.name)
        case .sky: return skyStyles.map(\.name)
        case .water: return waterStyles.map(\.name)
        case .aurora: return auroraStyles.map(\.name)
        }
    }

    private func nearest(_ count: Int) -> Int { min(max(style, 0), count - 1) }

    var scene: Scene? {
        switch kind {
        case .photo: return nil
        case .sky: return Self.skyStyles[nearest(Self.skyStyles.count)]
        case .water: return Self.waterStyles[nearest(Self.waterStyles.count)]
        case .aurora: return Self.auroraStyles[nearest(Self.auroraStyles.count)]
        case .color:
            let k = Self.silks[nearest(Self.silks.count)]
            guard let own = ownColors else { return Scene(k.name, .silk, [k.a, k.mid, k.b, k.pale], SIMD4<Float>(0, 0, 0, k.lie), bright: Self.light(pair[0]) > 150) }
            let a = own[0], b = own[1], dark = Self.light(a) < 110
            return Scene(k.name, .silk, [Self.hex(a), Self.hex(Self.between(a, b)), Self.hex(b), Self.hex(a.map { dark ? $0 * 0.6 : $0 + (255 - $0) * 0.35 })],
                         SIMD4<Float>(0, 0, 0, k.lie), bright: Self.light(a) > 150)
        }
    }

    private static func light(_ c: [Double]) -> Double { 0.2125 * c[0] + 0.7154 * c[1] + 0.0721 * c[2] }
    static func hex(_ c: [Double]) -> Int {
        let v = c.map { Int(min(max($0, 0), 255).rounded()) }
        return v[0] << 16 | v[1] << 8 | v[2]
    }
    static func numbers(_ v: Int) -> [Double] { [Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255)] }

    /// The colour in the middle of two, on the way around the colour circle: the plain average of yellow and blue is a grey,
    /// this one a green.
    static func between(_ a: [Double], _ b: [Double]) -> [Double] {
        func parts(_ c: [Double]) -> (hue: Double, strength: Double, light: Double) {
            let most = c.max() ?? 0, least = c.min() ?? 0, d = most - least
            guard most > 0, d > 0 else { return (0, 0, most) }
            var h: Double
            if most == c[0] { h = (c[1] - c[2]) / d } else if most == c[1] { h = (c[2] - c[0]) / d + 2 } else { h = (c[0] - c[1]) / d + 4 }
            if h < 0 { h += 6 }
            return (h, d / most, most)
        }
        let p = parts(a), q = parts(b)
        var hue: Double
        if p.strength < 0.06 { hue = q.hue } else if q.strength < 0.06 { hue = p.hue } else {
            var d = q.hue - p.hue
            if d > 3 { d -= 6 } else if d < -3 { d += 6 }
            hue = p.hue + d / 2
        }
        if hue < 0 { hue += 6 } else if hue >= 6 { hue -= 6 }
        let strength = (p.strength + q.strength) / 2, light = (p.light + q.light) / 2
        let least = light * (1 - strength), rise = (light - least) * (1 - abs(hue.truncatingRemainder(dividingBy: 2) - 1)) + least
        switch Int(hue) {
        case 0: return [light, rise, least]
        case 1: return [rise, light, least]
        case 2: return [least, light, rise]
        case 3: return [least, rise, light]
        case 4: return [rise, least, light]
        default: return [light, least, rise]
        }
    }

    /// The two colours chosen by hand.
    private var ownColors: [[Double]]? { colors.flatMap { c in c.count == 2 && c.allSatisfy { $0.count == 3 } ? c : nil } }

    /// The two colours of Color.
    var pair: [[Double]] {
        if let own = ownColors { return own }
        let k = Self.silks[nearest(Self.silks.count)]
        return [Self.numbers(k.a), Self.numbers(k.b)]
    }

    /// Bright enough that the small letters on it have to be dark.
    var isBright: Bool { kind == .photo ? bright ?? false : scene?.bright ?? false }
}

/// Every conversation's background, by person (SpamChoices.key), with the photos' files.
@MainActor
final class ChatBackgrounds: ObservableObject {
    static let shared = ChatBackgrounds(dir: AppModel.demoMode || AppModel.runningTests
        ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("chat-backgrounds"),
        keep: AppModel.demoMode || AppModel.runningTests ? nil : UserDefaults.standard)

    @Published private(set) var all: [String: ChatBackground]
    private let dir: URL
    private let keep: UserDefaults?
    private let photos = NSCache<NSString, UIImage>()
    private static let key = "register.chatBackgrounds"

    init(dir: URL, keep: UserDefaults?) {
        self.dir = dir; self.keep = keep
        all = keep?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: ChatBackground].self, from: $0) } ?? [:]
        photos.countLimit = 3
    }

    func of(_ address: String) -> ChatBackground? { address.isEmpty ? nil : all[SpamChoices.key(address)] }

    /// Nil: none. `picture` is the photo as it is shown, already cut and coloured.
    func set(_ new: ChatBackground?, picture: UIImage? = nil, for address: String) {
        guard !address.isEmpty else { return }
        var new = new
        if let picture, new?.kind == .photo {
            let id = UUID().uuidString
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let d = picture.jpegData(compressionQuality: 0.88),
                  (try? d.write(to: file(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return }
            photos.setObject(picture, forKey: id as NSString)
            new?.photo = id
        }
        all[SpamChoices.key(address)] = new
        save()
    }

    func removeAll() {
        all = [:]
        save()
    }

    func photo(_ b: ChatBackground) -> UIImage? {
        guard let id = b.photo else { return nil }
        if let there = photos.object(forKey: id as NSString) { return there }
        guard let d = try? Data(contentsOf: file(id)), let i = UIImage(data: d) else { return nil }
        photos.setObject(i, forKey: id as NSString)
        return i
    }

    private func file(_ id: String) -> URL { dir.appendingPathComponent(id + ".jpg") }

    private func save() {
        keep?.set(try? JSONEncoder().encode(all), forKey: Self.key)
        // Photos that no conversation shows any more.
        let used = Set(all.values.compactMap(\.photo))
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where !used.contains(f.deletingPathExtension().lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }
}

/// A photo on its way to be a background: its styles.
enum ChatPhoto {
    static let styles = ["Natural", "Black & White", "Duotone", "Color Wash"]

    static func open(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                       kCGImageSourceThumbnailMaxPixelSize: 2600] as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func styled(_ image: UIImage, _ style: Int, _ color: [Double]) -> UIImage {
        guard style > 0, let cg = image.cgImage else { return image }
        let c = color.map { $0 / 255 }, whole = CIImage(cgImage: cg)
        let gray = whole.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: style == 1 ? 1.12 : 1.05])
        let done: CIImage
        switch style {
        case 1: done = gray
        case 2: done = tint(gray, dark: c.map { $0 * 0.2 }, light: c.map { 1 - (1 - $0) * 0.28 })
        default: done = tint(gray, dark: c.map { $0 * 0.42 }, light: c.map { $0 + (1 - $0) * 0.36 })
        }
        guard let out = PosterLayers.context.createCGImage(done, from: whole.extent, format: .RGBA8, colorSpace: PosterLayers.p3) else { return image }
        return UIImage(cgImage: out)
    }

    /// Black becomes the one colour, white the other.
    private static func tint(_ gray: CIImage, dark: [Double], light: [Double]) -> CIImage {
        func row(_ i: Int) -> CIVector { CIVector(x: light[i] - dark[i], y: 0, z: 0, w: 0) }
        return gray.applyingFilter("CIColorMatrix", parameters: ["inputRVector": row(0), "inputGVector": row(1), "inputBVector": row(2),
                                                                 "inputBiasVector": CIVector(x: dark[0], y: dark[1], z: dark[2], w: 0)])
    }

    /// Bright on the whole.
    static func isBright(_ image: UIImage) -> Bool {
        var p = [UInt8](repeating: 0, count: 16 * 32 * 4)
        guard let cg = image.cgImage, let c = CGContext(data: &p, width: 16, height: 32, bitsPerComponent: 8, bytesPerRow: 64, space: PosterLayers.p3,
                                                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
        c.interpolationQuality = .medium
        c.draw(cg, in: CGRect(x: 0, y: 0, width: 16, height: 32))
        var sum = 0.0
        for i in stride(from: 0, to: p.count, by: 4) { sum += 0.2125 * Double(p[i]) + 0.7154 * Double(p[i + 1]) + 0.0721 * Double(p[i + 2]) }
        return sum / Double(16 * 32) > 160
    }

    /// The middle of a photo in the screen's shape, as shares of its size.
    static func middle(_ size: CGSize, aspect: CGFloat) -> CGRect {
        guard size.width > 0, size.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let w = min(1, size.height * aspect / size.width), h = min(1, size.width / aspect / size.height)
        return CGRect(x: (1 - w) / 2, y: (1 - h) / 2, width: w, height: h)
    }
}
