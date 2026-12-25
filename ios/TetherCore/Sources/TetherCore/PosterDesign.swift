#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// SimBridge: how somebody's poster looks (Customize › Poster), as on the iPhone: one of nine styles, the name's font and
/// colour, and whether the person stands in front of the name.
public struct PosterDesign: Codable, Equatable, Sendable {
    public enum Style: String, CaseIterable, Sendable {
        case natural, gradient, seamless, seamlessMono, overprint, studio, blackWhite, duotone, wash
        /// These need the person cut out of the photo.
        public var needsPerson: Bool { ![.natural, .blackWhite, .duotone, .wash].contains(self) }
        /// The two with a dark and a light side instead of colours.
        public var hasSides: Bool { self == .studio || self == .blackWhite }
        public var hasColor: Bool { self != .natural && !hasSides }
        public var hasSolid: Bool { self == .duotone || self == .wash }
    }

    /// Kept as text: a style of a later version reads as Natural here.
    private var kind: String
    public var style: Style { get { Style(rawValue: kind) ?? .natural } set { kind = newValue.rawValue } }
    /// 0…255 red, green, blue in Display P3; nil: the style's own.
    public var color: [Double]?
    /// 0…1, light to strong; the colour itself is in the middle.
    public var shade = 0.5
    /// Studio and Black & White on white instead of black.
    public var light = false
    /// The person in front of the name.
    public var depth = true
    /// Above the photo's upper edge it goes on, blurred.
    public var extend = true
    /// Nothing of the photo behind the person, only the colour.
    public var solid = false
    public var name = Name()

    public struct Name: Codable, Equatable, Sendable {
        public enum Face: String, CaseIterable, Sendable { case plain, rounded, serif, narrow }
        private var kind: String
        public var face: Face { get { Face(rawValue: kind) ?? .plain } set { kind = newValue.rawValue } }
        /// 0…1, thin to black.
        public var weight = 0.5
        /// nil: white that takes in some of the picture's light.
        public var color: [Double]?
        public var shade = 0.5
        public init(face: Face = .plain) { kind = face.rawValue }
    }

    public init(style: Style = .natural) { kind = style.rawValue }

    /// A colour from pale (0) over itself (0.5) to strong (1). `dim`: how much darker the strong end is.
    public static func shaded(_ c: [Double], _ t: Double, dim: Double) -> [Double] {
        guard c.count == 3 else { return [255, 255, 255] }
        let t = min(max(t, 0), 1)
        if t <= 0.5 {
            let k = (0.5 - t) * 2 * 0.86
            return c.map { $0 + (255 - $0) * k }
        }
        let k = (t - 0.5) * 2, top = c.max()!
        // Away from its own white (more saturated), and darker.
        return c.map { max(0, $0 - (top - $0) * k * 0.9) * (1 - dim * k) }
    }
}

/// The photo a poster is cut from, with the part it is continued by above its upper edge. A poster's frame is in shares of
/// the photo (a negative y is in that part); what is drawn is in shares of the whole.
public struct PosterCanvas: Equatable, Sendable {
    /// Of the photo's height.
    public let extra: CGFloat
    public init(extra: CGFloat) { self.extra = max(0, extra) }

    public func whole(_ f: CGRect) -> CGRect {
        CGRect(x: f.minX, y: (f.minY + extra) / (1 + extra), width: f.width, height: f.height / (1 + extra))
    }
    public func photo(_ f: CGRect) -> CGRect {
        CGRect(x: f.minX, y: f.minY * (1 + extra) - extra, width: f.width, height: f.height * (1 + extra))
    }

    /// How much is added above a photo of this size: enough for a head to come down to the name.
    public static func extra(for size: CGSize) -> CGFloat { size.height > 0 ? min(0.9, 0.6 * size.width / size.height) : 0 }

    /// `f` moved and, if it must be, made smaller until it lies on the canvas.
    public func fit(_ f: CGRect) -> CGRect {
        var w = f.width, h = f.height
        let k = min(1, 1 / max(w, 0.001), (1 + extra) / max(h, 0.001))
        w *= k; h *= k
        let x = f.midX - w / 2, y = f.minY + (f.height - h) * 0.45
        return CGRect(x: min(max(x, 0), 1 - w), y: min(max(y, -extra), 1 - h), width: w, height: h)
    }

