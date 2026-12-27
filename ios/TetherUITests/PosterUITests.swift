import XCTest

/// Customize › Poster with the drawn portrait (-TetherDemoPicture poster), used as a person would, with pictures.
final class PosterUITests: TetherUITestCase {
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func open(_ extra: [String] = []) {
        launch(["-TetherDemoContact", "-TetherDemoEdit", "-TetherDemoPicture", "poster"] + extra)
        // Several pages open one after the other: a busy Mac takes its time.
        XCTAssertTrue(element("poster.style").waitForExistence(timeout: 60), "the poster page did not open")
    }

    private func swipe(_ left: Bool) {
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.85 : 0.15, dy: 0.6)), b = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.2 : 0.8, dy: 0.6))
        a.press(forDuration: 0.05, thenDragTo: b)
    }

    func testEveryStyleBySwiping() {
        open()
        for (i, title) in ["Natural", "Gradient Backdrop", "Seamless Background", "Seamless Background Mono", "Overprint", "Studio", "Black & White", "Duotone", "Color Wash"].enumerated() {
            if i > 0 { swipe(true) }
            let there = expectation(for: NSPredicate(format: "label == %@", title), evaluatedWith: element("poster.style"))
            XCTAssertEqual(XCTWaiter().wait(for: [there], timeout: timeout), .completed, "\(title) did not come, there is \(element("poster.style").label)")
            sleep(7); shot("poster-\(i + 1)")   // the Simulator draws them slowly
        }
        swipe(false)
        let back = expectation(for: NSPredicate(format: "label == 'Duotone'"), evaluatedWith: element("poster.style"))
        XCTAssertEqual(XCTWaiter().wait(for: [back], timeout: timeout), .completed, "no way back")
    }

    func testFontAndColor() {
        open()
        tap(element("poster.name"))
        tap(wait(element("poster.font.serif")))
        tap(element("poster.swatch.4"))
        wait(element("poster.shade"), "a colour has no shades")
        element("poster.weight").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        sleep(8); shot("poster-font")
        element("poster.closePanel").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        waitGone(element("poster.weight"))
        XCTAssertTrue(button("Done").exists)
    }

    func testTheMenuAndSolidBackground() {
        open(["-TetherDemoStyle", "wash"])
        sleep(12)
        tap(element("poster.more"))
        wait(button("Extend Poster")); wait(button("Depth Effect"))
        sleep(1); shot("poster-menu")
        tap(button("Solid Background"))
        sleep(8); shot("poster-solid")
        tap(element("poster.color"))
        tap(wait(element("poster.swatch.5")))
        sleep(8); shot("poster-color")
    }

    func testDoneShowsItInACall() {
        open()
        tap(button("Done"))
        wait(button("picture.customize")); sleep(1); shot("poster-review")
    }

    func testThePosterInACall() {
        launch(["-TetherDemoCall", "-TetherDemoPhoto"])
        wait(element("incall.end")); wait(text("Sara Ahmadi"))
        sleep(2); shot("poster-call")
        tap(element("incall.keypad"))
        tap(element("dtmf.5"))
        sleep(1); shot("poster-call-keypad")
    }
}
