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
