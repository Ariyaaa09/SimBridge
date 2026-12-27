import MetalKit
import XCTest
@testable import Tether

/// Backgrounds of conversations: the scenes are drawn and differ, photos are coloured, all is kept and cleaned up.
@MainActor
final class ChatBackgroundTests: XCTestCase {
    private var dir: URL!
    private var keep: UserDefaults!
    private let suite = "tether.tests.backgrounds"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        keep = UserDefaults(suiteName: suite); keep.removePersistentDomain(forName: suite)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir); keep.removePersistentDomain(forName: suite) }

    /// The picture in few places, 0…255.
    private func small(_ i: UIImage, _ w: Int = 11, _ h: Int = 24) -> [[Double]] {
        var p = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: PosterLayers.p3, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.interpolationQuality = .medium
        c.draw(i.cgImage!, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 0, to: p.count, by: 4).map { [Double(p[$0]), Double(p[$0 + 1]), Double(p[$0 + 2])] }
    }
    private func light(_ c: [Double]) -> Double { 0.2125 * c[0] + 0.7154 * c[1] + 0.0721 * c[2] }
    private func average(_ i: UIImage) -> [Double] { let s = small(i); return (0..<3).map { k in s.map { $0[k] }.reduce(0, +) / Double(s.count) } }

    private func plain(_ color: UIColor, _ w: Int = 300, _ h: Int = 600) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { c in color.setFill(); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    }

    func testTheScenesCompile() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("no Metal here") }
        do { _ = try device.makeLibrary(source: ChatScenes.source, options: nil) } catch { XCTFail("\(error)") }
        XCTAssertNotNil(ChatScenes.shared)
    }

    func testEverySceneIsDrawnTheRightWayUpInItsColours() throws {
        guard let scenes = ChatScenes.shared else { throw XCTSkip("no Metal here") }
        var seen: [[Double]] = []
        for kind in [ChatBackground.Kind.color, .sky, .water, .aurora] {
            for style in ChatBackground.styles(kind).indices {
                let s = try XCTUnwrap(ChatBackground(kind: kind, style: style).scene)
                let i = try XCTUnwrap(scenes.still(s, width: 220, height: 478), s.name)
                let p = small(i)
                XCTAssertGreaterThan(p.map(light).max()! - p.map(light).min()!, 12, "\(kind) \(s.name) is one plain colour")
                XCTAssertFalse(seen.contains { zip($0, average(i)).allSatisfy { abs($0 - $1) < 3 } }, "\(kind) \(s.name) looks like another one")
                seen.append(average(i))
                // The small letters on it: dark on a bright one, white on the others.
                if s.bright { XCTAssertGreaterThan(light(average(i)), 135, "\(kind) \(s.name)") } else { XCTAssertLessThan(light(average(i)), 205, "\(kind) \(s.name)") }
            }
        }
        // A clear sky is deeper above than below.
        let clear = try XCTUnwrap(ChatBackground(kind: .sky, style: 3).scene)
        XCTAssertEqual(clear.name, "Clear Sky")
        let day = small(try XCTUnwrap(scenes.still(clear, width: 220, height: 478)))
        XCTAssertLessThan(light(day[5]), light(day[day.count - 6]) - 30, "upside down")
    }

    func testAStyleThatDoesNotExistIsTheNearest() {
        XCTAssertEqual(ChatBackground(kind: .water, style: 99).scene?.name, "Deep")
        XCTAssertEqual(ChatBackground(kind: .sky, style: -1).scene?.name, "Dusk")
        XCTAssertNil(ChatBackground(kind: .photo).scene)
        XCTAssertEqual(ChatBackground(kind: .color, style: 1, colors: [[1, 2], [3]]).pair, ChatBackground(kind: .color, style: 1).pair, "broken colours")
    }

    func testBrightOrDark() {
        XCTAssertTrue(ChatBackground(kind: .color, colors: [[250, 250, 250], [230, 230, 230]]).isBright)
        XCTAssertFalse(ChatBackground(kind: .color, colors: [[20, 20, 90], [10, 10, 40]]).isBright)
        XCTAssertTrue(ChatPhoto.isBright(plain(.white))); XCTAssertFalse(ChatPhoto.isBright(plain(.black)))
    }

    /// Two colours of one's own are both in the picture, and what lies between them is no grey.
    func testOnesOwnColours() throws {
        let look = ChatBackground(kind: .color, style: 2, colors: [[250, 220, 60], [20, 60, 220]]), scene = try XCTUnwrap(look.scene)
        XCTAssertEqual(look.pair, [[250, 220, 60], [20, 60, 220]])
        let mid = scene.colors[1], spread = max(mid.x, mid.y, mid.z) - min(mid.x, mid.y, mid.z)
        XCTAssertGreaterThan(spread, 0.3)
        XCTAssertEqual(ChatBackground.between([200, 0, 0], [200, 200, 0]), [200, 100, 0])
        XCTAssertEqual(ChatBackground.between([255, 0, 0], [0, 0, 255]), [255, 0, 255])
        XCTAssertEqual(ChatBackground.between([200, 200, 200], [100, 100, 100]), [150, 150, 150])
        guard let scenes = ChatScenes.shared else { throw XCTSkip("no Metal here") }
        let p = small(try XCTUnwrap(scenes.still(scene, width: 220, height: 478)))
        XCTAssertTrue(p.contains { $0[0] > 200 && $0[2] < 140 }, "no yellow"); XCTAssertTrue(p.contains { $0[2] > 140 && $0[0] < 130 }, "no blue")
    }

    func testThePhotoStyles() {
        let photo = plain(UIColor(displayP3Red: 0.8, green: 0.4, blue: 0.2, alpha: 1)), blue: [Double] = [40, 90, 230]
        XCTAssertEqual(ChatPhoto.styled(photo, 0, blue).size, photo.size)
        let gray = average(ChatPhoto.styled(photo, 1, blue))
        XCTAssertEqual(gray[0], gray[2], accuracy: 4, "\(gray)")
        for style in 2...3 {
            let c = average(ChatPhoto.styled(photo, style, blue))
            XCTAssertGreaterThan(c[2], c[0] + 20, "style \(style) is not blue: \(c)")
        }
        XCTAssertEqual(ChatPhoto.styled(photo, 3, blue).size, photo.size, "the framing stays")
    }

    func testTheMiddleOfAPhoto() {
        let wide = ChatPhoto.middle(CGSize(width: 2000, height: 1000), aspect: 0.5)
        XCTAssertEqual(wide.width, 0.25, accuracy: 0.001); XCTAssertEqual(wide.height, 1); XCTAssertEqual(wide.midX, 0.5, accuracy: 0.001)
        let tall = ChatPhoto.middle(CGSize(width: 500, height: 2000), aspect: 0.5)
        XCTAssertEqual(tall.width, 1); XCTAssertEqual(tall.height, 0.5, accuracy: 0.001); XCTAssertEqual(tall.midY, 0.5, accuracy: 0.001)
    }

    private var files: Int { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).count }

    func testKeptByPersonAndCleanedUp() throws {
        let s = ChatBackgrounds(dir: dir, keep: keep)
        XCTAssertNil(s.of("+989120000001"))
        s.set(ChatBackground(kind: .aurora, style: 2), for: "+989120000001")
        s.set(ChatBackground(kind: .photo, bright: false), picture: plain(.red), for: "+989120000002")
        XCTAssertEqual(files, 1)
        let later = ChatBackgrounds(dir: dir, keep: keep)
        XCTAssertEqual(later.of("09120000001"), ChatBackground(kind: .aurora, style: 2), "the same person, written another way")
        let photo = try XCTUnwrap(later.of("+989120000002")), shown = try XCTUnwrap(later.photo(photo))
        XCTAssertGreaterThan(average(shown)[0], 180)
        later.set(ChatBackground(kind: .photo, bright: false), picture: plain(.blue), for: "+989120000002")
        XCTAssertEqual(files, 1, "the photo before is still there")
        later.set(nil, for: "+989120000002")
        XCTAssertNil(later.of("+989120000002")); XCTAssertEqual(files, 0)
        later.set(ChatBackground(kind: .sky), for: "")
        XCTAssertEqual(later.all.count, 1, "nobody has one")
        later.removeAll()
        XCTAssertTrue(ChatBackgrounds(dir: dir, keep: keep).all.isEmpty)
    }
}
