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
        launch(["-TetherDemoPins", "-TetherDemoPhoto", "-TetherDemoMessages"])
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

    /// The menu is that of the circle under the finger, not of its neighbour.
    func testTheMenuOfOneAmongMany() {
        launch(["-TetherDemoPins", "-TetherDemoMessages"])
        hold(wait(pin(2)))
        sleep(1); shot("pins-menu-many")
        tap(button("Unpin"))
        waitGone(pin(2), "another one was unpinned")
        for t in [1, 3, 5] { XCTAssertTrue(pin(t).exists, "\(t) is gone") }
        wait(conversation(2))
    }

    func testTheMenuOfTheSecondFavourite() {
        launch(["-TetherDemoPhoto"])
        openTab("Calls")
        hold(wait(element("favourite.card.1")))
        sleep(1); shot("favourite-menu")
        tap(button("Contact Info"))
        wait(element("contact.detail"))
        sleep(2); shot("favourite-card")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Daniel'")).firstMatch.waitForExistence(timeout: 5), "somebody else's card")
    }

    func testPinBySwiping() {
        launch()
        openMessages()
        wait(conversation(1)).swipeRight()
        tap(button("Pin"))
        wait(pin(1), "swiping a conversation did not pin it")
    }

    func testEditPins() {
        launch(["-TetherDemoPins", "-TetherDemoMessages"])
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

    /// The page behind the name, at Backgrounds.
    private func openBackgrounds() {
        tap(wait(element("thread.title")))
        tap(wait(element("conversation.part.backgrounds"), "no Backgrounds behind the name"))
        wait(button("background.none"))
    }

    func testThePersonBehindTheName() {
        launch(["-TetherDemoThread", "-TetherDemoPhoto"])
        tap(wait(element("thread.title")))
        wait(button("conversation.call")); wait(app.switches["Hide Alerts"])
        sleep(2); shot("conversation-info")
        let pinned = app.switches["Pin Conversation"].firstMatch
        XCTAssertEqual(pinned.value as? String, "0")
        pinned.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        says(pinned, "value == '1'", "the switch")
        tap(button("conversation.card"))
        wait(element("contact.detail"), "no contact card")
        sleep(1); shot("conversation-card")
        goBack(); goBack(); goBack()
        wait(pin(1), "not pinned from the page")
    }

    func testBackgroundsFromTheName() {
        launch(["-TetherDemoThread", "-TetherDemoPhoto"])
        openBackgrounds()
        for k in ["none", "photo", "color", "sky", "water", "aurora"] { wait(button("background.\(k)"), k) }
        sleep(5); shot("backgrounds")
        tap(button("background.sky"))
        wait(element("background.style"))
        says(element("background.style"), "label == 'Dusk'", "the first style")
        sleep(3); shot("background-dusk")
        app.swipeLeft()
        says(element("background.style"), "label == 'Haze'", "a swipe")
        element("background.dot.2").tap()
        says(element("background.style"), "label == 'Sunset'", "a dot")
        sleep(3); shot("background-sunset")
        tap(button("background.set"))
        wait(element("thread.composer")); wait(element("thread.background"), "the conversation has no background")
        sleep(3); shot("chat-sunset")
        // And off again.
        openBackgrounds()
        tap(button("background.none"))
        wait(element("thread.composer")); waitGone(element("thread.background"))
    }

    func testAColourAndASuggestion() {
        launch(["-TetherDemoThread"])
        openBackgrounds()
        tap(button("background.color"))
        wait(element("background.style")); wait(element("background.first"))
        sleep(3); shot("background-color")
        tap(button("background.cancel"))
        wait(button("background.none"))
        tap(scrollTo(button("background.suggestion.0")))
        says(element("background.style"), "label == 'Purple'", "the suggestion")
        sleep(3); shot("background-purple")
        tap(button("background.set"))
        wait(element("thread.background"))
    }

    func testOtherBackgrounds() {
        for (kind, style) in [("water", "0"), ("water", "3"), ("aurora", "0"), ("sky", "3"), ("sky", "4"), ("color", "0"), ("photo", "0")] {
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
        element("background.dot.2").tap()
        says(element("background.style"), "label == 'Duotone'", "the styles")
        sleep(4); shot("background-duotone")
        tap(button("background.set"))
        wait(element("thread.background"))
        sleep(3); shot("chat-duotone")
    }

    func testSearchFindsPeopleFirstAndOpensThem() {
        launch(["-TetherDemoPhoto"])
        openMessages()
        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        tap(field)
        field.typeText("sara")
        wait(element("searchPerson.1"), "her conversation is not there")
        XCTAssertFalse(element("searchHit.1").exists, "every text of hers is listed")
        sleep(1); shot("search-person")
        tap(element("searchPerson.1"))
        wait(bubble(1), "it did not open")
    }

    func testSearchShowsTheTextAroundTheWord() {
        launch()
        openMessages()
        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        tap(field)
        field.typeText("table")
        wait(element("searchHit.5"))
        sleep(1); shot("search-text")
    }

    func testPinsInPersian() {
        launch(["-TetherDemoPins", "-TetherDemoMessages"], persian: true)
        wait(pin(1))
        sleep(2); shot("pins-fa")
    }
}
