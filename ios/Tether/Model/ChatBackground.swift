import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import TetherCore
import UIKit

/// SimBridge: what is behind a conversation, as in Messages since iOS 26: a photo, two colours, or a sky, water or aurora
/// that moves. Texts carry none: only this iPhone shows it.
struct ChatBackground: Codable, Equatable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable { case photo, color, sky, water, aurora; var id: String { rawValue } }

    var kind: Kind
    /// Which of the kind's styles.
    var style = 0
    /// Color: its two colours (0…255, Display P3), top and bottom.
    var colors: [[Double]]?
    /// Photo: the file it is kept in.
    var photo: String?
    /// Photo: whether it is bright, so the small letters on it are dark.
    var bright: Bool?

    struct Scene: Equatable, Hashable {
        let kind: Kind
        let name: String
        /// The ground from top to bottom, then the clouds' light and shade, the light on the water, or the aurora's upper end.
        let colors: [Int]
        /// How much cloud, light or aurora.
        let amount: Float
        var stars: Float = 0
        var bright = false
    }

    static let scenes: [Kind: [Scene]] = [
        .sky: [Scene(kind: .sky, name: "Day", colors: [0x2f7fd6, 0x5aa3e6, 0x8fc6f0, 0xc7e4f7, 0xffffff, 0xa9c4dc], amount: 0.56, bright: true),
               Scene(kind: .sky, name: "Haze", colors: [0x8fa9bd, 0xa9bccb, 0xc6cfd4, 0xddd9d0, 0xf4f2ec, 0xa7b4bf], amount: 0.62, bright: true),
               Scene(kind: .sky, name: "Sunset", colors: [0x3b4a86, 0x9a6a9a, 0xf08a62, 0xffc27a, 0xffd9a8, 0xa8627c], amount: 0.56),
               Scene(kind: .sky, name: "Dusk", colors: [0x141c42, 0x33366e, 0x6b5494, 0xb87a96, 0xc99ab4, 0x3a3667], amount: 0.56, stars: 0.5),
               Scene(kind: .sky, name: "Night", colors: [0x050914, 0x0b1430, 0x142448, 0x1f3560, 0x44587f, 0x0e1830], amount: 0.52, stars: 1),
               Scene(kind: .sky, name: "Overcast", colors: [0x3c4652, 0x55606c, 0x6d7780, 0x868d92, 0xa9b0b4, 0x3f4852], amount: 0.72)],
        .water: [Scene(kind: .water, name: "Light", colors: [0x9fe3e0, 0x6fcbd4, 0x4bb0c8, 0x3796b8, 0xf2fff8], amount: 0.5, bright: true),
                 Scene(kind: .water, name: "Deep", colors: [0x0e6d8c, 0x0a5276, 0x073a5c, 0x052540, 0x9fe6f0], amount: 0.5),
                 Scene(kind: .water, name: "Dark", colors: [0x0a2036, 0x08192c, 0x061322, 0x040c18, 0x5fa6c8], amount: 0.45)],
        .aurora: [Scene(kind: .aurora, name: "Green", colors: [0x040a18, 0x0a1c2a, 0x7dffc0, 0x25d69a, 0x3a6fd8], amount: 0.85),
                  Scene(kind: .aurora, name: "Purple", colors: [0x0a0618, 0x1a1030, 0xff8ad0, 0xa04cf0, 0x3a3ac8], amount: 0.8),
                  Scene(kind: .aurora, name: "Blue", colors: [0x030a1c, 0x0a1a34, 0x9af0ff, 0x2c9cf0, 0x5038c8], amount: 0.8),
                  Scene(kind: .aurora, name: "Ember", colors: [0x10060c, 0x260e14, 0xffd08a, 0xf0603c, 0xa02870], amount: 0.75)],
    ]
    /// Color's own pairs.
    static let pairs: [(name: String, top: [Double], bottom: [Double])] = [
        ("Blue", [96, 158, 246], [36, 66, 150]), ("Purple", [170, 120, 240], [70, 44, 140]), ("Pink", [250, 160, 190], [178, 70, 130]),
        ("Orange", [252, 186, 110], [212, 88, 62]), ("Green", [130, 206, 160], [28, 98, 88]), ("Graphite", [92, 98, 112], [24, 26, 34]),
    ]

    var scene: Scene? { Self.scenes[kind].map { $0[min(max(style, 0), $0.count - 1)] } }

    /// The two colours of Color.
    var pair: [[Double]] {
        if let colors, colors.count == 2, colors.allSatisfy({ $0.count == 3 }) { return colors }
        let p = Self.pairs[min(max(style, 0), Self.pairs.count - 1)]
        return [p.top, p.bottom]
    }

    /// Bright enough that the small letters on it have to be dark.
    var isBright: Bool {
        switch kind {
        case .photo: return bright ?? false
        case .color: return pair.map { 0.2125 * $0[0] + 0.7154 * $0[1] + 0.0721 * $0[2] }.reduce(0, +) / 2 > 165
        case .sky, .water, .aurora: return scene?.bright ?? false
        }
    }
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
