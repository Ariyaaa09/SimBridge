import XCTest
@_spi(TetherApp) import TetherCore
@testable import Tether

/// Posters: the styles, the person before the name, the part above the photo. With a drawn portrait whose outline is known.
final class PosterTests: XCTestCase {
    struct Dot { let r, g, b, a: Double; var light: Double { 0.2125 * r + 0.7154 * g + 0.0721 * b } }

    /// The colour at a place (shares of the picture, from its top left corner), 0…255.
    private func at(_ i: UIImage, _ x: CGFloat, _ y: CGFloat) -> Dot {
        var p = [UInt8](repeating: 0, count: 4)
        let c = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: PosterLayers.p3, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let cg = i.cgImage!, w = CGFloat(cg.width), h = CGFloat(cg.height)
        c.interpolationQuality = .none
        c.draw(cg, in: CGRect(x: -(x * w).rounded(.down), y: -((1 - y) * h).rounded(.down), width: w, height: h))
        let a = Double(p[3]) / 255
        return Dot(r: Double(p[0]) / max(a, 0.004), g: Double(p[1]) / max(a, 0.004), b: Double(p[2]) / max(a, 0.004), a: a)
    }

    private func drawn(_ s: PosterDesign.Style, _ f: (inout PosterDesign) -> Void = { _ in }) -> (all: UIImage, front: UIImage?) {
        var shot = PhotoShot.demo
        shot.photo.design!.style = s; f(&shot.photo.design!)
        return shot.poster(name: "Sara")
    }

    private func near(_ d: Dot, _ c: [Double], by: Double = 14, _ what: String, line: UInt = #line) {
        for (x, y) in zip([d.r, d.g, d.b], c) { XCTAssertEqual(x, y, accuracy: by, "\(what): \(d)", line: line) }
    }

    /// Places on the demo's poster: the wall beside the head, the jumper.
    private let wall = (x: CGFloat(0.06), y: CGFloat(0.45)), cloth = (x: CGFloat(0.5), y: CGFloat(0.9))

    func testTheFirstPosterHasTheHairInTheNameAndThePersonBeforeIt() throws {
        let shot = PhotoShot.demo
        XCTAssertGreaterThan(shot.canvas.extra, 0)
        XCTAssertTrue(shot.depth(name: "Sara"))
        let p = shot.poster(name: "Sara"), front = try XCTUnwrap(p.front)
        XCTAssertEqual(p.all.size, front.size)
        XCTAssertEqual(at(front, 0.5, 0.45).a, 1, accuracy: 0.02, "the face"); XCTAssertEqual(at(front, wall.x, wall.y).a, 0, accuracy: 0.02, "the wall")
        XCTAssertEqual(at(front, 0.5, 0.2).a, 0, accuracy: 0.02, "above the head"); XCTAssertEqual(at(front, 0.5, PosterPlace.head + 0.02).a, 1, accuracy: 0.05, "the hair")
    }

    func testTheStylesColours() {
        near(at(drawn(.seamless).all, wall.x, wall.y), [84, 85, 92], "a plain wall")
        near(at(drawn(.seamlessMono).all, wall.x, wall.y), [58, 177, 239], "a blue wall")
        let mono = at(drawn(.seamlessMono).all, cloth.x, cloth.y)
        XCTAssertEqual(mono.r, mono.g, accuracy: 4); XCTAssertEqual(mono.g, mono.b, accuracy: 4)
        let over = at(drawn(.overprint).all, cloth.x, cloth.y)
        XCTAssertGreaterThan(over.b, over.r * 1.8, "the person in the same ink: \(over)")
        XCTAssertLessThan(at(drawn(.studio).all, wall.x, wall.y).light, 70, "the dark studio")
        XCTAssertGreaterThan(at(drawn(.studio) { $0.light = true }.all, wall.x, wall.y).light, 225, "the light studio")
        let colour = at(drawn(.studio).all, cloth.x, cloth.y)
        XCTAssertGreaterThan(colour.r, colour.g * 1.5, "the person keeps their colours")
        let bw = at(drawn(.blackWhite).all, cloth.x, cloth.y)
        XCTAssertEqual(bw.r, bw.b, accuracy: 4)
        let two = at(drawn(.duotone).all, wall.x, wall.y)
        XCTAssertGreaterThan(two.r, two.g); XCTAssertGreaterThan(two.b, 90)
        near(at(drawn(.wash) { $0.solid = true }.all, wall.x, wall.y), [215, 107, 141], "Solid Background")
        let wash = at(drawn(.wash).all, wall.x, wall.y)
        XCTAssertGreaterThan(wash.r, wash.g * 1.3, "the wall washed in the colour: \(wash)")
        near(at(drawn(.seamless) { $0.color = [40, 160, 90] }.all, wall.x, wall.y), [40, 160, 90], "a colour of one's own")
    }

