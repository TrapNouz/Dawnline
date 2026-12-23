import XCTest

@MainActor
final class DawnlineUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-uiTest"] + arguments
        app.launch()
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func shows(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 5), "\(text) is not shown", file: file, line: line)
    }

    func testMorningFromStartToFinish() {
        launch()
        shot("01 start")
        app.buttons["start"].tap()
        shows("Drink water")
        app.buttons["Bottle 2 of 4"].tap()
        shows("1.0 of 2.0 L today")
        shot("02 water")
        app.buttons["done"].tap()
        XCTAssertTrue(app.buttons["Start Stretch now"].waitForExistence(timeout: 5))
        shot("03 free time")
        app.buttons["Start Stretch now"].tap()
        shows("Stretch")
        app.buttons["Skip"].tap()
        shows("Shower")
        for next in ["Get dressed", "Breakfast"] {
            app.buttons["done"].tap()
            app.buttons["Start \(next) now"].tap()
            shows(next)
        }
        app.buttons["done"].tap()
        shows("Morning done")
        shows("4 of 5")
        shot("04 finished")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
    }

    func testAddingAMinuteAndEndingEarly() {
        launch("-running")
        shows("Stretch")
        shot("05 running")
        let timer = app.descendants(matching: .any)["timer"].firstMatch
        XCTAssertTrue(timer.label.hasPrefix("2 minutes"), timer.label)
        app.buttons["Add 1 minute"].tap()
        XCTAssertTrue(timer.label.hasPrefix("3 minutes"), timer.label)
        app.buttons["End routine"].firstMatch.tap()
        shot("06 end routine")
        app.buttons.matching(identifier: "End routine").allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
    }

    func testAddingAWaterTask() {
        launch("-empty")
        shot("07 empty")
        app.buttons["addButton"].tap()
        shot("08 new task")
        app.buttons["Water"].tap()
        shot("09 new water task")
        app.buttons["save"].tap()
        shows("Drink water")
        shows("1 task, 2 min")
    }

    func testTodos() {
        launch("-todo")
        shows("Call the dentist")
        shot("10 to-do")
        app.buttons["Mark Return the parcel done"].tap()
        XCTAssertTrue(app.buttons["Mark Return the parcel not done"].waitForExistence(timeout: 5))
        app.buttons["addButton"].tap()
        let name = app.descendants(matching: .any)["nameField"].firstMatch
        name.tap()
        name.typeText("Buy stamps")
        app.swipeUp()
        shot("11 new to-do")
        app.buttons["save"].tap()
        shows("Buy stamps")
    }

    func testANewList() {
        launch("-todo")
        app.buttons["addButton"].tap()
        app.buttons["List"].tap()
        let name = app.descendants(matching: .any)["nameField"].firstMatch
        name.tap()
        name.typeText("Packing")
        app.swipeUp()
        app.buttons["addItem"].tap()
        app.typeText("Socks")
        shot("12 new list")
        app.buttons["save"].tap()
        app.swipeUp()
        shows("Packing")
        shows("0 of 1")
    }

    func testSettingsAndRoutineEditor() {
        launch()
        app.buttons["Settings"].tap()
        shot("13 settings")
        app.buttons["Open by itself"].tap()
        shot("14 shortcut steps")
        launch()
        app.swipeUp()
        shot("15 start scrolled")
        app.buttons["editRoutine"].tap()
        shows("Shower")
        shot("16 routine editor")
    }

    func testDarkMode() {
        launch("-running", "-dark")
        shot("17 dark running")
        launch("-todo", "-dark")
        shot("18 dark to-do")
        app.buttons["addButton"].tap()
        let name = app.descendants(matching: .any)["nameField"].firstMatch
        name.tap()
        name.typeText("Buy stamps")
        shot("19 dark new to-do")
        launch("-dark")
        shot("20 dark start")
    }

    func testTheNextTaskStartsByItself() {
        launch("-ending")
        shows("Drink water")
        XCTAssertTrue(app.staticTexts["Stretch"].firstMatch.waitForExistence(timeout: 12), "Stretch did not start by itself")
        XCTAssertFalse(app.staticTexts["Drink water"].firstMatch.exists)
        shot("23 started by itself")
    }

    func testDateAndReminder() {
        launch("-todo")
        app.buttons["addButton"].tap()
        app.swipeUp()
        app.switches["dateToggle"].switches.firstMatch.tap()
        app.swipeUp()
        shot("24 to-do with a date")
    }

    /// The only test with the real saved file and the real notification question.
    func testKeepsEverythingBetweenLaunches() {
        app = XCUIApplication()
        app.launch()
        app.buttons["start"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        app.buttons["Bottle 2 of 4"].tap()
        shows("1.0 of 2.0 L today")
        app.terminate()
        app.launch()
        shows("Drink water")
        shows("1.0 of 2.0 L today")
        XCTAssertFalse(app.buttons["start"].exists)
    }

    func testVeryLargeText() {
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        launch("-water", size[0], size[1])
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        shot("21 large text running")
        launch("-todo", size[0], size[1])
        shot("22 large text to-do")
    }
}
