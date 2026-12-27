import XCTest

/// The wallpaper behind a call and its place in the settings, with a made-up wallpaper (-TetherDemoWallpaper).
final class CallBackgroundUITests: TetherUITestCase {
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    func testACallOverTheWallpaper() {
        launch(["-TetherDemoCall", "-TetherDemoWallpaper"])
        wait(element("incall.end"), "the call screen did not open")
        sleep(12); shot("wallpaper-call")   // the Simulator blurs it slowly
    }

    func testAPosterStaysBeforeTheWallpaper() {
        launch(["-TetherDemoCall", "-TetherDemoWallpaper", "-TetherDemoPhoto"])
        wait(element("incall.end"), "the call screen did not open")
        sleep(12); shot("wallpaper-poster")
    }

    func testSettings() {
        launch(["-TetherDemoWallpaper"])
        openTab("Settings")
        scrollTo(element("callBackground.choose"))
        let on = scrollTo(app.switches["callBackground.on"].firstMatch)
        sleep(6); shot("wallpaper-settings")
        XCTAssertEqual(on.value as? String, "1")
        on.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let off = expectation(for: NSPredicate(format: "value == '0'"), evaluatedWith: on)
        XCTAssertEqual(XCTWaiter().wait(for: [off], timeout: timeout), .completed, "the switch did not move")
        sleep(1); shot("wallpaper-off")
    }

    func testSettingsWithoutOneInPersian() {
        launch(["-TetherDemoSettings"], persian: true)
        sleep(3); shot("settings-fa")
        scrollTo(element("callBackground.choose"))
        XCTAssertFalse(element("callBackground.on").exists)
        shot("wallpaper-fa")
    }
}
