import XCTest

/// The in-call screen with the demo calls (-TetherDemoCall: an active call with Sara Ahmadi; -TetherDemoDialing,
/// -TetherDemoBusy, -TetherDemoCallFailed, -TetherDemoNoWifi; -TetherDemoRoutes for a headset and a car).
final class CallScreenUITests: TetherUITestCase {

    func testActiveCallShowsItsButtons() {
        launch(["-TetherDemoCall"])
        wait(element("incall.end"), "the call screen did not open")
        wait(text("Sara Ahmadi"))
        for id in ["incall.speaker", "incall.hold", "incall.mute", "incall.keypad", "incall.more", "incall.hide"] {
            XCTAssertTrue(wait(element(id)).exists, "\(id) missing")
        }
        XCTAssertTrue(element("incall.hold").isEnabled, "Hold is off during an active call")
        XCTAssertTrue(element("incall.status").label.contains(":"), "an active call shows no duration: \(element("incall.status").label)")
        XCTAssertFalse(element("incall.noAudio").exists, "the no-audio notice shows with the helper running")
    }

    func testEndClosesTheCallScreen() {
        launch(["-TetherDemoCall"])
        tap(element("incall.end"))
        waitGone(element("incall.end"), "End did not close the call screen")
        wait(app.tabBars.firstMatch, "the app is not back after the call")
    }

    func testDialingCallHoldIsOff() {
        launch(["-TetherDemoCall", "-TetherDemoDialing"])
        wait(element("incall.end"))
        XCTAssertEqual(element("incall.status").label, "calling…")
        XCTAssertFalse(element("incall.hold").isEnabled, "Hold is on before the call is answered")
        XCTAssertTrue(element("incall.mute").isEnabled)
    }

    func testCallKeypadTypesDigitsAndHides() {
        launch(["-TetherDemoCall"])
        tap(element("incall.keypad"))
        for k in ["1", "2", "#"] { tap(element("dtmf.\(k)")) }
        wait(text("12#"), "the call keypad does not show what was typed")
        tap(element("incall.keypad.hide"))
        wait(element("incall.speaker"), "Hide did not bring the call buttons back")
    }

    func testHideCallScreenThenReturnToCall() {
        launch(["-TetherDemoCall"])
        tap(element("incall.hide"))
        waitGone(element("incall.end"))
        tap(element("call.return"))
        wait(element("incall.end"), "the green bar did not bring the call screen back")
    }

    func testContactsButtonOpensContacts() {
        launch(["-TetherDemoCall"])
        tap(element("incall.more"))
        tap(element("incall.contacts"))
        wait(element("contacts.list"), "Contacts on the call screen did not open the Contacts tab")
        wait(element("call.return"))
    }

    func testSpeakerAndMuteCanBeTapped() {
        launch(["-TetherDemoCall"])
        tap(element("incall.speaker"))
        tap(element("incall.mute"))
        tap(element("incall.hold"))
        wait(element("incall.end"), "a call button closed the call screen")
    }

    func testAudioMenuWithHeadsetAndCar() {
        launch(["-TetherDemoCall", "-TetherDemoRoutes"])
        tap(button("Audio"))
        wait(button("Headset"), "the audio menu has no headset")
        XCTAssertTrue(button("Car").exists)
        XCTAssertTrue(button("Speaker").exists)
    }

    /// SimBridge: what is picked is shown at once, and the round buttons look the same after a menu was open.
    func testMenusLeaveTheButtonsAsTheyWere() {
        launch(["-TetherDemoCall", "-TetherDemoRoutes"])
        let more = wait(element("incall.more")), audio = wait(element("incall.audio"))
        sleep(2)
        let places = [more.frame, audio.frame]
        let before = shot("before")
        // "Contacts" is also a tab behind the call screen: the menu's own item is found by its identifier.
        for (menu, item, name) in [(more, element("incall.contacts"), "More"), (audio, button("Headset"), "Audio")] {
            tap(menu)
            wait(item, "the menu did not open")
            _ = shot("\(name) open")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()   // beside the menu: it closes
            waitGone(item)
            _ = shot("\(name) just closed")
        }
        sleep(2)
        XCTAssertEqual([more.frame, audio.frame], places)
        XCTAssertLessThan(difference(before, shot("after")), 0.002, "the buttons look different after their menus were open")
        tap(audio); tap(button("Speaker"))
        sleep(1)
        _ = shot("speaker picked")
        for b in ["incall.hold", "incall.mute", "incall.keypad"] {
            element(b).press(forDuration: 0.4)
            _ = shot("used \(b)")
            if b == "incall.keypad" { tap(element("incall.keypad.hide")) }
        }
        tap(audio)
        wait(button("Speaker"))
        _ = shot("speaker checked")
    }

    /// The picture of the call's buttons, also kept outside the Simulator when the run asks for it.
    private func shot(_ name: String) -> UIImage {
        let s = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS"] {
            try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("ui \(name).png"))
        }
        return s.image
    }

    /// The share of the lower half (the buttons) whose colour differs clearly.
    private func difference(_ a: UIImage, _ b: UIImage) -> Double {
        let w = 220, h = 478
        func pixels(_ i: UIImage) -> [UInt8] {
            var p = [UInt8](repeating: 0, count: w * h * 4)
            let c = CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            if let g = i.cgImage { c?.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h)) }
            return p
        }
        let x = pixels(a), y = pixels(b), from = w * h / 2 * 4
        var off = 0
        for i in stride(from: from, to: x.count, by: 4) where (0..<3).contains(where: { abs(Int(x[i + $0]) - Int(y[i + $0])) > 24 }) { off += 1 }
        return Double(off) / Double(w * h / 2)
    }

    func testBusyCall() {
        launch(["-TetherDemoCall", "-TetherDemoBusy"])
        wait(element("incall.status"))
        XCTAssertEqual(element("incall.status").label, "Busy")
        XCTAssertTrue(element("incall.end").isEnabled, "End must stop the busy tone")
        XCTAssertFalse(element("incall.speaker").isEnabled, "call buttons are on after the call ended")
        tap(element("incall.end"))
        waitGone(element("incall.end"))
    }

    func testCallFailed() {
        launch(["-TetherDemoCall", "-TetherDemoCallFailed"])
        wait(element("incall.status"))
        XCTAssertEqual(element("incall.status").label, "Call failed")
        XCTAssertTrue(element("incall.end").isEnabled)
    }

    func testNoCallAudioNotice() {
        launch(["-TetherDemoCall", "-TetherDemoNoWifi"])
        wait(element("incall.noAudio"), "no notice when the Android phone's audio helper cannot start without Wi-Fi")
    }
}
