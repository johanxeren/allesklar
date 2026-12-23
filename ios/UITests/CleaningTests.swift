import XCTest

/// Runs against the sample photos of a freshly created simulator whose system
/// language is English.
final class CleaningTests: XCTestCase {
    @MainActor
    func testSortReviewAndDelete() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        let start = app.buttons["Weiter"]
        XCTAssert(start.waitForExistence(timeout: 30))
        screenshot("0-Start")
        start.tap()
        try answerSystemAlert(with: "Allow Full Access")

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

        try answerSystemAlert(with: "Delete", screenshotName: "4-Bestätigen")

        XCTAssert(app.staticTexts["Nichts zu löschen"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssert(app.staticTexts["Bisher aufgeräumt"].waitForExistence(timeout: 10))
        screenshot("5-Fertig")
    }

    /// These alerts belong to iOS, not to the app.
    @MainActor
    private func answerSystemAlert(with title: String, screenshotName: String? = nil) throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let button = springboard.alerts.buttons[title]
        let isShown = button.waitForExistence(timeout: 20)
        if let screenshotName { screenshot(screenshotName) }
        XCTAssert(isShown, springboard.alerts.debugDescription)
        button.tap()
    }

    @MainActor
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
