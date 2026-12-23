import XCTest
@testable import TetherCore

final class PersonPictureTests: XCTestCase {
    private func c(_ id: Int64, _ name: String, _ numbers: String...) -> Contact { Contact(id: id, name: name, phones: numbers.map { Phone(n: $0) }) }
    private func owner(_ c: Contact, _ id: String = "p") -> PictureOwner {
        PictureOwner(picture: PersonPicture(id: id), contact: c.id, name: c.name, keys: PictureOwner.keys(c))
    }

    func testAPictureStaysWithItsPerson() {
        let ada = c(1, "Ada", "+989120000001"), bob = c(2, "Bob", "+989120000002")
        let o = [owner(ada)]
        XCTAssertEqual(PictureOwner.match(o, [ada, bob]), [1: 0])
        XCTAssertEqual(PictureOwner.match(o, [c(1, "Ada L.", "09120000001"), bob]), [1: 0], "renamed")
        XCTAssertEqual(PictureOwner.match(o, [c(1, "Ada", "09120000009"), bob]), [1: 0], "a new number")
        XCTAssertEqual(PictureOwner.match(o, [c(7, "Ada", "09120000001"), bob]), [7: 0], "the Android phone gave a new id")
        XCTAssertEqual(PictureOwner.match(o, []), [:])
    }

    func testAPictureIsNotHandedToSomebodyElse() {
        let ada = c(1, "Ada", "+989120000001", "+982100000000")
        let o = [owner(ada)]
        XCTAssertEqual(PictureOwner.match(o, [ada, c(2, "Bob", "02100000000")]), [1: 0], "a shared landline")
        XCTAssertEqual(PictureOwner.match(o, [c(2, "Bob", "02100000000")]), [:], "Ada is gone")
        XCTAssertEqual(PictureOwner.match(o, [c(1, "Bob", "09120000002")]), [:], "the id now belongs to Bob")
    }

    func testAPictureForAContactJustMadeFindsItsId() {
        let o = PictureOwner(picture: PersonPicture(id: "p"), contact: -1, name: "Ada", keys: PictureOwner.keys(c(0, "", "09120000001")))
        XCTAssertEqual(PictureOwner.match([o], [c(5, "Ada", "+989120000001")]), [5: 0])
    }

    func testFirstFrames() {
        let wide = CGSize(width: 4000, height: 3000)
        let round = PhotoFrame.first(size: wide, aspect: 1, face: nil, share: 0.42, height: 0.5)
        XCTAssertEqual(round.width * 4000, round.height * 3000, accuracy: 0.01, "square")
        XCTAssertEqual(round.midX, 0.5, accuracy: 0.001)
        XCTAssertEqual(round.height, 1, accuracy: 0.001)
        for size in [wide, CGSize(width: 3000, height: 4000), CGSize(width: 1179, height: 2556), CGSize(width: 900, height: 9000)] {
            for face in [nil, CGRect(x: 0.9, y: 0.02, width: 0.08, height: 0.1), CGRect(x: 0.3, y: 0.3, width: 0.3, height: 0.3)] {
                for aspect in [1, PhotoFrame.poster] {
                    let f = PhotoFrame.first(size: size, aspect: aspect, face: face, share: 0.4, height: 0.42)
                    XCTAssertEqual(f.width * size.width / (f.height * size.height), aspect, accuracy: 0.001)
                    XCTAssertGreaterThanOrEqual(f.minX, 0); XCTAssertGreaterThanOrEqual(f.minY, 0)
                    XCTAssertLessThanOrEqual(f.maxX, 1.0001); XCTAssertLessThanOrEqual(f.maxY, 1.0001)
                }
            }
        }
        XCTAssertEqual(PhotoFrame.first(size: wide, aspect: 1, face: .zero, share: 0.42, height: 0.5), round, "no face at all")
        let face = CGRect(x: 0.4, y: 0.4, width: 0.1, height: 0.13)
        let close = PhotoFrame.first(size: wide, aspect: 1, face: face, share: 0.42, height: 0.5)
        XCTAssertEqual(close.midX, face.midX, accuracy: 0.001)
        XCTAssertEqual(face.width / close.width, 0.4, accuracy: 0.03)
    }
}
