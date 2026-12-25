import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import TetherCore
import UIKit
import Vision

/// What the picture editor hands back: the new picture with its images, ready to be written.
struct PictureDraft {
    var picture: PersonPicture
    /// The photo as it was chosen, so it can be framed again later.
    var original: UIImage?
    var avatar: UIImage
    var poster: UIImage?
    /// The person alone, on the same frame: they stand before the name (Depth Effect).
    var front: UIImage?
}

enum PictureChange { case set(PictureDraft), remove }

/// The pictures the owner gave people. They stay on this iPhone (the Android phone's own contact photos are shown for
/// everybody else): `contact-photos/owners.json` and, for each picture, a round one, a small one for lists and
/// notifications, the poster, and the photo it was made from.
final class ContactPhotos {
    private enum Part: String { case avatar = "", small = "-s", poster = "-p", original = "-o", front = "-f" }

    private let dir: URL
    private var owners: [PictureOwner] = []
    private var thumbs: [String: String] = [:]
    private let cache = NSCache<NSString, UIImage>()

    init(dir: URL? = nil) {
        self.dir = dir ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("contact-photos")
        if let d = try? Data(contentsOf: list), let o = try? JSONDecoder().decode([PictureOwner].self, from: d) { owners = o }
    }

    /// An empty one that nothing else reads (demo mode, tests).
    static func temporary() -> ContactPhotos {
        ContactPhotos(dir: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    private var list: URL { dir.appendingPathComponent("owners.json") }
    private func file(_ id: String, _ part: Part) -> URL { dir.appendingPathComponent(id + part.rawValue + ".jpg") }
    func avatarFile(_ id: String) -> URL { file(id, .avatar) }

    private func write(_ data: Data?, to url: URL) {
        guard let data else { return }
        // Read on the lock screen too: a text or a call shows the picture there.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func save() { write(try? JSONEncoder().encode(owners), to: list) }

    /// The pictures of these contacts by contact id; whose they are is kept up to date on the way.
    func sync(_ contacts: [Contact]) -> [Int64: PersonPicture] {
        let found = PictureOwner.match(owners, contacts)
        guard !found.isEmpty else { return [:] }
        var changed = false
        for c in contacts {
            guard let i = found[c.id] else { continue }
            var o = PictureOwner(picture: owners[i].picture, contact: c.id, name: c.name, keys: PictureOwner.keys(c))
            guard o != owners[i] else { continue }
            if let look = o.picture.look, look.emoji == nil, AvatarImage.initials(o.name) != AvatarImage.initials(owners[i].name) {
                delete(o.picture.id)   // other initials now
                o.picture.id = UUID().uuidString
                store(PictureDraft(picture: o.picture, avatar: look.image(name: o.name)))
            }
            owners[i] = o; changed = true
        }
        if changed { save() }
        return found.mapValues { owners[$0].picture }
    }

    /// Gives a person a picture, or takes theirs away. `contact` -1 for one the Android phone is just adding.
    func set(_ draft: PictureDraft?, contact: Int64, name: String, keys: [String]) {
        for o in owners where o.contact == contact && contact != -1 { delete(o.picture.id) }
        owners.removeAll { $0.contact == contact && contact != -1 }
        if let draft {
            store(draft)
            owners.append(PictureOwner(picture: draft.picture, contact: contact, name: name, keys: keys))
        }
        save()
    }

    private func store(_ d: PictureDraft) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let id = d.picture.id
        write(d.avatar.jpegData(compressionQuality: 0.88), to: file(id, .avatar))
        write(d.avatar.part(CGRect(x: 0, y: 0, width: 1, height: 1), aspect: 1, width: 192).jpegData(compressionQuality: 0.85), to: file(id, .small))
        write(d.poster?.jpegData(compressionQuality: 0.88), to: file(id, .poster))
        write(d.front.flatMap(\.withAlpha), to: file(id, .front))
        write(d.original?.jpegData(compressionQuality: 0.9), to: file(id, .original))
    }

    private func delete(_ id: String) {
        for p in [Part.avatar, .small, .poster, .original, .front] { try? FileManager.default.removeItem(at: file(id, p)) }
        thumbs[id] = nil
        cache.removeAllObjects()
    }

    /// The small one in the form the Android phone's contact photos come in.
    func thumb(_ id: String) -> String? {
        if let t = thumbs[id] { return t }
        guard let d = try? Data(contentsOf: file(id, .small)) else { return nil }
        let t = d.base64EncodedString()
        thumbs[id] = t
        return t
    }
    func avatar(_ id: String) -> UIImage? { image(id, .avatar) }
    func poster(_ id: String) -> UIImage? { image(id, .poster) }
    func front(_ id: String) -> UIImage? { image(id, .front) }
    func original(_ id: String) -> UIImage? { UIImage(contentsOfFile: file(id, .original).path) }

    private func image(_ id: String, _ part: Part) -> UIImage? {
        let key = (id + part.rawValue) as NSString
        if let i = cache.object(forKey: key) { return i }
        guard let i = UIImage(contentsOfFile: file(id, part).path) else { return nil }
        cache.setObject(i, forKey: key)
        return i
    }
}

/// The looks under Suggestions: the photo as it is, and the camera's own effects.
enum PhotoTone: String, CaseIterable {
    case natural, chrome, warm, cool, fade, vintage, tonal, mono, noir

    private static let context = CIContext()

    func apply(to image: UIImage) -> UIImage {
        guard self != .natural, let cg = image.cgImage else { return image }
        let input = CIImage(cgImage: cg)
        let filter: CIFilter & CIPhotoEffect = switch self {
        case .natural, .chrome: CIFilter.photoEffectChrome()
        case .warm: CIFilter.photoEffectTransfer()
        case .cool: CIFilter.photoEffectProcess()
        case .fade: CIFilter.photoEffectFade()
        case .vintage: CIFilter.photoEffectInstant()
        case .tonal: CIFilter.photoEffectTonal()
        case .mono: CIFilter.photoEffectMono()
        case .noir: CIFilter.photoEffectNoir()
        }
        filter.inputImage = input
        guard let space = CGColorSpace(name: CGColorSpace.displayP3), let out = filter.outputImage,
              let done = Self.context.createCGImage(out, from: input.extent, format: .RGBA8, colorSpace: space) else { return image }
        return UIImage(cgImage: done)
    }
}

extension UIImage {
    /// The part of the picture inside `frame` (0…1 of its width and height), at most `width` pixels wide.
    func part(_ frame: CGRect, aspect: CGFloat, width: CGFloat, clear: Bool = false) -> UIImage {
        let w = min(width, (size.width * scale * frame.width).rounded(.up)), h = (w / aspect).rounded()
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = !clear
        let whole = CGSize(width: w / frame.width, height: w / frame.width * size.height / size.width)
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { _ in
            draw(in: CGRect(x: -frame.minX * whole.width, y: -frame.minY * whole.height, width: whole.width, height: whole.height))
        }
    }
}

extension UIImage {
    /// Small, with its transparency: HEIC, or PNG where that cannot be written.
    var withAlpha: Data? {
        guard let cg = cgImage else { return pngData() }
        let d = NSMutableData()
        if let to = CGImageDestinationCreateWithData(d, "public.heic" as CFString, 1, nil) {
            CGImageDestinationAddImage(to, cg, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            if CGImageDestinationFinalize(to), d.length > 0 { return d as Data }
        }
        return pngData()
    }
}

extension PersonPicture.Look {
    enum Face: String, CaseIterable { case rounded, plain, serif, thin, narrow }

    static let colors: [([Double], [Double])] = [
        ([202, 191, 180], [126, 101, 80]), ([242, 236, 124], [136, 187, 87]), ([246, 216, 183], [178, 90, 179]),
        ([148, 180, 177], [47, 72, 85]), ([128, 188, 249], [35, 84, 146]), ([167, 145, 212], [69, 48, 115]),
        ([226, 142, 200], [128, 46, 100]), ([190, 204, 138], [80, 95, 34]), ([110, 125, 194], [21, 36, 106]),
        ([168, 212, 188], [221, 175, 128]), ([180, 181, 181], [84, 83, 83]), ([141, 99, 240], [148, 194, 221]),
    ]
    /// Letters on a colour, for the choice of an avatar.
    static let suggestions: [PersonPicture.Look] = zip(colors, [Face.rounded, .narrow, .rounded, .serif, .plain, .thin, .rounded, .plain, .narrow, .rounded, .serif, .rounded]).map {
        PersonPicture.Look(top: $0.0, bottom: $0.1, face: $1.rawValue)
    }

    func font(_ size: CGFloat) -> UIFont {
        func design(_ d: UIFontDescriptor.SystemDesign, _ w: UIFont.Weight) -> UIFont {
            let f = UIFont.systemFont(ofSize: size, weight: w)
            return f.fontDescriptor.withDesign(d).map { UIFont(descriptor: $0, size: size) } ?? f
        }
        if emoji != nil { return .systemFont(ofSize: size) }
        return switch Face(rawValue: face) ?? .rounded {
        case .rounded: design(.rounded, .bold)
        case .plain: .systemFont(ofSize: size, weight: .bold)
        case .serif: design(.serif, .semibold)
        case .thin: .systemFont(ofSize: size, weight: .light)
        case .narrow: .systemFont(ofSize: size, weight: .bold, width: .condensed)
        }
    }

    /// The square an avatar is cut from: the initials (or the emoji) on the colour.
    func image(name: String, side: CGFloat = 640) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true; format.preferredRange = .extended
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let colors = [top, bottom].map { UIColor(displayP3Red: $0[0] / 255, green: $0[1] / 255, blue: $0[2] / 255, alpha: 1).cgColor } as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.displayP3), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: side), options: [])
            }
            if let text = emoji ?? AvatarImage.initials(name) {
                let f = font(side * (emoji == nil ? 0.47 : 0.56))
                let t = NSAttributedString(string: text, attributes: [.font: f, .foregroundColor: UIColor.white.withAlphaComponent(emoji == nil ? 0.94 : 1)])
                let s = t.size()
                // Letters are centred by their capital height, an emoji by its line.
                let y = emoji == nil ? side / 2 + f.capHeight / 2 - f.ascender : (side - s.height) / 2
                t.draw(at: CGPoint(x: (side - s.width) / 2, y: y))
            } else if let symbol = UIImage(systemName: "person.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                let h = side * 0.56, w = h * symbol.size.width / max(symbol.size.height, 1)
                symbol.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
            }
        }
    }
}

