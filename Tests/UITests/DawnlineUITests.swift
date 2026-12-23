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

    /// Types into the name field. A slow test machine can lose the first tap.
    private func typeName(_ text: String) {
        let name = app.descendants(matching: .any)["nameField"].firstMatch
        for _ in 0..<3 {
            name.tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 5) { break }
        }
        name.typeText(text)
    }

    private func folder(_ name: String) -> XCUIElement { app.descendants(matching: .any)["folder \(name)"].firstMatch }

    private func toggle(_ identifier: String) -> XCUIElement {
        let row = app.switches[identifier].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(identifier) is not shown")
        let inner = row.switches.firstMatch
        return inner.exists ? inner : row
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
        // Back and forth while the icons move: this once stopped the app.
        for _ in 0..<4 {
            app.buttons["Water"].tap()
            app.buttons["Timed task"].tap()
        }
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
        typeName("Buy stamps")
        app.swipeUp()
        shot("11 new to-do")
        app.buttons["save"].tap()
        shows("Buy stamps")
    }

    func testANewList() {
        launch("-todo")
        app.buttons["addButton"].tap()
        app.buttons["List"].tap()
        typeName("Packing")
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
        typeName("Buy stamps")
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
        toggle("dateToggle").tap()
        app.swipeUp()
        shot("24 to-do with a date")
    }

    /// The only test with the real saved file and the real notification question.
    func testKeepsEverythingBetweenLaunches() {
        app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Nothing planned for today"].waitForExistence(timeout: 10), "a new app must start empty")
        XCTAssertFalse(app.staticTexts["Ready-made routines"].exists, "presets must not show unasked")
        app.buttons["addButton"].tap()
        app.buttons["Water"].tap()
        app.buttons["save"].tap()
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

    // MARK: Icons and presets

    func testTheIconFollowsTheWords() {
        launch("-empty")
        app.buttons["addButton"].tap()
        typeName("clean my clothes")
        XCTAssertTrue(app.buttons["Icon: laundry"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Icon: laundry"].isSelected)
        shot("25 icon from words")
        app.buttons["Icon: clothes"].tap()
        app.descendants(matching: .any)["nameField"].firstMatch.typeText(" and walk the dog")
        XCTAssertTrue(app.buttons["Icon: clothes"].isSelected, "a chosen icon must stay")
        app.swipeUp()
        app.buttons["allIcons"].tap()
        shot("26 icon library")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("guitar")
        shot("27 icon search")
        app.buttons["Icon: guitar"].tap()
        app.buttons["save"].tap()
        shows("clean my clothes and walk the dog")
    }

    func testPresetsOnlyWhenAsked() {
        launch("-empty")
        shows("Nothing planned for today")
        XCTAssertFalse(app.staticTexts["Ready-made routines"].exists)
        app.buttons["Settings"].tap()
        XCTAssertEqual(toggle("suggestsPresets").value as? String, "0")
        toggle("suggestsPresets").tap()
        shot("28 settings")
        app.buttons["Done"].tap()
        shows("Ready-made routines")
        app.swipeUp()
        shot("29 presets on start")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quick start'")).firstMatch.tap()
        shot("30 preset")
        app.buttons["addPreset"].tap()
        shows("4 tasks, 10 min")
    }

    // MARK: Folders

    func testFolders() {
        launch("-todo", "-folders")
        shows("Send the invoice")
        shot("31 folders")
        XCTAssertFalse(app.staticTexts["Fix the lamp"].exists, "a closed folder must hide its to-dos")
        folder("Home").tap()
        shows("Fix the lamp")
        shot("32 both folders open")
        folder("Work").tap()
        XCTAssertTrue(app.staticTexts["Send the invoice"].waitForNonExistence(timeout: 5))
        shot("33 one closed")

        app.buttons["addButton"].tap()
        app.buttons["Folder"].tap()
        typeName("Groceries")
        XCTAssertTrue(app.buttons["Icon: groceries"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Icon: groceries"].isSelected)
        shot("34 new folder")
        app.buttons["save"].tap()
        folder("Home").tap()
        XCTAssertTrue(app.buttons["Add to Groceries"].waitForExistence(timeout: 5))
        app.buttons["Add to Groceries"].tap()
        typeName("Buy eggs")
        app.buttons["save"].tap()
        shows("Buy eggs")
        XCTAssertEqual(folder("Groceries").value as? String, "1 left, open")
        shot("35 to-do in a new folder")
    }

    func testRemovingAFolderWithItsContents() {
        launch("-todo", "-folders")
        app.buttons["Options for Work"].tap()
        shot("36 folder menu")
        app.buttons["Remove folder"].tap()
        app.buttons["Throw everything in the bin"].tap()
        XCTAssertTrue(folder("Work").waitForNonExistence(timeout: 5))
        app.buttons["bin"].tap()
        XCTAssertTrue(app.buttons["Put back Send the invoice"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Put back Prepare slides"].exists)
    }

    // MARK: Bin

    func testThrowingAwayAndGettingBack() {
        launch("-todo")
        app.staticTexts["Return the parcel"].press(forDuration: 1.2)
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Mark Return the parcel done"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["bin"].waitForExistence(timeout: 5))
        shot("37 after throwing away")
        app.buttons["bin"].tap()
        XCTAssertTrue(app.buttons["Put back Return the parcel"].waitForExistence(timeout: 5))
        shot("38 bin")
        app.buttons["Put back Return the parcel"].tap()
        XCTAssertTrue(app.staticTexts["The bin is empty"].waitForExistence(timeout: 5))
        shot("39 empty bin")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Mark Return the parcel done"].waitForExistence(timeout: 5))
    }

    func testAShorterTimeAsksBeforeDeleting() {
        launch("-todo", "-bin")
        app.buttons["bin"].tap()
        XCTAssertTrue(app.buttons["Put back Old receipt"].waitForExistence(timeout: 5))
        app.buttons["keepDays"].firstMatch.tap()
        app.buttons["7 days"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        shot("40 delete now")
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Put back Old receipt"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Put back Cancel the gym"].exists)
    }

    func testFinishedOnesDropInWhenSwitchedOn() {
        launch("-todo", "-bin")
        app.buttons["bin"].tap()
        app.swipeUp()
        toggle("takesFinished").tap()
        app.buttons["Done"].tap()
        app.buttons["Mark Return the parcel done"].tap()
        XCTAssertTrue(app.staticTexts["Return the parcel"].waitForNonExistence(timeout: 8))
        app.buttons["bin"].tap()
        XCTAssertTrue(app.buttons["Put back Return the parcel"].waitForExistence(timeout: 5))
    }

    // MARK: Reminders

    func testRemindersBecomeFolders() {
        launch("-empty", "-todo")
        app.buttons["Routine"].tap()
        app.buttons["Settings"].tap()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reminders'")).firstMatch.tap()
        toggle("syncReminders").tap()
        XCTAssertTrue(app.descendants(matching: .any)["Groceries"].firstMatch.waitForExistence(timeout: 5))
        shot("41 reminders settings")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        app.buttons["To-do"].tap()
        XCTAssertTrue(folder("Groceries").waitForExistence(timeout: 5))
        XCTAssertEqual(folder("Family").value as? String, "1 left, 1 for today, closed")
        folder("Groceries").tap()
        app.buttons["Mark Buy milk done"].tap()
        XCTAssertTrue(app.buttons["Mark Buy milk not done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(app.buttons["Mark Buy milk not done"].exists, "the next sync undid the tick")
        shot("42 reminders as folders")
    }

    // MARK: Calendar

    func testTodaysEventsShowUnderTheRoutine() {
        launch()
        XCTAssertFalse(app.staticTexts["Calendar"].exists, "events must stay away until they are switched on")
        app.buttons["Settings"].tap()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Calendar'")).firstMatch.tap()
        toggle("showEvents").tap()
        XCTAssertTrue(app.switches["Work"].firstMatch.waitForExistence(timeout: 5))
        toggle("addTasks").tap()
        shot("52 calendar settings")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        shows("If you start now, Team meeting begins before your routine ends.")
        app.swipeUp()
        shot("53 events under the routine")
    }

    // MARK: Obsidian

    func testAVaultFillsBothSections() {
        launch("-empty", "-todo")
        app.buttons["Routine"].tap()
        app.buttons["Settings"].tap()
        app.swipeUp()
        shot("46 connections")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Obsidian'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["chooseVault"].waitForExistence(timeout: 5))
        shot("47 obsidian start")
        app.buttons["chooseVault"].tap()
        XCTAssertTrue(app.buttons["Open in Obsidian"].waitForExistence(timeout: 8))
        shot("48 obsidian connected")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        shows("Feed the cat")
        shot("49 routine from obsidian")
        app.buttons["To-do"].tap()
        XCTAssertTrue(folder("School").waitForExistence(timeout: 5))
        app.buttons["Mark Finish the essay done"].tap()
        XCTAssertTrue(app.buttons["Mark Finish the essay not done"].waitForExistence(timeout: 5))
        // Past the next look at the vault.
        Thread.sleep(forTimeInterval: 10)
        XCTAssertTrue(app.buttons["Mark Finish the essay not done"].exists, "the next sync undid the tick")
        shot("50 to-dos from obsidian")

        app.buttons["Routine"].tap()
        app.buttons["Settings"].tap()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Obsidian'")).firstMatch.tap()
        app.swipeUp()
        app.buttons["Disconnect"].firstMatch.tap()
        shows("Disconnect your vault?")
        shot("51 disconnect")
    }

    func testDarkFoldersAndBin() {
        launch("-todo", "-folders", "-bin", "-dark")
        shot("43 dark folders")
        app.buttons["bin"].tap()
        shot("44 dark bin")
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        launch("-todo", "-folders", "-bin", size[0], size[1])
        shot("45 large text folders")
    }
}
