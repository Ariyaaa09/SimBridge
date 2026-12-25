import XCTest
@_spi(TetherApp) import TetherCore
@testable import Tether

/// The pictures given to people: written, found again after a restart, kept through edits, and taken away.
final class ContactPhotosTests: XCTestCase {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func c(_ id: Int64, _ name: String, _ number: String) -> Contact { Contact(id: id, name: name, phones: [Phone(n: number)]) }
    private func give(_ p: ContactPhotos, _ d: PictureDraft?, to c: Contact) { p.set(d, contact: c.id, name: c.name, keys: PictureOwner.keys(c)) }
    private func files() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0 != "owners.json" }.sorted() }

    func testAPhotoSurvivesARestartAndIsTakenAway() throws {
        let ada = c(1, "Ada", "09120000001"), photos = ContactPhotos(dir: dir)
        give(photos, PhotoShot.demo.draft, to: ada)
        let again = ContactPhotos(dir: dir)
        let picture = try XCTUnwrap(again.sync([ada])[1])
        XCTAssertEqual(again.avatar(picture.id)?.size.width, 900)
        let poster = try XCTUnwrap(again.poster(picture.id))
        XCTAssertEqual(poster.size.width / poster.size.height, PhotoFrame.poster, accuracy: 0.002)
        XCTAssertNotNil(again.thumb(picture.id))
        XCTAssertEqual(picture.photo?.design, PosterDesign(), "a new photo has the first design")
        let front = try XCTUnwrap(again.front(picture.id), "the person alone, for the name to stand behind")
        XCTAssertEqual(front.size, poster.size)
        XCTAssertNotEqual(front.cgImage?.alphaInfo, CGImageAlphaInfo.none); XCTAssertNotEqual(front.cgImage?.alphaInfo, .noneSkipLast)
        XCTAssertEqual(again.original(picture.id)?.size, PhotoShot.demo.original.size)
        give(again, PhotoShot.demo.draft, to: ada)
        XCTAssertEqual(files().count, 5, "the picture before it is gone")
        give(again, nil, to: ada)
        XCTAssertEqual(files(), [])
        XCTAssertTrue(ContactPhotos(dir: dir).sync([ada]).isEmpty)
    }

    func testLettersFollowTheName() throws {
        let photos = ContactPhotos(dir: dir), look = PersonPicture.Look.suggestions[0]
        let ada = c(1, "Ada", "09120000001")
        give(photos, PictureDraft(picture: PersonPicture(look: look), avatar: look.image(name: "Ada")), to: ada)
        let first = try XCTUnwrap(photos.sync([ada])[1])
        XCTAssertEqual(photos.sync([c(1, "Ann", "09120000001")])[1]?.id, first.id, "the same letter")
        let renamed = try XCTUnwrap(photos.sync([c(1, "Bea", "09120000001")])[1])
        XCTAssertNotEqual(renamed.id, first.id)
        XCTAssertNotNil(photos.avatar(renamed.id))
        XCTAssertNil(photos.avatar(first.id))
    }

    func testTonesKeepTheSize() {
        let small = PhotoShot.demo.previews.map(\.image.size)
        XCTAssertEqual(small.count, PhotoTone.allCases.count)
        XCTAssertEqual(Set(small.map(\.width)), [700])
    }

    func testCallWords() {
        XCTAssertEqual(CallText.length(CallEntry(id: 1, num: "1", date: 0, dur: 0, type: 2)), String(localized: "Canceled"))
        XCTAssertNil(CallText.length(CallEntry(id: 1, num: "1", date: 0, dur: 0, type: 3)))
        XCTAssertNotEqual(CallText.spoken(36), CallText.spoken(136))
        XCTAssertEqual(CallText.spoken(120), CallText.spoken(179), "whole minutes")
    }
}
