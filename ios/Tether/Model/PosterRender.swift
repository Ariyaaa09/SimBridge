import CoreImage
import CoreImage.CIFilterBuiltins
import TetherCore
import UIKit
import Vision

/// SimBridge: the person of a photo, found on this iPhone (nothing leaves it).
struct PersonCut {
    /// White where the person is, soft at the edges; as large as the photo or smaller.
    let mask: CGImage
    let grid: PersonGrid
    let head: CGFloat?

    init?(mask: CGImage, face: CGRect?) {
        guard let g = Self.grid(mask), !g.isEmpty else { return nil }
        self.mask = mask; grid = g; head = g.head(face: face)
    }

    /// Slow: not on the main thread. The subject as Photos lifts it, or the people as the camera finds them.
    static func find(in image: CGImage, face: CGRect?) -> PersonCut? {
        let handler = VNImageRequestHandler(cgImage: image)
        if #available(iOS 17, *) {
            let r = VNGenerateForegroundInstanceMaskRequest()
            if (try? handler.perform([r])) != nil, let found = r.results?.first,
               let b = try? found.generateScaledMaskForImage(forInstances: chosen(found, face: face), from: handler),
               let cut = gray(b).flatMap({ PersonCut(mask: $0, face: face) }) { return cut }
        }
        let r = VNGeneratePersonSegmentationRequest()
        r.qualityLevel = .accurate; r.outputPixelFormat = kCVPixelFormatType_OneComponent8
        guard (try? handler.perform([r])) != nil, let b = r.results?.first?.pixelBuffer else { return nil }
        return gray(b).flatMap { PersonCut(mask: $0, face: face) }
    }

    /// The subject that has the face; all of them when no face was found.
    @available(iOS 17, *)
    private static func chosen(_ o: VNInstanceMaskObservation, face: CGRect?) -> IndexSet {
        guard let face, o.allInstances.count > 1 else { return o.allInstances }
        let b = o.instanceMask
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_OneComponent8, let base = CVPixelBufferGetBaseAddress(b) else { return o.allInstances }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b)
        let x = min(max(Int(face.midX * CGFloat(w)), 0), w - 1), y = min(max(Int(face.midY * CGFloat(h)), 0), h - 1)
        let id = Int(base.load(fromByteOffset: y * CVPixelBufferGetBytesPerRow(b) + x, as: UInt8.self))
        return id > 0 ? IndexSet(integer: id) : o.allInstances
    }

    private static func gray(_ b: CVPixelBuffer) -> CGImage? {
        let i = CIImage(cvPixelBuffer: b, options: [.colorSpace: NSNull()])
        let r = CIVector(x: 1, y: 0, z: 0, w: 0)
        let g = i.applyingFilter("CIColorMatrix", parameters: ["inputRVector": r, "inputGVector": r, "inputBVector": r])
        return PosterLayers.context.createCGImage(g, from: i.extent, format: .RGBA8, colorSpace: PosterLayers.p3)
    }

    private static func grid(_ mask: CGImage) -> PersonGrid? {
        let w = 160, h = max(1, Int((160 * CGFloat(mask.height) / CGFloat(max(mask.width, 1))).rounded()))
        var cells = [UInt8](repeating: 0, count: w * h)
        let drawn = cells.withUnsafeMutableBytes { p -> Bool in
            // The mask carries its values as Display P3 numbers: drawn into the gray of the same curve they stay what they are.
            guard let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2),
                  let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: space, bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(mask, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? PersonGrid(width: w, height: h, cells: cells) : nil
    }
}

extension PersonGrid {
    /// The part above the photo a poster may use: none when the photo cuts the head off.
    func canvas(size: CGSize, extend: Bool) -> PosterCanvas { PosterCanvas(extra: extend && !touchesTop ? PosterCanvas.extra(for: size) : 0) }
}

/// A photo taken apart for a poster: the person, what is behind them (filled in where they stood) and the part above the
/// photo. Drawn once; every style is then only a few steps away.
final class PosterLayers: @unchecked Sendable {
    static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    /// Colours are mixed as they are written (not in linear light), so a style's numbers are those on the screen.
    static let context = CIContext(options: [.workingColorSpace: p3, .cacheIntermediates: false])

    let canvas: PosterCanvas
    let hasPerson: Bool
    private let area: CGRect
    private let photo: CIImage, person: CIImage, back: CIImage, mist: CIImage, mask: CIImage

