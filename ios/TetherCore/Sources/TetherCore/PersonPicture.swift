#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// The picture the owner gave somebody on this iPhone (Edit › Add Photo): a photo, framed once for the round avatar and
/// once for the poster, or letters / an emoji on a colour.
public struct PersonPicture: Codable, Equatable, Sendable {
    /// The photo's own files are named after it; every change gets a new one.
    public var id: String
    public var photo: Photo?
    public var look: Look?

    public init(id: String = UUID().uuidString, photo: Photo? = nil, look: Look? = nil) {
        self.id = id; self.photo = photo; self.look = look
    }

    /// Frames are shares (0…1) of the photo's width and height, from its top left corner.
    public struct Photo: Codable, Equatable, Sendable {
        public var avatar: CGRect
        public var poster: CGRect
        public var tone: String
        /// nil: a picture from before 2.5 (its name stays where calls showed it then).
        public var design: PosterDesign?
        public init(avatar: CGRect, poster: CGRect, tone: String, design: PosterDesign? = nil) {
            self.avatar = avatar; self.poster = poster; self.tone = tone; self.design = design
        }
    }

    public struct Look: Codable, Hashable, Sendable {
        /// 0…255 red, green, blue in Display P3, at the top and at the bottom.
        public var top: [Double], bottom: [Double]
        public var face: String
        /// nil: the initials of the person's name.
        public var emoji: String?
        public init(top: [Double], bottom: [Double], face: String, emoji: String? = nil) {
            self.top = top; self.bottom = bottom; self.face = face; self.emoji = emoji
        }
    }
}

/// Who a picture belongs to. The Android phone's contact ids can change (a reset, contacts merged), so the name and the
/// numbers are kept with it.
public struct PictureOwner: Codable, Equatable, Sendable {
    public var picture: PersonPicture
    /// -1: a contact just made here, whose id the Android phone has not told yet.
    public var contact: Int64
    public var name: String
    public var keys: [String]

    public init(picture: PersonPicture, contact: Int64, name: String, keys: [String]) {
        self.picture = picture; self.contact = contact; self.name = name; self.keys = keys
    }

    public static func keys(_ c: Contact) -> [String] {
        Array(Set(c.phones.map { PhoneNumber.matchKey($0.n) }.filter { !$0.isEmpty })).sorted()
    }

    /// Contact id → index in [owners]. The same id with the same name or one of the numbers; else somebody of that name
    /// with one of the numbers. A shared number alone (a family's landline) does not hand a picture on.
    public static func match(_ owners: [PictureOwner], _ contacts: [Contact]) -> [Int64: Int] {
        guard !owners.isEmpty else { return [:] }
        let byID = Dictionary(contacts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var byKey: [String: [Contact]] = [:]
        for c in contacts { for k in keys(c) { byKey[k, default: []].append(c) } }
        var out: [Int64: Int] = [:]
        for (i, o) in owners.enumerated() {
            if let c = byID[o.contact], c.name == o.name || !Set(keys(c)).isDisjoint(with: o.keys) { out[c.id] = i; continue }
            if let c = o.keys.lazy.flatMap({ byKey[$0] ?? [] }).first(where: { $0.name == o.name }) { out[c.id] = i }
        }
        return out
    }
}

/// Which part of a photo to show first.
public enum PhotoFrame {
    /// Width ÷ height of the poster: an iPhone's screen.
    public static let poster: CGFloat = 440.0 / 956.0

    /// The part of a photo ([size], pixels) with the shape [aspect] (width ÷ height). Without a face the largest one, in
    /// the middle; with one ([face], shares of the photo) the face takes [share] of the width, its middle [height] down.
    public static func first(size: CGSize, aspect: CGFloat, face: CGRect?, share: CGFloat, height: CGFloat) -> CGRect {
        guard size.width > 0, size.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let shape = size.width / size.height, face = face.flatMap { $0.width > 0 ? $0 : nil }
        var w = min(1, aspect / shape)
        if let face { w = min(w, max(face.width / share, w / 4)) }   // a far away face is not blown up without end
        let h = min(1, w * shape / aspect)
        let x = (face?.midX ?? 0.5) - w / 2
        let y = face.map { $0.midY - h * height } ?? (1 - h) / 2
        return CGRect(x: min(max(x, 0), 1 - w), y: min(max(y, 0), 1 - h), width: w, height: h)
    }
}
