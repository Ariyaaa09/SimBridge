import XCTest

/// Pinned conversations and the backgrounds of conversations, used as a person would, with pictures.
final class PinsUITests: TetherUITestCase {
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }
    private func pin(_ thread: Int) -> XCUIElement { button("pin.\(thread)") }
    private func says(_ e: XCUIElement, _ format: String, _ what: String) {
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: NSPredicate(format: format), evaluatedWith: e)], timeout: timeout), .completed, "\(what): \(e.label) \(String(describing: e.value))")
    }

    func testPinnedOnesStandOnTopAndOpen() {
        launch(["-TetherDemoPins", "-TetherDemoPhoto"])
        openMessages()
        wait(pin(1), "no pinned conversation")
        XCTAssertFalse(conversation(1).exists, "pinned and still in the list")
        sleep(2); shot("pins")
        tap(pin(1))
        wait(bubble(1), "the circle did not open its conversation")
        goBack()
        wait(pin(1))
    }

    func testPinByHoldingAndUnpin() {
        launch(["-TetherDemoPhoto"])
        openMessages()
        hold(conversation(1))
        tap(button("Pin"))
        wait(pin(1), "holding a conversation did not pin it")
        sleep(2); shot("pins-one")
        hold(pin(1))
        sleep(1); shot("pins-menu")
        tap(button("Unpin"))
        wait(conversation(1), "it did not come back to the list")
        waitGone(pin(1))
    }

    func testPinBySwiping() {
        launch()
        openMessages()
        wait(conversation(1)).swipeRight()
        tap(button("Pin"))
        wait(pin(1), "swiping a conversation did not pin it")
    }

    func testEditPins() {
        launch(["-TetherDemoPins"])
        openMessages()
        let places = { (1...6).filter { self.pin($0).exists }.sorted { (self.pin($0).frame.minY.rounded(), self.pin($0).frame.minX) < (self.pin($1).frame.minY.rounded(), self.pin($1).frame.minX) } }
        wait(pin(1))
        tap(element("messages.edit")); tap(button("Edit Pins"))
        wait(button("messages.pinsDone"))
        sleep(1); shot("pins-edit")
        let before = places()
        XCTAssertEqual(before.count, 5)
        // The first one to the third place.
        pin(before[0]).press(forDuration: 0.1, thenDragTo: pin(before[2]))
        sleep(2); shot("pins-moved")
        XCTAssertEqual(places(), [before[1], before[2], before[0], before[3], before[4]])
        tap(button("pin.remove.\(before[1])"))
        waitGone(pin(before[1]), "the minus did not unpin")
        tap(wait(button("pin.add.\(before[1])")))
        wait(pin(before[1]), "the yellow pin did nothing")
        tap(button("messages.pinsDone"))
        waitGone(button("messages.pinsDone"))
    }

    func testBackgroundsFromTheName() {
        launch(["-TetherDemoThread"])
        tap(wait(element("thread.title")))
        tap(wait(button("Backgrounds"), "no Backgrounds behind the name"))
        for k in ["none", "photo", "color", "sky", "water", "aurora"] { wait(button("background.\(k)"), k) }
        sleep(4); shot("backgrounds")
        tap(button("background.sky"))
        wait(element("background.style"))
        says(element("background.style"), "label == 'Day'", "the first style")
        sleep(3); shot("background-day")
        app.swipeLeft()
        says(element("background.style"), "label == 'Haze'", "a swipe")
        tap(button("background.next"))
        says(element("background.style"), "label == 'Sunset'", "the arrow")
        sleep(3); shot("background-sunset")
        tap(button("background.set"))
        wait(element("thread.composer")); wait(element("thread.background"), "the conversation has no background")
        sleep(3); shot("chat-sunset")
        // And off again.
        tap(element("thread.title")); tap(wait(button("Backgrounds"))); tap(wait(button("background.none")))
        waitGone(element("thread.background"))
    }

    func testOtherBackgrounds() {
        for (kind, style) in [("water", "0"), ("aurora", "0"), ("sky", "4"), ("color", "1"), ("photo", "0")] {
            launch(["-TetherDemoThread", "-TetherDemoBackground", kind, style])
            wait(element("thread.background"), kind)
            sleep(4); shot("chat-\(kind)-\(style)")
            app.terminate()
        }
    }

    func testTheKeyboardOverABackground() {
        launch(["-TetherDemoThread", "-TetherDemoBackground", "aurora", "1"])
        tap(wait(element("thread.composer")))
        sleep(3); shot("chat-keyboard")
    }

    func testAPhotoAsBackground() {
        launch(["-TetherDemoThread", "-TetherDemoBackgrounds", "-TetherDemoTry", "photo"])
        tap(wait(element("thread.title")))
        wait(element("background.style"), "the photo did not open")
        sleep(3); shot("background-photo")
        tap(button("background.next")); tap(button("background.next"))
        says(element("background.style"), "label == 'Duotone'", "the styles")
        sleep(4); shot("background-duotone")
        tap(button("background.set"))
        wait(element("thread.background"))
        sleep(3); shot("chat-duotone")
    }

    func testPinsInPersian() {
        launch(["-TetherDemoPins", "-TetherDemoMessages"], persian: true)
        wait(pin(1))
        sleep(2); shot("pins-fa")
    }
}
