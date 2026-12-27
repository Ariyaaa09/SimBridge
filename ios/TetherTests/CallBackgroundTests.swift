import XCTest
@testable import Tether

/// The wallpaper behind calls: blurred, dark enough for white letters, kept over a restart, and gone when removed.
@MainActor
final class CallBackgroundTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    /// The colour at a place (shares of the picture, from its top left corner), 0…255.
    private func at(_ i: UIImage, _ x: CGFloat, _ y: CGFloat) -> [Double] {
        var p = [UInt8](repeating: 0, count: 4)
        let c = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: PosterLayers.p3, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let cg = i.cgImage!, w = CGFloat(cg.width), h = CGFloat(cg.height)
        c.interpolationQuality = .none
        c.draw(cg, in: CGRect(x: -(x * w).rounded(.down), y: -((1 - y) * h).rounded(.down), width: w, height: h))
        return p[0..<3].map(Double.init)
    }
    private func light(_ c: [Double]) -> Double { 0.2125 * c[0] + 0.7154 * c[1] + 0.0721 * c[2] }

    private func plain(_ color: UIColor, _ w: Int, _ h: Int) -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).pngData { c in color.setFill(); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    }

    func testItIsTheRightWayUpSoftAndKeepsItsColours() throws {
        let made = try XCTUnwrap(CallBackground.blurred(CallBackground.demo))
        XCTAssertEqual(made.size, CGSize(width: CallBackground.width, height: CallBackground.height))
        let top = at(made, 0.2, 0.08), bottom = at(made, 0.5, 0.95)
        XCTAssertGreaterThan(top[2], top[0] + 25, "the sky is not on top: \(top)")
        XCTAssertGreaterThan(bottom[0], bottom[2] + 60, "the hill is not below: \(bottom)")
        // Nowhere an edge: next to each other everything is nearly the same, also at the sun and the horizon.
        for x in [0.1, 0.5, 0.75, 0.9] as [CGFloat] {
            for y in stride(from: 0.02, to: 0.96, by: 0.02) as StrideTo<CGFloat> {
                XCTAssertLessThan(abs(light(at(made, x, y)) - light(at(made, x, y + 0.01))), 9, "an edge at \(x), \(y)")
            }
        }
    }

    func testWhiteLettersStayReadable() throws {
        let white = try XCTUnwrap(CallBackground.blurred(plain(.white, 900, 1950)))
        XCTAssertEqual(light(at(white, 0.5, 0.5)), 0.53 * 255, accuracy: 4)
        // A dark one is not made darker still.
        let dark = try XCTUnwrap(CallBackground.blurred(plain(UIColor(white: 0.2, alpha: 1), 900, 1950)))
        XCTAssertEqual(light(at(dark, 0.5, 0.5)), 0.2 * 255, accuracy: 4)
    }

    /// A wide photo fills the screen to its corners; what is no photo is refused.
    func testOtherShapesAndNoPhoto() throws {
        let wide = try XCTUnwrap(CallBackground.blurred(plain(UIColor(white: 0.4, alpha: 1), 2000, 700)))
        XCTAssertEqual(wide.size, CGSize(width: CallBackground.width, height: CallBackground.height))
        for (x, y) in [(0.01, 0.01), (0.99, 0.01), (0.01, 0.99), (0.99, 0.99)] as [(CGFloat, CGFloat)] { XCTAssertEqual(light(at(wide, x, y)), 102, accuracy: 4) }
        XCTAssertNil(CallBackground.blurred(Data("no photo".utf8)))
    }

    func testChosenKeptSwitchedOffAndRemoved() async throws {
        let b = CallBackground(dir: dir)
        XCTAssertNil(b.shown)
        let refused = await b.choose(Data("no photo".utf8))
        XCTAssertFalse(refused); XCTAssertNil(b.picture)
        let taken = await b.choose(CallBackground.demo)
        XCTAssertTrue(taken); XCTAssertNotNil(b.shown)
        let later = CallBackground(dir: dir)
        XCTAssertEqual(later.shown?.size, b.shown?.size, "gone after a restart")
        later.on = false
        XCTAssertNil(later.shown); XCTAssertNotNil(later.picture, "switched off, the picture stays for the next time")
        later.remove()
        XCTAssertNil(CallBackground(dir: dir).picture)
    }
}
