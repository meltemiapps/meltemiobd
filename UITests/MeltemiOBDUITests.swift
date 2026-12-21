// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest

@MainActor
final class MeltemiOBDUITests: XCTestCase {
    private var app = XCUIApplication()

    private func launch() {
        continueAfterFailure = false
        app.launchArguments = ["-UITesting"]
        app.launch()
    }

    private func open(_ title: String) {
        let tab = app.tabBars.buttons[title]
        if tab.waitForExistence(timeout: 3) {
            tab.tap()
        } else {
            app.descendants(matching: .any)["tab.\(title.lowercased())"].firstMatch.tap()
        }
    }

    func testDashboardShowsLiveDemoData() {
        launch()
        XCTAssertTrue(app.staticTexts["MeltemiOBD"].waitForExistence(timeout: 5))
        let rpm = app.descendants(matching: .any)["gauge.rpm"].firstMatch
        XCTAssertTrue(rpm.waitForExistence(timeout: 5))
        let predicate = NSPredicate(format: "value != '-- rpm'")
        expectation(for: predicate, evaluatedWith: rpm)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.sliders["throttleSlider"].exists)
    }

    func testProModeShowsProtocolAndConsole() {
        launch()
        let pro = app.segmentedControls["levelPicker"].buttons["Pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        for _ in 0..<3 where !pro.isSelected {
            pro.tap()
            _ = app.descendants(matching: .any)["protocolBadge"].firstMatch.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(pro.isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["protocolBadge"].firstMatch.waitForExistence(timeout: 10))
        let console = app.buttons["consoleLink"]
        XCTAssertTrue(console.waitForExistence(timeout: 3))
        for _ in 0..<4 where !console.isHittable { app.swipeUp() }
        console.tap()
        XCTAssertTrue(app.textFields["consoleField"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.navigationBars["Console"].exists)
    }

    func testFaultsClearWithConfirmation() {
        launch()
        open("Faults")
        XCTAssertTrue(app.descendants(matching: .any)["dtc.P0301"].firstMatch.waitForExistence(timeout: 8))
        let clear = app.buttons["clearCodesButton"]
        if !clear.isHittable { app.swipeUp() }
        clear.tap()
        let alert = app.alerts["Clear all fault codes?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        alert.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["dtc.P0301"].firstMatch.exists)
        clear.tap()
        alert.buttons["Clear Codes"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["clearResult"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["dtc.P0301"].firstMatch.exists)
    }

    func testRemindersStarterSetAndAdd() {
        launch()
        open("Reminders")
        XCTAssertTrue(app.descendants(matching: .any)["reminder.mot"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["addReminderButton"].tap()
        let title = app.textFields["reminderTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        app.buttons["saveReminderButton"].tap()
        XCTAssertFalse(title.waitForExistence(timeout: 1))
    }

    func testGuideAndSettings() {
        launch()
        open("Guide")
        let hardware = app.buttons["guide.hardware"]
        XCTAssertTrue(hardware.waitForExistence(timeout: 5))
        hardware.tap()
        XCTAssertTrue(app.staticTexts["Vgate iCar Pro BLE 4.0 (V2.3)"].waitForExistence(timeout: 3))
        open("Settings")
        let prepare = app.buttons["prepareReportButton"]
        XCTAssertTrue(prepare.waitForExistence(timeout: 5))
        prepare.tap()
        XCTAssertTrue(app.descendants(matching: .any)["shareReportLink"].firstMatch.waitForExistence(timeout: 3))
    }
}

/// Store screenshots. Runs only when SHOTS_DIR is set (TEST_RUNNER_SHOTS_DIR=… xcodebuild test).
@MainActor
final class StoreScreenshots: XCTestCase {
    func testStoreScreenshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] else { throw XCTSkip("SHOTS_DIR not set") }
        let app = XCUIApplication()
        app.launchArguments = ["-UITesting"]
        app.launch()
        func shot(_ name: String) {
            sleep(2)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        func open(_ title: String) {
            let tab = app.tabBars.buttons[title]
            if tab.waitForExistence(timeout: 2) { tab.tap() } else { app.descendants(matching: .any)["tab.\(title.lowercased())"].firstMatch.tap() }
        }
        let slider = app.sliders["throttleSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 8))
        slider.adjust(toNormalizedSliderPosition: 0.35)
        sleep(4)
        shot("1-dashboard")
        let pro = app.segmentedControls["levelPicker"].buttons["Pro"]
        for _ in 0..<3 where !pro.isSelected { pro.tap(); sleep(1) }
        shot("2-pro")
        app.segmentedControls["levelPicker"].buttons["Beginner"].tap()
        open("Faults")
        let code = app.descendants(matching: .any)["dtc.P0301"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 8))
        code.tap()
        shot("3-faults")
        open("Reminders")
        shot("4-reminders")
        open("Guide")
        app.buttons["guide.hardware"].tap()
        shot("5-guide")
    }
}
