import XCTest

/// Runs against the sample photos of the simulator. Photo access has to be
/// granted beforehand, see .github/workflows/build.yml.
final class CleaningTests: XCTestCase {
    @MainActor
    func testSortReviewAndDelete() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        XCTAssert(app.navigationBars["Aufräumen"].waitForExistence(timeout: 30))
        screenshot("1-Monate")
        app.cells.firstMatch.tap()

        let delete = app.buttons["Löschen"]
        let undo = app.buttons["Rückgängig"]
        XCTAssert(delete.waitForExistence(timeout: 10))
        XCTAssertFalse(undo.isEnabled)
        sleep(2) // Lets the photo load for the screenshot.
        screenshot("2-Wischen")

        // A swipe to the left marks the photo, undo brings it back.
        let card = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45))
        let left = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.45))
        card.press(forDuration: 0.05, thenDragTo: left)
        XCTAssert(undo.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        undo.tap()
        XCTAssert(undo.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        XCTAssert(delete.waitForExistence(timeout: 5))

        delete.tap()
        XCTAssert(undo.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        let review = app.buttons.containing(NSPredicate(format: "label CONTAINS '1 Aufnahme prüfen'")).firstMatch
        XCTAssert(review.waitForExistence(timeout: 10))
        review.tap()

        let confirm = app.buttons["1 Aufnahme löschen"]
        XCTAssert(confirm.waitForExistence(timeout: 10))
        sleep(1)
        screenshot("3-Prüfen")
        confirm.tap()

        // The confirmation belongs to iOS, not to the app.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        XCTAssert(alert.waitForExistence(timeout: 10))
        screenshot("4-Bestätigen")
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()

        XCTAssert(app.staticTexts["Nichts zu löschen"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssert(app.staticTexts["Bisher aufgeräumt"].waitForExistence(timeout: 10))
        screenshot("5-Fertig")
    }

    @MainActor
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