    /// `width`: at most this many pixels wide.
    init?(_ image: CGImage, cut: PersonCut?, extend: Bool, width: CGFloat) {
        let k = min(1, width / CGFloat(image.width))
        let w = (CGFloat(image.width) * k).rounded(), h = (CGFloat(image.height) * k).rounded()
        guard w > 8, h > 8 else { return nil }
        let below = CGRect(x: 0, y: 0, width: w, height: h)
        let size = CGSize(width: image.width, height: image.height)
        canvas = cut?.grid.canvas(size: size, extend: extend) ?? PosterCanvas(extra: 0)
        let extra = (h * canvas.extra).rounded()
        area = CGRect(x: 0, y: 0, width: w, height: h + extra)
        let input = CIImage(cgImage: image).scaled(to: below)
        guard let cut, let mask = Self.bake(CIImage(cgImage: cut.mask).scaled(to: below).levels(0.1, 0.9), below) else {
            guard let p = Self.bake(input, below) else { return nil }
            hasPerson = false; photo = p; person = p; back = p; mist = p; self.mask = p
            return
        }
        hasPerson = true
        let clear = CIImage(color: .clear).cropped(to: below)
        // At the outline the photo's pixels are half background: the person's own colour runs out to the edge instead, so
        // no rim of the old background shows before the name or a new colour.
        let inside = mask.levels(0.86, 0.99)
        let own = input.spread(from: inside, clear, [w * 0.004, w * 0.02], rest: input)
        // Behind the person: their place filled from around it.
        let hole = mask.applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": w * 0.012]).cropped(to: below).levels(0.02, 0.3)
        let guessed = input.spread(from: hole.inverted, clear, [w * 0.03, w * 0.1], rest: input.blended(over: clear, mask: hole.inverted).blurred(w * 0.35).solid(below))
        // The guess only where the person stands: right beside them the photo is still itself.
        let close = mask.applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": max(1, w * 0.002)]).cropped(to: below).levels(0, 0.25)
        let filled = guessed.blended(over: input, mask: close)
        guard let own = Self.bake(own, below), let filled = Self.bake(filled, below) else { return nil }
        var behind = filled
        if extra > 0 {
            // Above its edge the photo goes on mirrored, softer the higher it gets; the edge itself is lost in the blur.
            let mirrored = filled.transformed(by: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 2 * h))
            let tall = filled.composited(over: mirrored).cropped(to: area)
            let soft = tall.clampedToExtent().applyingFilter("CIMaskedVariableBlur", parameters: [
                "inputMask": Self.ramp(white: h + 0.01 * w, black: h - 0.2 * w).cropped(to: area), "inputRadius": w * 0.022]).cropped(to: area)
            let far = tall.blurred(w * 0.11)
            behind = far.blended(over: soft, mask: Self.ramp(white: h + extra * 0.85, black: h - 0.02 * w).cropped(to: area))
        }
        let dark = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: area)
        guard let back = Self.bake(behind, area), let tallMask = Self.bake(mask.composited(over: dark), area),
              let mist = Self.bake(filled.blurred(w * 0.24).adjusted(saturation: 1.15, contrast: 1.05, brightness: -0.03), below) else { return nil }
        self.mask = tallMask; self.back = back
        self.person = own.composited(over: dark)
        // The photo itself where nothing was added: only the part near its upper edge is softened.
        let whole = extra > 0 ? input.blended(over: back, mask: tallMask) : input
        guard let photo = Self.bake(whole, area) else { return nil }
        self.photo = photo
        self.mist = mist.scaled(to: area)
    }

    /// The poster (all of it) and, when there is a person, only them, to stand in front of the name.
    func draw(_ d: PosterDesign) -> (all: CGImage, front: CGImage?)? {
        let s = !hasPerson && d.style.needsPerson ? .natural : d.style
        let color = d.color ?? Self.own(s), strong = PosterDesign.shaded(color, d.shade, dim: 0.55)
        var front = person, behind = back, all: CIImage?
        switch s {
        case .natural:
            all = photo
        case .gradient:
            behind = d.color == nil && d.shade == 0.5 ? mist : Self.gradient(PosterDesign.shaded(color, d.shade * 0.8, dim: 0.5), strong.map { $0 * 0.42 }, area)
        case .seamless:
            behind = Self.plain(strong, area)
        case .seamlessMono:
            behind = Self.plain(strong, area); front = person.adjusted(saturation: 0, contrast: 1.06)
        case .overprint:
            behind = Self.plain(strong, area); front = person.levels(0, 0.93).mapped([4, 9, 14], strong)
        case .studio, .blackWhite:
            // The background falls back into the dark (or the light): only a hint of it stays.
            let hint = back.adjusted(saturation: s == .studio ? 0.4 : 0).applyingFilter("CIGammaAdjust", parameters: ["inputPower": d.light ? 0.8 : 1.5])
            behind = d.light ? hint.times(0.12, plus: 0.87) : hint.times(0.36, plus: 0.01)
            front = s == .studio ? person.adjusted(contrast: 1.05) : person.adjusted(saturation: 0, contrast: 1.12)
            if !hasPerson { all = photo.adjusted(saturation: 0, contrast: 1.12) }
        case .duotone, .wash:
            let dark = s == .wash ? strong.map { max(0, $0 * 0.3 - (strong.max()! - $0) * 0.2) } : Self.partner(strong), light = s == .wash ? strong.map { $0 + (255 - $0) * 0.4 } : strong
            front = person.levels(0, 0.94).mapped(dark, light)
            behind = d.solid ? Self.plain(s == .wash ? strong : dark.map { $0 * 1.25 }, area) : back.levels(0, 0.94).mapped(dark, light)
            if !hasPerson || !d.solid { all = photo.levels(0, 0.94).mapped(dark, light) }
        }
        guard let whole = Self.context.createCGImage(all ?? front.blended(over: behind, mask: mask), from: area, format: .RGBA8, colorSpace: Self.p3) else { return nil }
        guard hasPerson else { return (whole, nil) }
        let clear = CIImage(color: .clear).cropped(to: area)
        return (whole, Self.context.createCGImage(front.blended(over: clear, mask: mask), from: area, format: .RGBA8, colorSpace: Self.p3))
    }

    /// The colour a style begins with (measured on the owner's iPhone).
    static func own(_ s: PosterDesign.Style) -> [Double] {
        switch s {
        case .seamlessMono, .overprint: [58, 177, 239]
        case .duotone: [240, 158, 122]
        case .wash: [215, 107, 141]
        default: [84, 85, 92]
        }
    }

    /// The dark colour that goes with a duotone's light one: across the colour wheel, as violet with orange.
    static func partner(_ light: [Double]) -> [Double] {
        let c = UIColor(red: light[0] / 255, green: light[1] / 255, blue: light[2] / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let d = UIColor(hue: (h + 0.71).truncatingRemainder(dividingBy: 1), saturation: s < 0.05 ? 0 : 0.95, brightness: 0.44, alpha: 1)
        var r: CGFloat = 0, g: CGFloat = 0, l: CGFloat = 0
        d.getRed(&r, green: &g, blue: &l, alpha: &a)
        return [r, g, l].map { Double(min(max($0, 0), 1)) * 255 }
    }

    // MARK: Pieces

    static func color(_ c: [Double]) -> CIColor {
        CIColor(red: min(max(c[0], 0), 255) / 255, green: min(max(c[1], 0), 255) / 255, blue: min(max(c[2], 0), 255) / 255, alpha: 1, colorSpace: p3) ?? .gray
    }

    /// One colour, a breath darker towards the top.
    private static func plain(_ c: [Double], _ area: CGRect) -> CIImage {
        let f = CIFilter.linearGradient()
        f.point0 = CGPoint(x: 0, y: area.height); f.point1 = CGPoint(x: 0, y: area.height * 0.72)
        f.color0 = color(c.map { $0 * 0.9 }); f.color1 = color(c)
        return (f.outputImage ?? CIImage(color: color(c))).cropped(to: area)
    }

    private static func gradient(_ top: [Double], _ bottom: [Double], _ area: CGRect) -> CIImage {
        let f = CIFilter.smoothLinearGradient()
        f.point0 = CGPoint(x: area.width * 0.15, y: area.height); f.point1 = CGPoint(x: area.width * 0.85, y: area.height * 0.1)
        f.color0 = color(top); f.color1 = color(bottom)
        return (f.outputImage ?? CIImage(color: color(top))).cropped(to: area)
    }

    private static func ramp(white: CGFloat, black: CGFloat) -> CIImage {
        let f = CIFilter.smoothLinearGradient()
        f.point0 = CGPoint(x: 0, y: white); f.point1 = CGPoint(x: 0, y: black)
        f.color0 = color([255, 255, 255]); f.color1 = color([0, 0, 0])
        return f.outputImage ?? CIImage(color: .black)
    }

    private static func bake(_ i: CIImage, _ area: CGRect) -> CIImage? {
        context.createCGImage(i, from: area, format: .RGBA8, colorSpace: p3).map { CIImage(cgImage: $0) }
    }
}

