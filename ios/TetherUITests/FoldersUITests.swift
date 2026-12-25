import XCTest

/// What 2.4.0 added, used as a person would, with a picture of each: Spam, Recently Deleted, the favourites on Calls,
/// recording. Demo data: -TetherDemoFolders.
final class FoldersUITests: TetherUITestCase {
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func pick(_ item: String) {
        tap(element("messages.filter"))
        // In the menu: "Messages" is also a tab.
        let inMenu = app.collectionViews.buttons[item].firstMatch
        tap(inMenu.waitForExistence(timeout: 3) ? inMenu : button(item))
    }

    func testSpamFolder() {
        launch(["-TetherDemoFolders"])
        openMessages()
        XCTAssertFalse(conversation(21).exists, "an ad is in Messages")
        tap(element("messages.filter"))
        wait(button("Spam")); wait(button("Manage Filtering"))
        sleep(1); shot("filter-menu")
        tap(button("Spam"))
        wait(app.navigationBars["Spam"]); wait(conversation(21))
        XCTAssertFalse(conversation(1).exists)
        sleep(1); shot("spam")
        hold(conversation(21))
        tap(button("Not Spam"))
        waitGone(conversation(21), "Not Spam left it in Spam")
        pick("Messages")
        wait(conversation(21), "Not Spam did not bring it to Messages")
        pick("Manage Filtering")
        wait(element("filtering.on"))
        sleep(1); shot("filtering")
    }

    func testRecentlyDeleted() {
        launch(["-TetherDemoFolders"])
        openMessages()
        pick("Recently Deleted")
        let row = element("deleted.15550109")
        wait(row)
        sleep(1); shot("deleted")
        tap(row)
        wait(button("Recover"))
        tap(element("deleted.delete"))
        tap(wait(app.buttons.matching(NSPredicate(format: "label MATCHES %@", "Delete [0-9]+ Messages?")).firstMatch))
        waitGone(row, "deleted for good, and still there")
        pick("Messages")
        wait(conversation(1))
    }

    func testDraftsFilter() {
        launch(["-TetherDemoFolders"])
        openMessages()
        pick("Drafts")
        wait(conversation(3)); XCTAssertFalse(conversation(1).exists)
        XCTAssertTrue(conversation(3).label.contains("Draft"), conversation(3).label)
    }

    func testFavouritesOnCalls() {
        launch(["-TetherDemoFolders", "-TetherDemoPhoto"])
        openTab("Calls")
        wait(element("favourite.card.0")); wait(element("favourite.card.1")); wait(text("Recents"))
        sleep(1); shot("favourites")
        tap(element("recents.edit"))
        tap(button("Edit Favorites"))
        wait(element("favourites.row.0"))
        sleep(1); shot("favourites-edit")
        tap(element("favourites.add"))
        tap(element("favourites.pick.2"))
        wait(element("favourites.row.2"))
        tap(element("favourites.done"))
        wait(element("favourite.card.2"), "the new favourite has no card")
        hold(element("favourite.card.0"))
        tap(button("Contact Info"))
        wait(element("contact.detail"))
    }

    func testRecordingACall() {
        launch(["-TetherDemoCall"])
        tap(element("incall.more"))
        tap(button("Record Call"))
        tap(wait(app.alerts.buttons["Record"], "it does not say to tell the other person"))
        wait(element("incall.recording"), "nothing says that it records")
        sleep(2); shot("recording")
        tap(element("incall.more"))
        wait(button("Stop Recording"))
        sleep(1); shot("recording-menu")
        tap(button("Stop Recording"))
        waitGone(element("incall.recording"))
        for id in ["incall.speaker", "incall.hold", "incall.mute", "incall.keypad", "incall.more"] { XCTAssertTrue(element(id).exists, id) }
    }

    func testRecordingsList() {
        launch(["-TetherDemoFolders"])
        openTab("Calls")
        tap(element("recents.filter"))
        tap(button("Call Recordings"))
        wait(element("recordings.list")); wait(text("Sara Ahmadi"))
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recording.play.'")).firstMatch)
        wait(app.sliders.firstMatch, "playing shows no slider")
        sleep(1); shot("recordings")
    }
}
