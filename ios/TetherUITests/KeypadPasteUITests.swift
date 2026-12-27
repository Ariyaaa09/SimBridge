import UIKit
import XCTest

/// Copy and Paste on the Keypad (NumberEditMenu), and the SIM named above it (KeypadLine).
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

    /// The line stands above the number; a tap lists both SIMs, and the call takes the chosen one.
    func testKeypadNamesTheSimAndChangesIt() {
        launch()
        openTab("Keypad")
        let line = wait(element("keypad.line"), "no SIM above the keypad")
        XCTAssertTrue(line.label.contains("Personal"), line.label)
        XCTAssertFalse(text("Connected").exists, "the status is still over the keypad")
        sleep(1); shot("keypad")
        tap(line)
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Work'")).firstMatch
        wait(work, "the menu does not list the other SIM")
        sleep(1); shot("keypad-sims")
        work.tap()
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: NSPredicate(format: "label CONTAINS 'Work'"), evaluatedWith: element("keypad.line"))], timeout: timeout), .completed)
        for k in ["1", "2", "3"] { tap(element("key.\(k)")) }
        sleep(1); shot("keypad-number")
        tap(element("keypad.call"))
        wait(element("incall.end"))
    }

    func testKeypadSaysThatThePhoneIsAway() {
        launch(linked: false)
        openTab("Keypad")
        wait(element("key.1"))
        sleep(1); shot("keypad-away")
    }

    func testTheStatusIsOnTopOfTheSettings() {
        launch(["-TetherDemoSettings"])
        let status = wait(element("link.status"), "no status on top of the settings")
        XCTAssertTrue(status.isHittable)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Connected'")).firstMatch.exists)
        for part in ["Carrier A", "Carrier B", "82"] { XCTAssertTrue(status.label.contains(part), "\(part): \(status.label)") }
        sleep(1); shot("settings-top")
    }
}
