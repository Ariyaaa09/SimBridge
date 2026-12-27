import UIKit
import XCTest

/// Copy and Paste on the Keypad (NumberEditMenu).
final class KeypadPasteUITests: TetherUITestCase {
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    /// Holds the place above the keys at a share of the screen's width.
    private func holdNumber(_ x: CGFloat = 0.5) {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.13)).press(forDuration: 1)
    }

    /// Copied in another app (this test is one): nothing is typed, the place above the keys is held, Paste puts the
    /// number there, and iOS does not ask whether the app may read it.
    func testKeypadPastesANumberOutOfACopiedText() {
        UIPasteboard.general.string = "شماره من ۰۹۱۲ ۱۲۳ ۴۵۶۷ است"
        launch()
        openTab("Keypad")
        wait(element("key.1"))
        holdNumber(0.25)
        let paste = app.menuItems["Paste"].firstMatch
        wait(paste, "holding the empty place does not offer Paste")
        XCTAssertFalse(app.menuItems["Copy"].exists, "Copy without a number")
        sleep(1); shot("keypad-paste")
        paste.tap()
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.waitForExistence(timeout: 2), "iOS asks before pasting")
        XCTAssertEqual(element("keypad.number").label.filter(\.isNumber), "09121234567")
        shot("keypad-pasted")
    }

    func testKeypadCopyAndPasteACode() {
        launch()
        openTab("Keypad")
        for k in ["*", "1", "4", "0", "#"] { tap(element("key.\(k)")) }
        holdNumber()
        wait(app.menuItems["Copy"].firstMatch, "holding a number does not offer Copy")
        sleep(1); shot("keypad-copy")
        app.menuItems["Copy"].firstMatch.tap()
        for _ in 0..<5 { tap(element("keypad.delete")) }
        XCTAssertEqual(element("keypad.number").label.trimmingCharacters(in: .whitespaces), "")
        holdNumber(0.7)
        tap(app.menuItems["Paste"].firstMatch)
        XCTAssertEqual(element("keypad.number").label, "*140#")
        // And typing goes on after it.
        tap(element("keypad.delete"))
        XCTAssertEqual(element("keypad.number").label, "*140")
    }
}