private extension CIImage {
    func scaled(to r: CGRect) -> CIImage {
        guard extent.width > 0, extent.height > 0, extent.size != r.size || extent.origin != r.origin else { return self }
        // Its edge pixels go on outwards while it is scaled, or the edge would turn half transparent.
        return clampedToExtent().transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: r.width / extent.width, y: r.height / extent.height)).cropped(to: r)
    }
    func blurred(_ radius: CGFloat) -> CIImage { clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: extent) }

    /// This where the mask is white, `other` where it is black.
    func blended(over other: CIImage, mask: CIImage) -> CIImage {
        applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: other, kCIInputMaskImageKey: mask])
    }

    /// `low` becomes black and `high` white.
    func levels(_ low: CGFloat, _ high: CGFloat) -> CIImage { times(1 / (high - low), plus: -low / (high - low)) }
    func times(_ k: CGFloat, plus b: CGFloat) -> CIImage {
        applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
                                                     "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0), "inputBiasVector": CIVector(x: b, y: b, z: b, w: 0)])
            .applyingFilter("CIColorClamp")
    }
    var inverted: CIImage { times(-1, plus: 1) }

    func adjusted(saturation: CGFloat = 1, contrast: CGFloat = 1, brightness: CGFloat = 0) -> CIImage {
        applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation, kCIInputContrastKey: contrast, kCIInputBrightnessKey: brightness])
            .applyingFilter("CIColorClamp")
    }

    /// Its light and dark in two colours.
    func mapped(_ dark: [Double], _ light: [Double]) -> CIImage {
        applyingFilter("CIFalseColor", parameters: ["inputColor0": PosterLayers.color(dark), "inputColor1": PosterLayers.color(light)])
    }

    /// The colours of a part-transparent picture without its transparency.
    func solid(_ area: CGRect) -> CIImage { unpremultiplyingAlpha().settingAlphaOne(in: area).cropped(to: area) }

    /// The picture where `mask` is white; around it its colours run on outwards, `radii` far, and then comes `rest`.
    func spread(from mask: CIImage, _ clear: CIImage, _ radii: [CGFloat], rest: CIImage) -> CIImage {
        let part = blended(over: clear, mask: mask)
        let outer = radii.sorted(by: >).reduce(rest) { below, r in
            part.blurred(r).solid(extent).blended(over: below, mask: mask.blurred(r).levels(0.02, 0.2))
        }
        return blended(over: outer, mask: mask)
    }
}