/// A photo being framed: as chosen, with a tone, and how it looks in each of them.
struct PhotoShot {
    let original: UIImage
    var photo: PersonPicture.Photo
    /// The photo in its tone, and small ones for Suggestions.
    var toned: UIImage
    let previews: [(tone: PhotoTone, image: UIImage)]
    /// The largest face, in shares of the photo, and the person: found once per photo.
    var face: CGRect?
    var cut: PersonCut?

    var tone: PhotoTone { PhotoTone(rawValue: photo.tone) ?? .natural }
    mutating func use(_ t: PhotoTone) { photo.tone = t.rawValue; toned = t.apply(to: original) }

    /// Reads a chosen photo (upright, at most 2400 pixels), finds the face and frames it. Slow: not on the main thread.
    static func open(_ data: Data) -> PhotoShot? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 2400] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        let size = CGSize(width: cg.width, height: cg.height), face = Self.face(cg)
        let photo = PersonPicture.Photo(avatar: PhotoFrame.first(size: size, aspect: 1, face: face, share: 0.42, height: 0.5),
                                        poster: PhotoFrame.first(size: size, aspect: PhotoFrame.poster, face: face, share: 0.39, height: 0.42),
                                        tone: PhotoTone.natural.rawValue)
        var shot = PhotoShot(UIImage(cgImage: cg), photo)
        shot.face = face
        shot.cut = PersonCut.find(in: cg, face: face)
        shot.design()
        return shot
    }

    /// The same for a photo that is opened again to be changed. Slow, like `open`.
    func looked() -> PhotoShot {
        guard cut == nil, let cg = original.cgImage else { return self }
        var s = self
        s.face = Self.face(cg)
        s.cut = PersonCut.find(in: cg, face: s.face)
        return s
    }

    init(_ original: UIImage, _ photo: PersonPicture.Photo) {
        self.original = original; self.photo = photo
        toned = (PhotoTone(rawValue: photo.tone) ?? .natural).apply(to: original)
        let small = original.part(CGRect(x: 0, y: 0, width: 1, height: 1), aspect: original.size.width / original.size.height, width: 700)
        previews = PhotoTone.allCases.map { ($0, $0.apply(to: small)) }
    }

    /// The largest face, as shares of the picture from its top left corner.
    private static func face(_ image: CGImage) -> CGRect? {
        let r = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image).perform([r])
        guard let b = r.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width })?.boundingBox else { return nil }
        return CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
    }

    var draft: PictureDraft { draft(name: "") }
    func draft(name: String) -> PictureDraft {
        let p = poster(name: name)
        return PictureDraft(picture: PersonPicture(photo: photo), original: original,
                            avatar: toned.part(photo.avatar, aspect: 1, width: 900), poster: p.all, front: p.front)
    }
}