    /// The first frame of a poster: the face as wide as the iPhone makes it, the hair just over the name's lower edge.
    /// `head`: where the head begins, in shares of the photo's height.
    public func first(size: CGSize, face: CGRect?, head: CGFloat?) -> CGRect {
        let plain = PhotoFrame.first(size: size, aspect: PhotoFrame.poster, face: face, share: 0.39, height: 0.42)
        guard let head, size.width > 0, size.height > 0 else { return fit(plain) }
        let shape = size.width / size.height
        let wide = face?.width ?? 0.36
        let w = min(1, max(wide / 0.39, 0.25)), h = w * shape / PhotoFrame.poster
        // The photo has to reach the screen's lower edge: a little closer then, as long as the face stays whole.
        let room = (1 - head) / (1 - PosterPlace.head), closest = wide / 0.6 * shape / PhotoFrame.poster
        let k = min(1, (1 + extra) / h, max(room, closest) / h)
        return fit(CGRect(x: (face?.midX ?? 0.5) - w * k / 2, y: head - h * k * PosterPlace.head, width: w * k, height: h * k))
    }
}

/// Where things are on a poster, in shares of its width and height (measured on the owner's iPhone).
public enum PosterPlace {
    /// The box around the name.
    public static let box = CGRect(x: 0.06, y: 0.2165, width: 0.88, height: 0.112)
    /// The capitals of the name, from top to bottom.
    public static let capitals: ClosedRange<CGFloat> = 0.2445...0.301
    /// Where the head begins.
    public static let head: CGFloat = 0.292
    /// The size of the name on a poster 440 points wide.
    public static let nameSize: CGFloat = 76
}

/// The person's outline, coarse: enough to know how much of the name they would cover.
public struct PersonGrid: Equatable, Sendable {
    public let width: Int, height: Int
    /// 0…255, row by row from the top.
    public let cells: [UInt8]

    public init?(width: Int, height: Int, cells: [UInt8]) {
        guard width > 0, height > 0, cells.count == width * height else { return nil }
        self.width = width; self.height = height; self.cells = cells
    }

    public func at(_ x: Int, _ y: Int) -> Bool { x >= 0 && x < width && y >= 0 && y < height && cells[y * width + x] > 127 }

    /// The share of `rect` (in shares of the photo) that the person covers.
    public func covered(_ rect: CGRect) -> CGFloat {
        guard rect.width > 0, rect.height > 0 else { return 0 }
        let n = 48, m = 16
        var hit = 0
        for j in 0..<m {
            for i in 0..<n {
                let x = rect.minX + (CGFloat(i) + 0.5) / CGFloat(n) * rect.width, y = rect.minY + (CGFloat(j) + 0.5) / CGFloat(m) * rect.height
                if at(Int((x * CGFloat(width)).rounded(.down)), Int((y * CGFloat(height)).rounded(.down))) { hit += 1 }
            }
        }
        return CGFloat(hit) / CGFloat(n * m)
    }

    public var isEmpty: Bool { cells.lazy.filter { $0 > 127 }.count < max(4, cells.count / 200) }

    /// The photo cuts the head off: it cannot be continued upwards.
    public var touchesTop: Bool { (0..<width).filter { at($0, 0) }.count * 50 > width }

    /// Where the person begins, in shares of the height; near the face, if there is one (a raised hand is no head).
    public func head(face: CGRect?) -> CGFloat? {
        let from = face.map { Int(($0.minX - $0.width * 0.3) * CGFloat(width)) } ?? 0, to = face.map { Int(($0.maxX + $0.width * 0.3) * CGFloat(width)) } ?? width - 1
        let columns = max(0, from)...max(max(0, from), min(width - 1, to))
        for y in 0..<height where columns.filter({ at($0, y) }).count * 12 >= columns.count { return CGFloat(y) / CGFloat(height) }
        return nil
    }

    /// Whether the name can stand behind the person: covered by more than this it could not be read any more.
    public static let most: CGFloat = 0.45

    /// `frame`: the poster's, in shares of the photo. `text`: the name's width in shares of the poster's.
    public func leavesNameReadable(frame: CGRect, text: CGFloat) -> Bool {
        let t = min(max(text, 0.05), PosterPlace.box.width), c = PosterPlace.capitals
        return covered(CGRect(x: frame.minX + (0.5 - t / 2) * frame.width, y: frame.minY + c.lowerBound * frame.height,
                              width: t * frame.width, height: (c.upperBound - c.lowerBound) * frame.height)) <= Self.most
    }
}