/// The letters of a poster's name.
extension PosterDesign.Name {
    func font(_ size: CGFloat) -> UIFont {
        // 0 thin, 0.5 medium, 1 black.
        let w = weight < 0.5 ? -0.6 + (0.23 + 0.6) * weight * 2 : 0.23 + (0.62 - 0.23) * (weight - 0.5) * 2
        let weight = UIFont.Weight(CGFloat(w))
        if face == .narrow { return .systemFont(ofSize: size, weight: weight, width: .condensed) }
        let f = UIFont.systemFont(ofSize: size, weight: weight)
        guard face != .plain else { return f }
        return f.fontDescriptor.withDesign(face == .serif ? .serif : .rounded).map { UIFont(descriptor: $0, size: size) } ?? f
    }

    /// How wide the name is, in shares of the poster's width.
    func width(of name: String) -> CGFloat {
        let w = NSAttributedString(string: name, attributes: [.font: font(PosterPlace.nameSize)]).size().width / 440
        return min(w, PosterPlace.box.width - 0.06)
    }

    /// 0…255, or nil for the picture's own light.
    var shown: [Double]? { color.map { PosterDesign.shaded($0, shade, dim: 0.08) } }
}

extension PhotoShot {
    /// The part above the photo this poster uses.
    var canvas: PosterCanvas { cut?.grid.canvas(size: original.size, extend: photo.design?.extend ?? false) ?? PosterCanvas(extra: 0) }

    /// The person stands before the name: wanted, possible, and the name can still be read.
    func depth(name: String) -> Bool {
        guard let d = photo.design, d.depth else { return false }
        return depthFits(name: name)
    }
    func depthFits(name: String) -> Bool {
        guard let d = photo.design, let cut else { return false }
        return cut.grid.leavesNameReadable(frame: photo.poster, text: d.name.width(of: name))
    }

    /// A photo just chosen, or one from before posters had a design: the first design, and the frame for it.
    mutating func design(again: Bool = false) {
        guard photo.design == nil || again else { return }
        photo.design = PosterDesign()
        photo.poster = canvas.first(size: original.size, face: face, head: cut?.head)
    }

    /// The finished poster and its person, as large as a call needs them.
    func poster(name: String) -> (all: UIImage, front: UIImage?) {
        let width = min(original.size.width, 1320 / max(photo.poster.width, 0.05))
        guard let d = photo.design, let cg = toned.cgImage, let layers = PosterLayers(cg, cut: cut, extend: d.extend, width: width), let drawn = layers.draw(d) else {
            return (toned.part(PosterCanvas(extra: 0).fit(photo.poster), aspect: PhotoFrame.poster, width: 1320), nil)
        }
        let f = layers.canvas.whole(photo.poster)
        return (UIImage(cgImage: drawn.all).part(f, aspect: PhotoFrame.poster, width: 1320),
                depth(name: name) ? drawn.front.map { UIImage(cgImage: $0).part(f, aspect: PhotoFrame.poster, width: 1320, clear: true) } : nil)
    }
}
