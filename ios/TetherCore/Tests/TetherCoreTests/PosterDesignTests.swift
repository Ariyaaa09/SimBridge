import XCTest
@testable import TetherCore

final class PosterDesignTests: XCTestCase {
    private func same(_ a: CGRect, _ b: CGRect, _ what: String = "", line: UInt = #line) {
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.width, b.width), (a.height, b.height)] { XCTAssertEqual(x, y, accuracy: 0.0001, what, line: line) }
    }

    /// A head and shoulders on a photo 100 × 100: the head from `top`, 30 wide in the middle.
    private func person(top: Int) -> PersonGrid {
        var c = [UInt8](repeating: 0, count: 10_000)
        for y in top..<100 { for x in 0..<100 where (y < top + 40 ? abs(x - 50) < 15 : abs(x - 50) < 40) { c[y * 100 + x] = 255 } }
        return PersonGrid(width: 100, height: 100, cells: c)!
    }

    func testAPictureFromBeforeStillOpens() throws {
        let old = #"{"id":"a","photo":{"avatar":[[0,0],[1,1]],"poster":[[0,0],[0.5,1]],"tone":"mono"}}"#
        let p = try JSONDecoder().decode(PersonPicture.self, from: Data(old.utf8))
        XCTAssertEqual(p.photo?.tone, "mono"); XCTAssertNil(p.photo?.design)
    }

    func testADesignIsKept() throws {
        var d = PosterDesign(style: .wash)
        d.color = [215, 107, 141]; d.shade = 0.7; d.solid = true; d.depth = false; d.name.face = .serif; d.name.weight = 0.8; d.name.color = [1, 2, 3]
        XCTAssertEqual(try JSONDecoder().decode(PosterDesign.self, from: JSONEncoder().encode(d)), d)
        let later = String(data: try JSONEncoder().encode(d), encoding: .utf8)!.replacingOccurrences(of: "wash", with: "hologram")
        XCTAssertEqual(try JSONDecoder().decode(PosterDesign.self, from: Data(later.utf8)).style, .natural, "a style of a later version")
    }

    func testShades() {
        let c = [200.0, 100, 50]
        XCTAssertEqual(PosterDesign.shaded(c, 0.5, dim: 0.5), c)
        XCTAssertTrue(zip(PosterDesign.shaded(c, 0, dim: 0.5), c).allSatisfy { $0 > $1 }, "paler")
        let strong = PosterDesign.shaded(c, 1, dim: 0.5)
        XCTAssertTrue(zip(strong, c).allSatisfy { $0 < $1 } && strong.allSatisfy { $0 >= 0 }, "stronger")
    }

    func testTheCanvasAndThePhotoSayTheSamePlace() {
        let c = PosterCanvas(extra: 0.4), f = CGRect(x: 0.1, y: -0.2, width: 0.5, height: 0.9)
        same(c.photo(c.whole(f)), f)
        XCTAssertGreaterThanOrEqual(c.whole(f).minY, 0)
        same(PosterCanvas(extra: 0).whole(f), f)
    }

    func testTheFirstFramePutsTheHairIntoTheName() {
        let size = CGSize(width: 1500, height: 2000), face = CGRect(x: 0.35, y: 0.25, width: 0.3, height: 0.25)
        let c = PosterCanvas(extra: PosterCanvas.extra(for: size)), f = c.first(size: size, face: face, head: 0.15)
        XCTAssertEqual((0.15 - f.minY) / f.height, PosterPlace.head, accuracy: 0.001)
        XCTAssertEqual(f.width * size.width / (f.height * size.height), PhotoFrame.poster, accuracy: 0.001, "the shape of the screen")
        XCTAssertEqual(face.midX, f.midX, accuracy: 0.001)
        XCTAssertLessThan(f.minY, 0, "it reaches into the part above the photo"); XCTAssertGreaterThanOrEqual(f.minY, -c.extra)
        let without = PosterCanvas(extra: 0).first(size: size, face: face, head: 0.15)
        XCTAssertGreaterThanOrEqual(without.minY, 0); XCTAssertLessThanOrEqual(without.maxY, 1.0001)
    }

    func testFitStaysOnTheCanvas() {
        for extra in [0.0, 0.5] as [CGFloat] {
            for f in [CGRect(x: -0.5, y: -2, width: 0.4, height: 0.8), CGRect(x: 0.9, y: 0.9, width: 1.4, height: 2.8), CGRect(x: 0.2, y: 0.1, width: 0.3, height: 0.6)] {
                let r = PosterCanvas(extra: extra).fit(f)
                XCTAssertGreaterThanOrEqual(r.minX, -0.0001); XCTAssertLessThanOrEqual(r.maxX, 1.0001)
                XCTAssertGreaterThanOrEqual(r.minY, -extra - 0.0001); XCTAssertLessThanOrEqual(r.maxY, 1.0001)
                XCTAssertEqual(r.width / r.height, f.width / f.height, accuracy: 0.001)
            }
        }
    }

    func testThePersonsOutline() {
        let g = person(top: 20)
        XCTAssertEqual(g.head(face: CGRect(x: 0.4, y: 0.3, width: 0.2, height: 0.2)) ?? 0, 0.2, accuracy: 0.011)
        XCTAssertFalse(g.touchesTop); XCTAssertTrue(person(top: 0).touchesTop); XCTAssertFalse(g.isEmpty)
        XCTAssertEqual(g.covered(CGRect(x: 0.4, y: 0.3, width: 0.1, height: 0.1)), 1); XCTAssertEqual(g.covered(CGRect(x: 0, y: 0, width: 0.1, height: 0.1)), 0)
        XCTAssertTrue(PersonGrid(width: 10, height: 10, cells: [UInt8](repeating: 0, count: 100))!.isEmpty)
        XCTAssertNil(PersonGrid(width: 10, height: 10, cells: [1]))
    }

    /// The hair may come up into the name; a face in front of it may not.
    func testTheNameStaysReadable() {
        let g = person(top: 20)
        func frame(headAt y: CGFloat) -> CGRect { CGRect(x: 0.27, y: 0.2 - y, width: 0.46, height: 1) }
        XCTAssertTrue(g.leavesNameReadable(frame: frame(headAt: 0.29), text: 0.5))
        XCTAssertFalse(g.leavesNameReadable(frame: frame(headAt: 0.15), text: 0.5))
    }
}