    /// Natural leaves the photo as it is.
    func testNaturalIsThePhoto() {
        near(at(drawn(.natural).all, 0.5, 0.45), [236, 188, 154], by: 16, "the face")
    }

    /// Above the photo it goes on in the photo's colours, without an edge.
    func testAboveThePhotoItGoesOn() {
        var shot = PhotoShot.demo
        shot.photo.poster = shot.canvas.fit(CGRect(x: 0.12, y: -0.3, width: 0.76, height: 0.76 * 0.75 / PhotoFrame.poster))
        XCTAssertLessThan(shot.photo.poster.minY, -0.2, "a good part of it is above the photo")
        let p = shot.poster(name: "Sara").all
        var last = at(p, 0.1, 0.005)
        near(last, [120, 178, 196], by: 25, "the wall's colour")
        for y in stride(from: CGFloat(0.02), to: 0.4, by: 0.01) {
            let now = at(p, 0.1, y)
            XCTAssertLessThan(abs(now.light - last.light), 14, "an edge at \(y)")
            last = now
        }
    }

    func testAFaceInTheNameTurnsDepthOff() {
        var shot = PhotoShot.demo
        shot.photo.poster = PosterCanvas(extra: 0).fit(CGRect(x: 0.3, y: 0.38, width: 0.4, height: 0.4 * 0.75 / PhotoFrame.poster))
        XCTAssertFalse(shot.depth(name: "Sara")); XCTAssertNil(shot.poster(name: "Sara").front)
        shot = .demo
        shot.photo.design!.depth = false
        XCTAssertNil(shot.poster(name: "Sara").front); XCTAssertTrue(shot.depthFits(name: "Sara"))
    }

    /// Nobody found in it: the photo with the styles that need nobody.
    func testAPhotoWithoutAPerson() {
        var shot = PhotoShot.demo
        shot.cut = nil; shot.photo.design = nil
        shot.design()
        XCTAssertEqual(shot.canvas.extra, 0); XCTAssertFalse(shot.depth(name: "Sara"))
        XCTAssertGreaterThanOrEqual(shot.photo.poster.minY, 0)
        shot.photo.design!.style = .seamless
        let p = shot.poster(name: "Sara")
        XCTAssertNil(p.front); XCTAssertEqual(p.all.size.width / p.all.size.height, PhotoFrame.poster, accuracy: 0.003)
        near(at(p.all, 0.5, 0.42), at(shotNatural(shot), 0.5, 0.42).list, by: 3, "the photo as it is")
    }
    private func shotNatural(_ s: PhotoShot) -> UIImage { var s = s; s.photo.design!.style = .natural; return s.poster(name: "").all }

    /// What a chosen photo goes through on the iPhone, with Vision itself (a drawing: it may find nobody, but must not fail).
    func testOpeningAPhoto() throws {
        let shot = try XCTUnwrap(PhotoShot.open(try XCTUnwrap(PhotoShot.demo.original.jpegData(compressionQuality: 0.9))))
        XCTAssertNotNil(shot.photo.design)
        XCTAssertEqual(shot.draft(name: "Sara").avatar.size.width, shot.draft(name: "Sara").avatar.size.height)
    }

    func testTheNamesLetters() {
        var n = PosterDesign.Name()
        let plain = n.width(of: "Danial")
        n.weight = 1
        XCTAssertGreaterThan(n.width(of: "Danial"), plain)
        n.weight = 0.5; n.face = .narrow
        XCTAssertLessThan(n.width(of: "Danial"), plain)
        XCTAssertLessThanOrEqual(n.width(of: String(repeating: "W", count: 60)), PosterPlace.box.width)
    }
}

private extension PosterTests.Dot { var list: [Double] { [r, g, b] } }
