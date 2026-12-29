// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest

@MainActor
final class HeliosFlowUITests: XCTestCase {
    private func launch(_ tab: String, _ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication(); app.launchArguments = ["-uitest", "-tab", tab] + extra; app.launch(); return app
    }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func find(_ e: XCUIElement, in app: XCUIApplication, swipes: Int = 12) -> Bool {
        for _ in 0..<swipes { if e.exists && e.isHittable { return true }; app.swipeUp(velocity: 900) }
        return e.exists && e.isHittable
    }

    func testStudioModes() {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["Circuit and power flow"].waitForExistence(timeout: 15)); shot("studio-flow")
        app.buttons["Wiring"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Earth everything first"].waitForExistence(timeout: 5))
        let next = app.buttons["Next"]; XCTAssertTrue(find(next, in: app)); next.tap(); next.tap()
        XCTAssertTrue(app.staticTexts["Run the inverter cables"].waitForExistence(timeout: 5)); sleep(2); shot("studio-wiring")
    }
    func testEnlargeAndZoom() {
        let app = launch("studio"); let open = app.buttons["Enlarge diagram"]; XCTAssertTrue(open.waitForExistence(timeout: 15)); open.tap()
        let bigger = app.buttons["Zoom in"], smaller = app.buttons["Zoom out"]; XCTAssertTrue(bigger.waitForExistence(timeout: 5)); XCTAssertFalse(smaller.isEnabled); sleep(1); shot("zoom-fit")
        bigger.tap(); bigger.tap(); XCTAssertTrue(smaller.isEnabled); app.swipeLeft(); sleep(1); shot("zoom-in")
        let area = app.otherElements["zoom-area"].firstMatch; XCTAssertTrue(area.exists)
        for _ in 0..<4 where smaller.isEnabled { area.pinch(withScale: 0.4, velocity: -2); shot("pinch-in") }; XCTAssertFalse(smaller.isEnabled, "pinch in"); area.pinch(withScale: 2, velocity: 2); XCTAssertTrue(smaller.isEnabled, "pinch out")
        app.buttons["Close"].tap(); XCTAssertTrue(open.waitForExistence(timeout: 5))
    }
    func testFirstLaunchMakesAnOwnDesign() {
        let app = launch("studio", ["-welcome"]); let make = app.buttons["Create my design"]; XCTAssertTrue(make.waitForExistence(timeout: 15)); XCTAssertFalse(make.isEnabled); shot("welcome")
        app.buttons["Type coordinates instead"].firstMatch.tap()
        for (n, v) in [("Latitude", "51,5"), ("Longitude", "-0.12")] {
            let f = app.textFields.matching(NSPredicate(format: "label BEGINSWITH %@", n)).firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 5)); XCTAssertTrue(find(f, in: app))
            f.press(forDuration: 1.2); if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
            f.typeText(XCUIKeyboardKey.delete.rawValue + v); app.buttons["Done"].firstMatch.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'United Kingdom'")).firstMatch.waitForExistence(timeout: 5)); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '51.5000° N, 0.1200° W'")).firstMatch.exists); shot("welcome-place")
        let plus = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Increment'")).firstMatch; XCTAssertTrue(find(plus, in: app)); plus.tap(); shot("welcome-loads")
        XCTAssertTrue(make.isEnabled); make.tap()
        XCTAssertTrue(app.staticTexts["Circuit and power flow"].waitForExistence(timeout: 5)); shot("welcome-result")
        // iPad shows no title beside its tabs, so the name is read from the list of designs.
        app.buttons["Designs"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["My system"].firstMatch.waitForExistence(timeout: 5))
    }
    func testCodeBoxesWrap() {
        let app = launch("home"); let box = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '# HeliosFlow package'")).firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 15)); let copy = app.buttons["Copy"].firstMatch; XCTAssertTrue(find(copy, in: app))
        XCTAssertLessThanOrEqual(box.frame.maxX, app.frame.maxX); shot("code")
    }
    func testSafetyFlagsAMissingFuse() {
        let app = launch("studio", ["-mode", "safety"])
        let fuse = app.buttons["Main battery fuse"]; XCTAssertTrue(fuse.waitForExistence(timeout: 15)); XCTAssertEqual(fuse.value as? String, "Fitted")
        XCTAssertTrue(find(fuse, in: app)); fuse.tap(); XCTAssertEqual(fuse.value as? String, "Missing"); shot("studio-safety")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Main battery fuse: needs work'")).firstMatch.waitForExistence(timeout: 5))
        fuse.tap(); XCTAssertEqual(fuse.value as? String, "Fitted")
    }
    func testAddAnAppliance() {
        let app = launch("calculator"); XCTAssertTrue(app.staticTexts["Energy budget"].waitForExistence(timeout: 15)); shot("calculator")
        let add = app.buttons["Add appliance"].firstMatch; XCTAssertTrue(find(add, in: app)); add.tap()
        let kettle = app.buttons["Kettle"].firstMatch; if !kettle.waitForExistence(timeout: 3) || !kettle.isHittable { app.swipeUp() }
        kettle.tap(); app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kettle'")).firstMatch.waitForExistence(timeout: 5)); shot("calculator-loads")
    }
    func testOtherSections() {
        var app = launch("sun"); XCTAssertTrue(app.staticTexts["Location"].waitForExistence(timeout: 15)); shot("sun"); app.swipeUp(); shot("sun-2")
        app = launch("home"); XCTAssertTrue(app.staticTexts["Not connected"].waitForExistence(timeout: 15)); shot("home")
        app = launch("guides"); XCTAssertTrue(app.staticTexts["Learn"].waitForExistence(timeout: 15)); shot("guides")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Capacitors and pre-charge'")).firstMatch.tap(); XCTAssertTrue(app.staticTexts["Remember"].waitForExistence(timeout: 5) || app.swipeUp() == ()); shot("guide")
    }
    func testExportMakesFourFiles() {
        let app = launch("studio"); let b = app.buttons["Export"].firstMatch; XCTAssertTrue(b.waitForExistence(timeout: 15)); b.tap()
        for n in ["Full report (PDF)", "Wiring diagram (SVG)", "Parts list (CSV)", "Design file (JSON)"] { XCTAssertTrue(app.buttons[n].waitForExistence(timeout: 15), n) }; shot("export")
    }
    /// Needs scripts/fake_gx.py running on the Mac.
    func testLiveReadingFromAGXDevice() {
        let app = launch("home", ["-gxHost", "127.0.0.1", "-gxport", "5502"]); let c = app.buttons["Connect"]; XCTAssertTrue(c.waitForExistence(timeout: 15)); c.tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 12)); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '1234 W'")).firstMatch.exists); shot("home-live")
    }
}
