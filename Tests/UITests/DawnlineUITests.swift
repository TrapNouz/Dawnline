import AppIntentsTesting
import XCTest

@MainActor
final class DawnlineUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) { launch(arguments) }

    private func launch(_ arguments: [String]) {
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

    /// Scrolls until it can be tapped. What is behind the floating bar, or a sliver beside the keyboard, counts as hittable too.
    private func reach(_ element: XCUIElement) {
        let bar = app.buttons["addButton"], keyboard = app.keyboards.firstMatch
        for _ in 0..<5 {
            let end = keyboard.exists ? keyboard.frame.minY - 50 : bar.exists && bar.isHittable ? bar.frame.minY : .infinity
            if element.exists, element.isHittable, element.frame.maxY < end { return }
            app.swipeUp()
        }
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

    /// Taps a button in a message from iOS. A tap while the message is still coming in is lost, so this goes on until it has gone.
    private func answer(_ button: XCUIElement) {
        for _ in 0..<4 where button.exists {
            button.tap()
            if button.waitForNonExistence(timeout: 5) { return }
        }
    }

    /// Opens Settings and the page behind one of its rows, scrolling down to it when needed.
    private func openSettings(_ rows: String...) {
        app.buttons["Settings"].tap()
        // The page behind the sheet has a Routine button too, so wait for the sheet and look only in its list.
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for row in rows {
            let button = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), "\(row) is not in the settings")
            button.tap()
            XCTAssertTrue(app.navigationBars[row].buttons["Done"].waitForExistence(timeout: 5), "\(row) has no Done to close the settings")
        }
    }

    private func folder(_ name: String) -> XCUIElement { app.descendants(matching: .any)["folder \(name)"].firstMatch }
    private func list(_ name: String) -> XCUIElement { app.buttons["list \(name)"].firstMatch }
    /// The title of a part of the to-do page, or the small one in a folder.
    private func title(_ part: String, inFolder: Bool = false) -> XCUIElement { app.descendants(matching: .any)["\(inFolder ? "inside" : "title") \(part)"].firstMatch }

    private func toggle(_ identifier: String) -> XCUIElement {
        let row = app.switches[identifier].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(identifier) is not shown")
        let inner = row.switches.firstMatch
        return inner.exists ? inner : row
    }

    /// Taps the switch and makes sure it took it: a busy simulator now and then loses a tap.
    private func turnOn(_ identifier: String) { turn(identifier, to: "1") }
    private func turnOff(_ identifier: String) { turn(identifier, to: "0") }

    private func turn(_ identifier: String, to value: String) {
        toggle(identifier).tap()
        let isDone = NSPredicate(format: "value == %@", value)
        if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: isDone, object: toggle(identifier))], timeout: 3) == .completed { return }
        // On a busy Mac the test tool can be seconds behind what is on the screen. A second tap would then turn it back.
        if toggle(identifier).value as? String != value { XCTContext.runActivity(named: "The first tap on \(identifier) was lost") { _ in toggle(identifier).tap() } }
        let isLate = XCTNSPredicateExpectation(predicate: isDone, object: toggle(identifier))
        XCTAssertEqual(XCTWaiter.wait(for: [isLate], timeout: 10), .completed, "\(identifier) does not switch")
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
        shows("Cooldown")
        shot("03 cooldown")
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
        shows("Done for today")
        shows("4 of 5")
        shot("04 finished")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        shows("Done for today")
        shows("4 of 5 tasks finished")
        shot("82 done in part")
    }

    func testAFinishedRoutineIsDoneForToday() {
        launch("-done")
        shows("Routine complete")
        XCTAssertEqual(app.buttons["start"].label, "Start again")
        XCTAssertFalse(greeting.exists, "it greets only before the routine")
        shot("83 routine complete")
        launch("-done", "-dark")
        shows("Routine complete")
        shot("84 dark routine complete")
        app.swipeUp()
        shot("84 dark routine complete below")
        launch()
        XCTAssertTrue(greeting.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["start"].label, "Start")
    }

    /// Nothing to check but the look of it: the sky from before sunrise to after sunset.
    func testTheSkyThroughTheDay() {
        for (index, hour) in ["6", "9", "13", "18", "23"].enumerated() {
            launch("-hour", hour)
            XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
            shot("\(85 + index) sky at \(hour)")
        }
        launch("-hour", "23", "-dark")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        shot("90 dark sky at night")
        launch("-hour", "23", "-running")
        shows("Stretch")
        shot("91 running at night")
    }

    /// The simulator has the Mac's clock, so any of the three can be right.
    private var greeting: XCUIElement { app.staticTexts.matching(NSPredicate(format: "label IN %@", ["Good morning", "Good afternoon", "Good evening"])).firstMatch }

    func testAddingAMinuteAndEndingEarly() {
        launch("-running")
        shows("Stretch")
        shot("05 running")
        let timer = app.descendants(matching: .any)["timer"].firstMatch
        XCTAssertTrue(timer.label.hasPrefix("2 minutes"), timer.label)
        app.buttons["Add 1 minute"].tap()
        XCTAssertTrue(timer.label.hasPrefix("3 minutes"), timer.label)
        app.buttons["End routine"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Keep going"].waitForExistence(timeout: 5))
        shot("06 end routine")
        app.buttons["Keep going"].tap()
        XCTAssertTrue(app.buttons["Keep going"].waitForNonExistence(timeout: 5))
        app.buttons["End routine"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Keep going"].waitForExistence(timeout: 5))
        // A tap beside the question means no, and reaches nothing behind it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82)).tap()
        XCTAssertTrue(app.buttons["Keep going"].waitForNonExistence(timeout: 5))
        shows("Stretch")
        app.buttons["End routine"].firstMatch.tap()
        XCTAssertTrue(app.buttons["endRoutine"].waitForExistence(timeout: 5))
        app.buttons["endRoutine"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
    }

    func testPausingAndResuming() {
        launch("-running")
        shows("Stretch")
        let timer = app.descendants(matching: .any)["timer"].firstMatch
        app.buttons["Pause"].tap()
        shows("Paused")
        XCTAssertTrue(timer.label.hasSuffix("paused"), timer.label)
        let left = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'left for Stretch'")).firstMatch
        XCTAssertTrue(left.waitForExistence(timeout: 5))
        let before = left.label, start = timer.label
        XCTAssertFalse(app.buttons["done"].exists)
        Thread.sleep(forTimeInterval: 4)
        XCTAssertEqual(left.label, before, "the task's time has to stand still")
        XCTAssertNotEqual(timer.label, start, "the pause has to be counted")
        shot("92 paused")
        app.buttons["resume"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        shows("Stretch")
        XCTAssertTrue(timer.label.hasSuffix("then Shower"), timer.label)
        XCTAssertTrue(app.buttons["Pause"].exists)
        shot("93 resumed")
    }

    /// Done drops the time that was left. The cooldown is as long as the person chose, and can be changed while it runs.
    func testTheCooldownBetweenTasks() {
        launch("-running")
        shows("Stretch")
        let timer = app.descendants(matching: .any)["timer"].firstMatch
        XCTAssertTrue(timer.label.hasPrefix("2 minutes"), timer.label)
        app.buttons["done"].tap()
        shows("Cooldown")
        XCTAssertFalse(timer.label.hasPrefix("2 minutes"), "the time that was left has to go: \(timer.label)")
        XCTAssertTrue(timer.label.hasSuffix("until Shower starts"), timer.label)
        app.buttons["Add 1 minute"].tap()
        XCTAssertTrue(timer.label.hasPrefix("1 minute"), timer.label)
        shot("B1 cooldown")
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'left of your cooldown'")).firstMatch.waitForExistence(timeout: 5))
        shot("B2 cooldown paused")
        app.buttons["resume"].tap()
        XCTAssertTrue(app.buttons["Start Shower now"].waitForExistence(timeout: 5))
        app.buttons["Start Shower now"].tap()
        shows("Shower")
        XCTAssertTrue(timer.waitForExistence(timeout: 5) && timer.label.hasSuffix("until your cooldown, then Get dressed"), timer.label)
    }

    /// Someone who used all of the time did the task too.
    func testATaskWhoseTimeRanOutCanBeConfirmed() {
        launch("-timeUp")
        shows("Cooldown")
        let timer = app.descendants(matching: .any)["timer"].firstMatch
        XCTAssertTrue(timer.label.hasSuffix("Time's up for Drink water. Next: Stretch"), timer.label)
        shot("C1 time is up")
        app.buttons["confirm"].tap()
        XCTAssertTrue(app.buttons["Add 1 minute"].waitForExistence(timeout: 5))
        XCTAssertTrue(timer.label.hasSuffix("until Stretch starts"), timer.label)
        XCTAssertFalse(app.buttons["confirm"].exists)
        shot("C2 confirmed")
        app.terminate()

        launch("-timeUp", "-last")
        shows("0 of 1")
        shot("C3 last one ran out")
        app.buttons["confirm"].tap()
        shows("1 of 1")
        shows("Routine complete")
        XCTAssertTrue(app.buttons["Start again"].waitForExistence(timeout: 5))
    }

    func testChoosingTheCooldown() {
        launch("-dark")
        openSettings("Routine")
        let choice = app.buttons["cooldown"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        shot("B3 cooldown setting")
        choice.tap()
        XCTAssertTrue(app.buttons["Off"].waitForExistence(timeout: 5))
        shot("B4 cooldown choices")
        app.buttons["Off"].tap()
        turnOff("remindsWhenPaused")
        app.buttons["Done"].tap()
        shows("5 tasks, 34 min")
        app.buttons["start"].tap()
        shows("Drink water")
        app.buttons["done"].tap()
        shows("Stretch")
        XCTAssertFalse(app.staticTexts["Cooldown"].exists, "without a cooldown the next task starts at once")
    }

    // MARK: Tasks as cards

    private func task(_ name: String) -> XCUIElement { app.buttons["task \(name)"].firstMatch }
    private func cooldown(_ length: String) -> XCUIElement { app.buttons["cooldown \(length)"].firstMatch }

    /// Opens a task of the routine on the start page as a card.
    private func openCard(_ name: String) {
        reach(task(name))
        task(name).tap()
        XCTAssertTrue(app.buttons["closeTasks"].waitForExistence(timeout: 5), "\(name) does not open")
        XCTAssertTrue(card(says: name))
        isInTheMiddle(name)
    }

    /// The card with this name is really the one in front, not one beside the screen.
    private func isInTheMiddle(_ name: String) {
        let card = app.descendants(matching: .any)["cardName"].firstMatch
        for _ in 0..<10 where abs(card.frame.midX - app.frame.midX) > 8 { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(card.frame.midX, app.frame.midX, accuracy: 8, "\(name) is not in the middle")
    }

    private func closeCards() {
        app.buttons["closeTasks"].tap()
        XCTAssertTrue(app.buttons["closeTasks"].waitForNonExistence(timeout: 5))
    }

    private func card(says name: String) -> Bool { waits(for: app.descendants(matching: .any)["cardName"].firstMatch, toSay: name) }

    private func pick(_ length: String) {
        let choice = cooldown(length)
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        for _ in 0..<10 where !choice.isSelected { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertTrue(choice.isSelected, "\(length) is not chosen")
    }

    private func waits(for element: XCUIElement, toSay value: String) -> Bool {
        for _ in 0..<12 {
            if element.exists, element.value as? String == value { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    /// Each task is a card with its own cooldown. Sliding brings the next one.
    func testTasksAsCards() {
        launch()
        shows("5 tasks, 38 min with cooldowns")
        openCard("Drink water")
        XCTAssertEqual(app.staticTexts["cardPlace"].firstMatch.label, "1 of 5")
        XCTAssertTrue(cooldown("1 min").isSelected)
        pick("10 sec")
        shot("G1 card of a water task")
        app.swipeLeft()
        XCTAssertTrue(card(says: "Stretch"), "a slide brings the next task")
        isInTheMiddle("Stretch")
        XCTAssertTrue(cooldown("1 min").isSelected, "every task has its own cooldown")
        pick("5 min")
        shot("G2 card of a task")
        app.buttons["strip Shower"].firstMatch.tap()
        XCTAssertTrue(card(says: "Shower"))
        pick("Off")
        cooldown("more").tap()
        XCTAssertTrue(app.buttons["45 sec"].firstMatch.waitForExistence(timeout: 5))
        shot("G3 other cooldowns")
        app.buttons["45 sec"].firstMatch.tap()
        XCTAssertTrue(app.buttons["45 sec cooldown"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["strip Breakfast"].firstMatch.tap()
        XCTAssertTrue(card(says: "Breakfast"))
        isInTheMiddle("Breakfast")
        shot("G4 card of the last task")
        app.swipeRight()
        XCTAssertTrue(card(says: "Get dressed"))
        closeCards()
        shows("5 tasks, 41 min with cooldowns")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' cooldown'")).firstMatch.exists, "the list shows only tasks")
        app.swipeUp()
        shot("G5 routine without cooldowns")
        app.swipeDown()
        app.buttons["start"].tap()
        shows("Drink water")
        app.buttons["done"].tap()
        shows("Cooldown")
        XCTAssertTrue(app.staticTexts["Stretch"].firstMatch.waitForExistence(timeout: 20), "ten seconds later the next task starts")
    }

    /// The name, the icon, the days and what is in the menu. Everything is kept without saving.
    func testChangingATaskOnItsCard() {
        launch()
        openCard("Stretch")
        let name = app.descendants(matching: .any)["cardName"].firstMatch
        for _ in 0..<3 {
            // Beside the name, so that typing goes on at its end.
            name.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 5) { break }
        }
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "Read a book")
        shot("G6 card with the keyboard")
        name.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["cardIcon"].tap()
        XCTAssertTrue(app.navigationBars["Icons"].waitForExistence(timeout: 5))
        app.navigationBars["Icons"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Icons"].waitForNonExistence(timeout: 5))
        // No longer today: it leaves the list, but not the card.
        let today = Calendar.current.weekdaySymbols[Calendar.current.component(.weekday, from: .now) - 1]
        app.buttons[today].firstMatch.tap()
        XCTAssertTrue(card(says: "Read a book"))
        closeCards()
        shows("4 tasks, 32 min with cooldowns")
        XCTAssertFalse(task("Read a book").exists)
        let others = app.buttons["Other days"].firstMatch
        reach(others)
        others.tap()
        reach(task("Read a book"))
        shot("G7 other days")
        // Deleting one brings the next card.
        openCard("Shower")
        app.buttons["cardMenu"].tap()
        XCTAssertTrue(app.buttons["Delete task"].waitForExistence(timeout: 5))
        shot("G8 card menu")
        app.buttons["Delete task"].tap()
        XCTAssertTrue(app.buttons["Delete"].firstMatch.waitForExistence(timeout: 5))
        answer(app.buttons["Delete"].firstMatch)
        XCTAssertTrue(card(says: "Get dressed"))
        app.buttons["cardMenu"].tap()
        XCTAssertTrue(app.buttons["Water"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Water"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Daily goal"].firstMatch.waitForExistence(timeout: 5))
        closeCards()
        XCTAssertFalse(task("Shower").exists)
    }

    private func order() -> [String] {
        ["Drink water", "Stretch", "Shower", "Get dressed", "Breakfast"].filter { task($0).exists }.sorted { task($0).frame.minY < task($1).frame.minY }
    }

    private func grip(_ name: String) -> XCUIElement { app.descendants(matching: .any)["grip \(name)"].firstMatch }

    /// The grip slides a task to another place, and the routine runs in that order.
    func testSlidingTasksIntoOrder() {
        launch()
        app.swipeUp()
        XCTAssertTrue(task("Breakfast").waitForExistence(timeout: 5))
        XCTAssertFalse(grip("Breakfast").exists, "nothing can be moved before Edit")
        shot("I0 tasks")
        app.buttons["editTasks"].tap()
        XCTAssertTrue(grip("Breakfast").waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["editTasks"].label, "Done")
        XCTAssertEqual(order(), ["Drink water", "Stretch", "Shower", "Get dressed", "Breakfast"])
        grip("Breakfast").press(forDuration: 0.2, thenDragTo: grip("Drink water"))
        XCTAssertTrue(waits(for: grip("Breakfast"), toSay: "1 of 5"), "the last one is first now")
        XCTAssertEqual(order(), ["Breakfast", "Drink water", "Stretch", "Shower", "Get dressed"])
        grip("Drink water").press(forDuration: 0.2, thenDragTo: grip("Shower"))
        XCTAssertTrue(waits(for: grip("Drink water"), toSay: "4 of 5"))
        XCTAssertEqual(order(), ["Breakfast", "Stretch", "Shower", "Drink water", "Get dressed"])
        shot("I1 another order")
        // A tap still opens the task.
        openCard("Shower")
        closeCards()
        app.buttons["editTasks"].tap()
        XCTAssertTrue(grip("Breakfast").waitForNonExistence(timeout: 5))
        app.swipeDown()
        app.buttons["start"].tap()
        shows("Breakfast")
        app.buttons["Skip"].tap()
        shows("Stretch")
    }

    /// For those who want one plain page instead of the cards.
    func testTheSimpleWayToEdit() {
        launch()
        openSettings("Editing tasks")
        XCTAssertTrue(app.buttons["editing cards"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["editing cards"].isSelected, "the cards come first")
        shot("I2 ways to edit")
        app.buttons["editing page"].tap()
        for _ in 0..<10 where !app.buttons["editing page"].isSelected { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertTrue(app.buttons["editing page"].isSelected)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        reach(task("Stretch"))
        task("Stretch").tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["closeTasks"].exists)
        reach(cooldown("30 sec"))
        pick("30 sec")
        shot("I3 one plain page")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        shows("5 tasks, 38 min with cooldowns")
        task("Stretch").tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        reach(cooldown("30 sec"))
        XCTAssertTrue(cooldown("30 sec").isSelected)
    }

    /// The same list and the same cards for a routine that isn't on today.
    func testTheRoutineOfAnotherProfile() {
        launch("-profiles")
        openSettings("Routine", "Profiles")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Work'")).firstMatch.tap()
        let tasks = app.buttons["profileTasks"].firstMatch
        XCTAssertTrue(tasks.waitForExistence(timeout: 5))
        reach(tasks)
        tasks.tap()
        XCTAssertTrue(app.buttons["editRoutine"].waitForExistence(timeout: 5))
        XCTAssertFalse(grip("Wash face").exists)
        app.buttons["editRoutine"].tap()
        XCTAssertTrue(grip("Wash face").waitForExistence(timeout: 5))
        shot("I6 routine of a profile")
        // The page behind stays there for the test, with a "Drink water" of its own. These two are only in this routine.
        grip("Brush teeth").press(forDuration: 0.2, thenDragTo: grip("Wash face"))
        XCTAssertTrue(waits(for: grip("Brush teeth"), toSay: "2 of 4"))
        openCard("Wash face")
        app.swipeLeft()
        XCTAssertTrue(card(says: "Get dressed"))
        shot("I7 card over a profile")
        closeCards()
        XCTAssertTrue(grip("Wash face").exists)
    }

    func testCardsInTheDark() {
        launch("-dark", "-corners", "stacked")
        openCard("Shower")
        shot("I4 dark card")
        launch("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        openCard("Shower")
        shot("I5 card with large text")
    }

    // MARK: Corners

    private static let styles = ["smooth", "stacked", "round", "crisp", "leaf", "cut"]

    func testChoosingCorners() {
        launch()
        openSettings("Corners")
        XCTAssertTrue(app.buttons["corners smooth"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["corners smooth"].isSelected, "this one comes first")
        shot("H1 corners")
        for style in Self.styles.dropFirst() {
            let choice = app.buttons["corners \(style)"]
            reach(choice)
            choice.tap()
            for _ in 0..<10 where !choice.isSelected { Thread.sleep(forTimeInterval: 0.3) }
            XCTAssertTrue(choice.isSelected)
        }
        shot("H2 corners cut")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
    }

    func testEveryCornerStyle() {
        for (number, style) in Self.styles.enumerated() {
            launch("-corners", style, "-dark", "-hour", "22")
            app.swipeUp()
            shot("J\(number) \(style) routine")
            launch("-corners", style, "-todo", "-sorted")
            XCTAssertTrue(list("Groceries").waitForExistence(timeout: 10))
            shot("K\(number) \(style) to-do")
            reach(upcoming())
            upcoming().tap()
            shot("K\(number)b \(style) end of to-do")
            app.buttons["addButton"].tap()
            XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
            shot("M\(number) \(style) new to-do")
        }
    }

    func testMotionOfTheCorners() {
        launch("-motion")
        openSettings("Corners")
        Thread.sleep(forTimeInterval: 4)
        for style in ["leaf", "round", "stacked", "crisp", "cut", "smooth"] {
            app.buttons["corners \(style)"].tap()
            Thread.sleep(forTimeInterval: 2.2)
        }
    }

    func testMotionOfTheCards() {
        launch("-motion")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        task("Stretch").tap()
        Thread.sleep(forTimeInterval: 1.8)
        for length in ["10 sec", "5 min"] {
            cooldown(length).tap()
            Thread.sleep(forTimeInterval: 1)
        }
        for _ in 0..<2 {
            app.swipeLeft()
            Thread.sleep(forTimeInterval: 1.4)
        }
        app.swipeRight()
        Thread.sleep(forTimeInterval: 1.4)
        app.buttons["strip Drink water"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.6)
        app.buttons["closeTasks"].tap()
        Thread.sleep(forTimeInterval: 1.2)
        task("Breakfast").tap()
        Thread.sleep(forTimeInterval: 1.6)
        app.buttons["closeTasks"].tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    func testMotionOfTheOrder() {
        launch("-motion")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["editTasks"].tap()
        Thread.sleep(forTimeInterval: 1)
        for (name, place) in [("Breakfast", "Drink water"), ("Stretch", "Get dressed")] {
            grip(name).press(forDuration: 0.5, thenDragTo: grip(place), withVelocity: 160, thenHoldForDuration: 0.5)
            Thread.sleep(forTimeInterval: 1.4)
        }
        app.buttons["editTasks"].tap()
        Thread.sleep(forTimeInterval: 1.2)
        launch("-motion")
        openSettings("Editing tasks")
        Thread.sleep(forTimeInterval: 2.5)
        for style in ["page", "cards"] {
            app.buttons["editing \(style)"].tap()
            Thread.sleep(forTimeInterval: 2)
        }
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

    // MARK: Night turns into day

    private func done(_ title: String) -> XCUIElement { app.buttons["Mark \(title) done"].firstMatch }
    private func undone(_ title: String) -> XCUIElement { app.buttons["Mark \(title) not done"].firstMatch }

    /// Waits until the button stays in one place, and says how high that is.
    private func rest(_ element: XCUIElement) -> CGFloat {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        var last = element.frame.midY
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.4)
            let now = element.frame.midY
            if abs(now - last) < 0.5 { return now }
            last = now
        }
        return last
    }

    /// What is ticked goes down into the light, the last one first, and comes back when it is unticked.
    func testTickedTodosLieInTheLight() {
        launch("-todo")
        let list = list("Groceries")
        XCTAssertLessThan(rest(done("Return the parcel")), rest(list), "what is to be done is above the lists")
        done("Return the parcel").tap()
        XCTAssertTrue(undone("Return the parcel").waitForExistence(timeout: 5))
        // It waits a moment, so that its tick can be seen.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(rest(undone("Return the parcel")), rest(list), "a ticked one lies below everything that is open")
        XCTAssertLessThan(rest(undone("Return the parcel")), rest(undone("Water the plants")), "the last one done comes first")
        shot("J1 to-do")
        reach(undone("Water the plants"))
        shot("J1b to-do in the light")
        undone("Return the parcel").tap()
        XCTAssertTrue(done("Return the parcel").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(rest(done("Return the parcel")), rest(list), "it is back in its place")
    }

    /// Once everything is done, the whole page is day. One more to-do, and it is night again.
    func testAllDoneIsDay() {
        launch("-todo", "-few")
        shot("J2 a few to-dos")
        for title in ["Call the dentist", "Return the parcel", "Buy flowers"] {
            XCTAssertFalse(app.staticTexts["Enjoy your day."].exists)
            done(title).tap()
            XCTAssertTrue(undone(title).waitForExistence(timeout: 5))
        }
        shows("Enjoy your day.")
        shot("J3 all done")
        app.buttons["addButton"].tap()
        typeName("Buy stamps")
        app.buttons["save"].tap()
        XCTAssertTrue(done("Buy stamps").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Enjoy your day."].waitForNonExistence(timeout: 5))
        shot("J4 one more")
    }

    /// On a dark iPhone the day is softer, and in the evening it is lamplight.
    func testTheLightOnADarkPhone() {
        for (hour, name, wish) in [("10", "J6 dark morning", "Enjoy your day."), ("21", "J7 dark evening", "Enjoy your evening.")] {
            launch("-todo", "-few", "-dark", "-hour", hour)
            done("Return the parcel").tap()
            XCTAssertTrue(undone("Return the parcel").waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            shot(name)
            for title in ["Call the dentist", "Buy flowers"] {
                done(title).tap()
                XCTAssertTrue(undone(title).waitForExistence(timeout: 5))
            }
            shows(wish)
            shot("\(name) all done")
        }
        // The light goes on up to the clock, which stays white on a dark phone.
        launch("-todo", "-few", "-finished", "-dark", "-hour", "10")
        XCTAssertTrue(done("Call the dentist").waitForExistence(timeout: 5))
        for _ in 0..<3 { app.swipeUp() }
        shot("J9 dark morning scrolled")
    }

    /// Ticked in a folder, it says in the light where it belongs.
    func testTickedInAFolder() {
        launch("-todo", "-folders")
        done("Send the invoice").tap()
        XCTAssertTrue(undone("Send the invoice").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["In Work"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(rest(undone("Send the invoice")), rest(folder("Home")), "it left its folder")
        shot("J5 folders and light")
    }

    /// All of it is above the tab bar, and below the words.
    private func isInReach(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[identifier].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(identifier) is not there", file: file, line: line)
        XCTAssertLessThan(button.frame.maxY, app.buttons["To-do"].firstMatch.frame.minY, "\(identifier) is behind the tab bar", file: file, line: line)
        XCTAssertGreaterThan(button.frame.minY, app.descendants(matching: .any)["timer"].firstMatch.frame.maxY, file: file, line: line)
        XCTAssertGreaterThanOrEqual(button.frame.height, 60, file: file, line: line)
    }

    /// From the first task to the last. The page below it is out of the way for VoiceOver as well.
    func testTheLightClimbs() {
        launch()
        app.buttons["start"].tap()
        isInReach("done")
        XCTAssertFalse(app.buttons["start"].exists, "the start page is covered")
        XCTAssertEqual(app.buttons.matching(identifier: "Bottle 2 of 4").count, 1, "there is one of each drop")
        shot("K1 first task")
        launch("-timeUp")
        isInReach("confirm")
        isInReach("startNext")
        shot("K2 time is up")
        launch("-running", "-long")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        shot("K3 twenty tasks")
        launch("-short")
        app.buttons["start"].tap()
        for _ in 0..<2 {
            XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
            app.buttons["done"].tap()
            XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 5))
            app.buttons["startNext"].tap()
        }
        shows("Breakfast")
        shot("K4 last task")
        app.buttons["done"].tap()
        shows("Routine complete")
        shot("K5 all of it is day")
    }

    /// Once the sun is gone nothing glares on a dark iPhone, not even a routine that began by day.
    func testNothingGlaresAtNight() {
        launch("-dark", "-todo", "-few", "-hour", "22")
        XCTAssertTrue(done("Return the parcel").waitForExistence(timeout: 10))
        done("Return the parcel").tap()
        Thread.sleep(forTimeInterval: 1.5)
        shot("N2 to-do at night")
        for title in ["Call the dentist", "Buy flowers"] {
            done(title).tap()
            XCTAssertTrue(undone(title).waitForExistence(timeout: 5))
        }
        shows("Enjoy your evening.")
        shot("N3 all done at night")
        launch("-dark", "-running", "-sinceNoon", "-hour", "22")
        isInReach("done")
        shot("N4 began by day")
        launch("-dark", "-running", "-hour", "5")
        isInReach("done")
        shot("N5 before sunrise")
        launch("-dark", "-short", "-sinceNoon", "-running", "-hour", "22")
        for _ in 0..<3 where app.buttons["Skip"].waitForExistence(timeout: 5) { app.buttons["Skip"].tap() }
        Thread.sleep(forTimeInterval: 3)
        shot("N6 over at night")
    }

    /// Every tab shows the same sky at the same hour: day while the sun is up, night once it has set. The iPhone itself can be light or dark.
    func testEveryTabGoesWithTheSun() {
        for (hour, look) in [("6", "-dark"), ("13", "-dark"), ("18", "-dark"), ("22", "-dark"), ("13", "-light"), ("22", "-light")] {
            launch("-few", "-hour", hour, look, "-corners", "round")
            XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
            shot("S\(hour) \(look) 1")
            for (index, tab) in ["To-do", "Quick", "Journey"].enumerated() {
                app.buttons[tab].tap()
                XCTAssertTrue(app.buttons[["sectionMenu", "quickHistory", "xp"][index]].waitForExistence(timeout: 5) || tab == "Journey")
                Thread.sleep(forTimeInterval: 1)
                shot("S\(hour) \(look) \(index + 2)")
            }
        }
    }

    /// In the evening it is the other way round: the light goes out.
    func testTheEveningGetsDark() {
        launch("-running", "-hour", "21")
        isInReach("done")
        shot("K6 evening")
        launch("-running", "-hour", "21", "-dark")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        shot("K7 dark evening")
        launch("-short", "-hour", "21")
        app.buttons["start"].tap()
        for _ in 0..<2 {
            XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 5))
            app.buttons["Skip"].tap()
        }
        shows("Breakfast")
        shot("K8 late in the evening")
        app.buttons["done"].tap()
        shows("Done for today")
        shot("K9 evening done")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        shot("K10 night after the routine")
    }

    /// Someone who liked it the way it was can have that.
    /// The slider for the glass, and what it does to the bar and the round buttons on every kind of page.
    func testChoosingTheGlass() {
        launch()
        openSettings("Theme")
        let slider = app.sliders["glass"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        // It lies below the themes, and at the edge of the screen a pull would leave the app.
        app.swipeUp()
        XCTAssertTrue(app.buttons["glass 0.0"].isSelected, "at first it follows the iPhone")
        shot("N0 glass neutral")
        slider.adjust(toNormalizedSliderPosition: 0.97)
        XCTAssertFalse(app.buttons["glass 0.0"].isSelected)
        app.buttons["glass 1.0"].tap()
        XCTAssertTrue(app.buttons["glass 1.0"].isSelected)
        shot("N1 glass dark")
        app.buttons["glass -1.0"].tap()
        XCTAssertTrue(app.buttons["glass -1.0"].isSelected)
        shot("N2 glass clear")
        app.navigationBars["Theme"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["To-do"].waitForExistence(timeout: 5))
        shot("N3 clear start page")
        for (name, flags) in [("start", []), ("to-do", ["-todo"]), ("dark phone", ["-dark"])] as [(String, [String])] {
            for level in glassLevels {
                launch(flags + ["-glass", level])
                XCTAssertTrue(app.buttons["To-do"].waitForExistence(timeout: 10))
                XCTAssertTrue(app.buttons["To-do"].isHittable)
                shot("O \(name) \(level)")
            }
        }
    }

    private let glassLevels = ["-1", "1"]

    func testChoosingTheLook() {
        launch("-todo")
        app.buttons["Routine"].tap()
        openSettings("Theme")
        XCTAssertTrue(app.buttons["look dawn"].isSelected)
        shot("K11 light")
        app.buttons["look classic"].tap()
        XCTAssertTrue(app.buttons["look classic"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["look classic"].isSelected)
        app.navigationBars["Theme"].buttons["Done"].tap()
        app.buttons["To-do"].tap()
        let list = list("Groceries")
        done("Return the parcel").tap()
        XCTAssertTrue(undone("Return the parcel").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(rest(undone("Return the parcel")), rest(list), "it stays where it is")
        shot("K12 classic to-do")
        app.buttons["Routine"].tap()
        app.buttons["start"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        shot("K13 classic running")
    }

    /// Every page in black and white.
    func testInk() {
        launch("-ink", "-dark", "-corners", "round")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        shot("I1 start")
        app.buttons["To-do"].tap()
        XCTAssertTrue(app.buttons["sectionMenu"].waitForExistence(timeout: 5))
        shot("I2 to-do")
        app.buttons["Journey"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("I3 journey")
        app.buttons["Routine"].tap()
        openSettings("Theme")
        XCTAssertTrue(app.buttons["look ink"].isSelected)
        XCTAssertFalse(app.sliders["glass"].exists, "the lines have no glass")
        shot("I4 theme")
        app.buttons["tone gold"].tap()
        XCTAssertTrue(app.buttons["tone gold"].isSelected)
        shot("I4b theme in gold")
        launch("-ink", "-dark", "-quickPage", "-timers", "-corners", "round")
        XCTAssertTrue(quick("Call Mia back").waitForExistence(timeout: 10))
        shot("I5 quick")
        launch("-ink", "-dark", "-running", "-corners", "round")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10))
        shot("I6 a task")
        app.buttons["done"].tap()
        XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 5))
        shot("I7 cooldown")
        app.buttons["startNext"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        shot("I8 the next one")
        launch("-ink", "-running", "-corners", "round")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10))
        shot("I9 in the light")
        launch("-ink", "-running", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10))
        shot("I10 large text")
        // Switches, a card with a task on it, the page for a new one, and a question.
        launch("-ink", "-corners", "round")
        openSettings("Routine")
        shot("I14 settings")
        launch("-ink", "-corners", "round")
        app.buttons["Add a task"].firstMatch.tap()
        XCTAssertTrue(app.buttons["customTime"].waitForExistence(timeout: 5))
        app.buttons["customTime"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("I15 new task")
        launch("-gold", "-todo", "-corners", "round")
        app.buttons["Add a to-do"].firstMatch.tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        shot("I16 new to-do")
        launch("-gold", "-running", "-corners", "round")
        app.buttons["End routine"].firstMatch.tap()
        XCTAssertTrue(app.buttons["endRoutine"].waitForExistence(timeout: 5))
        shot("I17 a question")
        // The same in gold.
        launch("-gold", "-corners", "round")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        shot("G1 start")
        app.buttons["To-do"].tap()
        XCTAssertTrue(app.buttons["sectionMenu"].waitForExistence(timeout: 5))
        shot("G2 to-do")
        launch("-gold", "-quickPage", "-timers", "-corners", "round")
        XCTAssertTrue(quick("Call Mia back").waitForExistence(timeout: 10))
        shot("G3 quick")
        launch("-gold", "-running", "-corners", "round")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10))
        shot("G4 a task")
        app.buttons["Journey"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("G5 journey")
    }

    /// A new task gets a time down to the second, or the time it takes right now.
    func testATimeOfOnesOwn() {
        launch("-dark", "-corners", "round")
        app.buttons["Add a task"].firstMatch.tap()
        let name = app.textFields["nameField"].exists ? app.textFields["nameField"] : app.textViews["nameField"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Make tea\n")
        app.buttons["customTime"].tap()
        XCTAssertTrue(app.pickerWheels.element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard would lie over the wheels")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "5 min")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "31 sec")
        let length = app.descendants(matching: .any)["Time to finish"].firstMatch
        XCTAssertEqual(length.value as? String, "5 min 31 sec")
        shot("T1 custom time")
        app.buttons["save"].tap()
        XCTAssertTrue(app.staticTexts["5 min 31 sec"].firstMatch.waitForExistence(timeout: 5) || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "5 min 31 sec")).firstMatch.exists)
        // The time it takes, right while it is made.
        app.buttons["Add a task"].firstMatch.tap()
        XCTAssertTrue(app.buttons["trackNow"].waitForExistence(timeout: 5))
        app.buttons["trackNow"].tap()
        XCTAssertTrue(app.buttons["finishTrack"].waitForExistence(timeout: 5))
        shot("T2 the time runs")
        Thread.sleep(forTimeInterval: 7)
        app.buttons["finishTrack"].tap()
        XCTAssertTrue(app.buttons["trackNow"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(length.value as? String, "10 min")
        shot("T3 it took that long")
        // Saved while it runs, it goes on in the routine.
        app.buttons["trackNow"].tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Fold the laundry\n")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["trackRow"].waitForExistence(timeout: 5))
        shot("T4 it goes on in the routine")
    }

    /// Original by day, Lines once the sun has set.
    func testLinesAtNight() {
        launch("-atNight", "-hour", "13", "-corners", "round")
        openSettings("Theme")
        XCTAssertTrue(app.buttons["look dawn"].isSelected)
        XCTAssertEqual(app.switches["linesAtNight"].firstMatch.value as? String, "1")
        XCTAssertTrue(app.sliders["glass"].exists, "by day it is Original, with its glass")
        shot("I11 lines at night, by day")
        launch("-atNight", "-hour", "22", "-corners", "round")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        shot("I12 the same at night")
        openSettings("Theme")
        XCTAssertFalse(app.sliders["glass"].exists)
        shot("I13 its page at night")
    }

    /// Filmed: the button that turns into a line, the ink that rises, Done, the cooldown, the hopping dot, and the drop when another theme is chosen.
    func testMotionOfInk() {
        launch("-ink", "-dark", "-corners", "round", "-short", "-motion")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["start"].tap()
        Thread.sleep(forTimeInterval: 7)
        app.buttons["done"].tap()
        // The cooldown has only four seconds, and the next task starts by itself.
        Thread.sleep(forTimeInterval: 9)
        for tab in ["To-do", "Quick", "Journey", "Routine"] {
            app.buttons[tab].tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
        launch("-dark", "-corners", "round", "-motion")
        openSettings("Theme")
        Thread.sleep(forTimeInterval: 3)
        app.buttons["look ink"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.buttons["tone gold"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.buttons["look dawn"].tap()
        Thread.sleep(forTimeInterval: 2.5)
    }

    /// The sun jumps into the tick of its task, a new one comes up for the next, and the last one lands in the badge.
    func testMotionOfTheSun() {
        launch("-motion", "-short")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["start"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 6)
        app.buttons["done"].tap()
        // The cooldown ends by itself. Looking for something holds the app up, so that waits until everything has been seen.
        Thread.sleep(forTimeInterval: 8)
        XCTAssertTrue(app.staticTexts["Stretch"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Add 1 minute"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Pause"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["resume"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Skip"].tap()
        Thread.sleep(forTimeInterval: 4)
        app.buttons["done"].tap()
        Thread.sleep(forTimeInterval: 3)
        shows("Done for today")
        app.buttons["Start again"].tap()
        Thread.sleep(forTimeInterval: 3)
        app.buttons["End routine"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["endRoutine"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
    }

    /// The light all the way up, for a film that runs faster than the clock.
    func testMotionOfAWholeRoutine() {
        launch("-motion", "-quick")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        for button in ["start", "done"] {
            app.buttons[button].tap()
            Thread.sleep(forTimeInterval: 50)
        }
        XCTAssertTrue(app.buttons["done"].exists, "the last task must still be running")
        app.buttons["done"].tap()
        Thread.sleep(forTimeInterval: 3)
        shows("Routine complete")
    }

    /// A dark iPhone in the evening: what is ticked drops into lamplight.
    func testMotionOfTheLamplight() {
        launch("-motion", "-todo", "-few", "-dark", "-hour", "21")
        XCTAssertTrue(done("Call the dentist").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        for title in ["Return the parcel", "Call the dentist", "Buy flowers"] {
            done(title).tap()
            Thread.sleep(forTimeInterval: 2)
        }
    }

    func testMotionOfTheEvening() { filmARoutine("-hour", "21") }

    /// The day is softer there, and its sky is deep blue at the end.
    func testMotionOnADarkPhone() { filmARoutine("-dark") }

    /// Three short tasks, from the start page to the page after it.
    private func filmARoutine(_ flags: String...) {
        launch(["-motion", "-short"] + flags)
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["start"].tap()
        for _ in 0..<3 {
            XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 3)
            app.buttons["done"].tap()
            // Until the next sun is up.
            Thread.sleep(forTimeInterval: 7)
        }
        shows("Routine complete")
        app.buttons["Close"].tap()
        Thread.sleep(forTimeInterval: 2)
    }

    func testMotionOfTheLight() {
        launch("-motion", "-todo", "-few")
        XCTAssertTrue(done("Call the dentist").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        for title in ["Return the parcel", "Call the dentist"] {
            done(title).tap()
            Thread.sleep(forTimeInterval: 2)
        }
        undone("Return the parcel").tap()
        Thread.sleep(forTimeInterval: 2)
        for title in ["Return the parcel", "Buy flowers"] {
            done(title).tap()
            Thread.sleep(forTimeInterval: 2)
        }
        app.buttons["addButton"].tap()
        typeName("Buy stamps")
        app.buttons["save"].tap()
        XCTAssertTrue(done("Buy stamps").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
    }

    func testMotionOfTheLook() {
        launch("-motion")
        openSettings("Theme")
        Thread.sleep(forTimeInterval: 3)
        app.buttons["look classic"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.buttons["look dawn"].tap()
        Thread.sleep(forTimeInterval: 2.5)
    }

    /// The to-dos scroll behind these buttons, so a tap on a corner must not reach them.
    func testButtonsReactUpToTheirCorners() {
        launch("-todo", "-bin")
        shows("Call the dentist")
        let corner = CGVector(dx: 0.08, dy: 0.08)
        app.buttons["bin"].coordinate(withNormalizedOffset: corner).tap()
        XCTAssertTrue(app.buttons["Put back Old receipt"].waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Put back Old receipt"].waitForNonExistence(timeout: 5))
        app.buttons["addButton"].coordinate(withNormalizedOffset: corner).tap()
        XCTAssertTrue(app.buttons["List"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(list("Packing").waitForExistence(timeout: 5))
        XCTAssertEqual(list("Packing").value as? String, "List, 0 of 1 done, open")
    }

    func testAListThatRemovesWhatIsDone() {
        launch("-todo")
        app.buttons["addButton"].tap()
        app.buttons["List"].tap()
        typeName("Shopping")
        app.swipeUp()
        for item in ["Chicken", "Rice"] {
            app.buttons["addItem"].tap()
            app.typeText(item)
        }
        let choice = app.switches["removesDone"].firstMatch
        for _ in 0..<4 where !(choice.exists && choice.isHittable) { app.swipeUp() }
        XCTAssertEqual(toggle("removesDone").value as? String, "0")
        turnOn("removesDone")
        shot("80 list option")
        app.buttons["save"].tap()
        let chicken = app.buttons["Chicken"]
        XCTAssertTrue(chicken.waitForExistence(timeout: 5))
        reach(chicken)
        XCTAssertEqual(list("Shopping").value as? String, "List, 2 left, open")
        chicken.tap()
        XCTAssertTrue(chicken.waitForNonExistence(timeout: 10), "a ticked item must leave this list")
        shot("81 item gone")
        XCTAssertTrue(app.buttons["Rice"].waitForExistence(timeout: 5), "only the ticked item may leave")
        XCTAssertEqual(list("Shopping").value as? String, "List, 1 left, open")
        XCTAssertFalse(chicken.exists)
        // The other list keeps its ticked items.
        XCTAssertTrue(app.buttons["Oat milk"].exists)
    }

    func testSettingsAndRoutineEditor() {
        launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let last = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'About'")).firstMatch
        XCTAssertTrue(last.isHittable, "the list has to fit without scrolling")
        XCTAssertLessThan(last.frame.maxY, app.frame.maxY - 20, "all of the last row has to be there")
        shot("13 settings")
        last.tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 5))
        shot("B5 about")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["About"].waitForNonExistence(timeout: 5), "Done closes the settings from any page")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set a start time'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Start time"].waitForExistence(timeout: 5), "the card goes straight to its page")
        shot("B6 start time")
        app.buttons["Open by itself"].tap()
        shot("14 shortcut steps")
        launch("-dark")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        shot("B7 dark settings")
        launch()
        app.swipeUp()
        shot("15 start scrolled")
        XCTAssertTrue(app.staticTexts["Shower"].firstMatch.exists)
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

    /// The real thing: the app is closed, iOS shows the notification, and a tap on it starts the routine.
    func testTheStartTimeSendsANotification() {
        launch("-notify")
        shows("5 tasks, 38 min with cooldowns")
        openSettings("Start time")
        turnOn("startTime")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { answer(allow) }
        shot("A8 start time on")
        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Your routine is starting'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 200), "no notification came")
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "A9 notification"
        picture.lifetime = .keepAlways
        add(picture)
        banner.tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 15), "a tap must start the routine")
    }

    // MARK: Hands-free

    private func ear(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'ear' AND label == %@", text)).firstMatch }

    /// In the tests the ear hears nothing for three seconds, then water for nine, and then silence.
    func testAShowerEndsByItself() {
        launch("-handsFree", "-dark")
        app.buttons["start"].tap()
        XCTAssertTrue(ear("Listening for water").waitForExistence(timeout: 5))
        XCTAssertTrue(ear("Water is running").waitForExistence(timeout: 10))
        shot("W1 water is running")
        XCTAssertTrue(ear("Water is off").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["notYet"].waitForExistence(timeout: 20), "someone can still say no")
        XCTAssertTrue(app.buttons["done"].exists, "until then it is not over")
        shot("W2 it is quiet")
        XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 30), "the cooldown has to start by itself")
        shows("Cooldown")
        XCTAssertFalse(app.buttons["confirm"].exists, "it counts as done, and not as a task whose time ran out")
        XCTAssertFalse(app.descendants(matching: .any)["ear"].firstMatch.exists, "nothing is listened for any more")
        shot("W3 done by itself")
    }

    func testBrushingEndsByItself() {
        launch("-handsFree", "-teeth")
        app.buttons["start"].tap()
        XCTAssertTrue(ear("Listening for brushing").waitForExistence(timeout: 5))
        XCTAssertTrue(ear("You're brushing").waitForExistence(timeout: 10))
        shot("W8 brushing")
        XCTAssertTrue(ear("You stopped brushing").waitForExistence(timeout: 20))
        shot("W9 stopped brushing")
        XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 45))
    }

    func testNotYetKeepsTheTaskGoing() {
        launch("-handsFree")
        app.buttons["start"].tap()
        let notYet = app.buttons["notYet"], pause = app.buttons["Pause"]
        XCTAssertTrue(notYet.waitForExistence(timeout: 40))
        // Paused in the last seconds. While it is paused, nobody listens.
        pause.tap()
        XCTAssertTrue(app.buttons["resume"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["ear"].firstMatch.exists)
        Thread.sleep(forTimeInterval: 8)
        app.buttons["resume"].tap()
        XCTAssertTrue(ear("Water is off").waitForExistence(timeout: 5), "whoever comes back is not done yet")
        XCTAssertFalse(notYet.exists)
        // The water comes back, and goes off again.
        XCTAssertTrue(ear("Water is running").waitForExistence(timeout: 10))
        XCTAssertTrue(notYet.waitForExistence(timeout: 40))
        shot("W4 it is quiet by day")
        notYet.tap()
        XCTAssertTrue(ear("Water is off").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 5)
        XCTAssertTrue(app.buttons["done"].exists, "it goes on")
        XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 60), "and still ends by itself")
    }

    /// Someone locks their iPhone on the way to the shower. iOS would not open the microphone then, so it is open already.
    func testTheMicrophoneIsReadyBeforeTheShower() {
        launch("-handsFree", "-before", "-dark")
        app.buttons["start"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["ear"].firstMatch.exists, "stretching makes no sound")
        app.buttons["done"].tap()
        XCTAssertTrue(ear("Ready to listen").waitForExistence(timeout: 5))
        shot("W7 ready before the shower")
        XCTAssertTrue(ear("Listening for water").waitForExistence(timeout: 15))
        XCTAssertTrue(ear("Water is running").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 60), "it ends by itself like any other")
        XCTAssertFalse(app.descendants(matching: .any)["ear"].firstMatch.exists, "getting dressed makes no sound")
    }

    /// Only a task that can be heard has the switch, and it is off at first.
    func testMakingATaskHandsFree() {
        launch("-dark")
        task("Stretch").tap()
        XCTAssertTrue(app.buttons["closeTasks"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["handsFree"].firstMatch.exists, "stretching makes no sound")
        app.buttons["strip Shower"].firstMatch.tap()
        XCTAssertTrue(toggle("handsFree").waitForExistence(timeout: 5))
        XCTAssertEqual(toggle("handsFree").value as? String, "0")
        turnOn("handsFree")
        shot("W5 hands-free on its card")
        app.buttons["closeTasks"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        launch("-handsFree", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        app.buttons["start"].tap()
        XCTAssertTrue(ear("Water is running").waitForExistence(timeout: 15))
        shot("W6 water with large text")
    }

    func testMotionOfAShower() {
        launch("-handsFree", "-motion")
        app.buttons["start"].tap()
        XCTAssertTrue(app.buttons["startNext"].waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 2.5)
    }

    /// What tells the app that someone got up, and how to set it up.
    func testWhenSomeoneGetsUp() {
        func openPage(_ flags: String...) {
            launch(flags)
            openSettings("Start time")
            let row = app.buttons["When you get up"]
            for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
            row.tap()
            XCTAssertTrue(app.navigationBars["When you get up"].waitForExistence(timeout: 5))
        }
        openPage()
        XCTAssertTrue(app.buttons["way steps"].isSelected, "walking comes first")
        XCTAssertTrue(app.buttons["allowSteps"].exists, "it asks before it counts steps")
        shot("U1 when you get up")
        for (number, way, last) in [("U2", "alarm", "I'm up"), ("U3", "sleep", "I'm up"), ("U4", "charger", "I'm up"), ("U5", "steps", "Wait for my first steps")] {
            app.buttons["way \(way)"].tap()
            XCTAssertTrue(app.buttons["way \(way)"].isSelected)
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", last)).firstMatch.waitForExistence(timeout: 5), "\(way) does not say what to choose")
            if way == "alarm" { XCTAssertTrue(app.buttons["allowSteps"].waitForNonExistence(timeout: 5), "an alarm needs no steps") }
            if way == "steps" { app.swipeUp() }
            shot("\(number) \(way)")
        }
        openPage("-dark")
        shot("U6 dark")
        openPage("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        shot("U7 large text")
        app.swipeUp()
        shot("U8 large text below")
    }

    func testTryingTheNotificationForGettingUp() {
        launch("-notify")
        openSettings("Start time")
        app.buttons["When you get up"].tap()
        XCTAssertTrue(app.navigationBars["When you get up"].waitForExistence(timeout: 5))
        reach(app.buttons["sendOne"])
        app.buttons["sendOne"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { answer(allow) }
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS \"You're up\"")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 20), "no notification came")
        keep("U9 you're up")
        banner.tap()
        XCTAssertFalse(app.buttons["done"].waitForExistence(timeout: 4), "it is only there to be looked at")
    }

    /// Both actions, run from outside of the app, in the same way as the Shortcuts app does it.
    @available(iOS 27, *)
    func testActionsForShortcuts() async throws {
        launch("-notify")
        shows("5 tasks, 38 min with cooldowns")
        // The start time is close to now, so it is morning at any hour. Switching it on also asks for notifications.
        openSettings("Start time")
        turnOn("startTime")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { answer(allow) }
        app.buttons["When you get up"].tap()
        XCUIDevice.shared.press(.home)
        // iOS takes some minutes to notice the actions of a new app.
        for turn in 1...30 {
            do {
                _ = try await IntentDefinitions(bundleIdentifier: "app.dawnline.ios").intents["GotUpIntent"].makeIntent().run()
                break
            } catch {
                guard turn < 30, "\(error)".contains("not present") else { throw error }
                try await Task.sleep(for: .seconds(10))
            }
        }
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS \"You're up\"")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 20), "nobody was told that they are up")
        keep("V1 told by an action")
        app.activate()
        let heard = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dawnline last heard that you were up'")).firstMatch
        reach(heard)
        XCTAssertTrue(heard.waitForExistence(timeout: 5))
        shot("V2 last heard")
        // iOS stops an action after half a minute. This one may go on until someone walks, which in a simulator is after a minute and a half.
        XCUIDevice.shared.press(.home)
        let start = Date.now
        _ = try await IntentDefinitions(bundleIdentifier: "app.dawnline.ios").intents["FirstStepsIntent"].makeIntent(hours: 1).run()
        XCTAssertGreaterThan(Date.now.timeIntervalSince(start), 85, "it has to wait for the steps")
    }

    /// The whole screen, whichever app is on it.
    private func keep(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    func testMotionOfGettingUp() {
        launch("-motion")
        openSettings("Start time")
        app.buttons["When you get up"].tap()
        Thread.sleep(forTimeInterval: 3)
        for way in ["alarm", "sleep", "charger", "steps"] {
            app.buttons["way \(way)"].tap()
            Thread.sleep(forTimeInterval: 2)
        }
    }

    func testDateAndReminder() {
        launch("-todo")
        app.buttons["addButton"].tap()
        app.swipeUp()
        turnOn("dateToggle")
        app.swipeUp()
        shot("24 to-do with a date")
    }

    /// The only test with the real saved file and the real notification question.
    func testKeepsEverythingBetweenLaunches() {
        app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["continue"].waitForExistence(timeout: 10), "a new app must introduce itself")
        app.buttons["continue"].tap()
        shows("All in one place")
        app.buttons["continue"].tap()
        shows("Start on time?")
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["Nothing planned for today"].waitForExistence(timeout: 10), "a new app must start empty")
        XCTAssertFalse(app.staticTexts["Ready-made routines"].exists, "presets must not show unasked")
        app.buttons["addButton"].tap()
        app.buttons["Water"].tap()
        app.buttons["save"].tap()
        app.buttons["start"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { answer(allow) }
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
        launch("-todo", "-upcoming", size[0], size[1])
        let later = upcoming()
        for _ in 0..<6 where !(later.exists && later.isHittable && later.frame.maxY < app.buttons["addButton"].frame.minY) { app.swipeUp() }
        later.tap()
        Thread.sleep(forTimeInterval: 1)
        shot("F1 large text upcoming")
        let long = app.staticTexts["Renew the passport"].firstMatch, short = app.staticTexts["Pay rent"].firstMatch
        XCTAssertTrue(long.exists && short.exists)
        XCTAssertGreaterThan(long.frame.height, short.frame.height * 1.5, "a long title takes a second line and is never cut off")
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
        // It has to be in sight above the keyboard, so there is nothing to scroll.
        let all = app.buttons["allIcons"].firstMatch
        XCTAssertTrue(all.isHittable)
        XCTAssertLessThan(all.frame.midY, app.keyboards.firstMatch.frame.minY)
        all.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        shot("26 icon library")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("guitar")
        shot("27 icon search")
        app.buttons["Icon: guitar"].tap()
        app.buttons["save"].tap()
        shows("clean my clothes and walk the dog")
    }

    func testTheTodoPageStaysWhereItWas() {
        launch("-todo", "-upcoming")
        let list = list("Groceries")
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let top = list.frame.minY
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1.5)
        let left = list.frame.minY
        XCTAssertLessThan(left, top - 20, "the page must be long enough to scroll")
        app.buttons["Routine"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        app.buttons["To-do"].tap()
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(list.frame.minY, left, accuracy: 3)
    }

    // MARK: Films, to watch how things move

    func testMotionOfTheRoutine() {
        launch("-motion")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["start"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 4)
        app.buttons["Pause"].tap()
        Thread.sleep(forTimeInterval: 2)
        app.buttons["resume"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["done"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["startNext"].tap()
        Thread.sleep(forTimeInterval: 2)
        app.buttons["To-do"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Routine"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        // Four are left. Asking whether there is still one to skip can hit the last one while it leaves.
        for _ in 0..<4 {
            app.buttons["Skip"].tap()
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertTrue(app.buttons["Start again"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Close"].tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.buttons["Settings"].exists)
    }

    func testMotionOfTheIntroduction() {
        launch("-motion", "-intro")
        XCTAssertTrue(app.buttons["continue"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        app.buttons["continue"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.buttons["continue"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.buttons["Not now"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.buttons["addButton"].tap()
        typeName("Drink water")
        // Looking for a button holds the app up, so the icons get to settle first.
        Thread.sleep(forTimeInterval: 1)
        app.segmentedControls.firstMatch.buttons["Water"].tap()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
    }

    func testMotionOfTodos() {
        launch("-motion", "-todo", "-folders")
        app.buttons["addButton"].tap()
        typeName("Bake cookies")
        Thread.sleep(forTimeInterval: 1)
        app.buttons["List"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        // The page behind has a button with the same name.
        app.segmentedControls.firstMatch.buttons["Task"].tap()
        Thread.sleep(forTimeInterval: 1)
        app.swipeUp()
        toggle("dateToggle").tap()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["Mark Bake cookies done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Mark Bake cookies done"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        folder("Home").tap()
        Thread.sleep(forTimeInterval: 1.5)
        folder("Work").tap()
        Thread.sleep(forTimeInterval: 1.5)
        folder("Home").tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    func testMotionOfTheTodoPage() {
        launch("-motion", "-todo", "-upcoming")
        XCTAssertTrue(app.buttons["sectionMenu"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        folder("Personal").tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["sectionMenu"].tap()
        XCTAssertTrue(app.buttons["Folders"].waitForExistence(timeout: 5))
        app.buttons["Folders"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Folders"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95)).tap()
        Thread.sleep(forTimeInterval: 1)
        folder("Personal").tap()
        Thread.sleep(forTimeInterval: 1.5)
        for opener in [list("Groceries"), upcoming()] {
            reach(opener)
            for _ in 0..<2 {
                opener.tap()
                Thread.sleep(forTimeInterval: 1.5)
            }
        }
    }

    /// Pages grow out of their buttons. Those must still be there and work after each way of closing.
    func testMotionOfPagesFromTheirButtons() {
        launch("-motion", "-todo", "-folders", "-bin")
        let add = app.buttons["addButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        for isPulledTwice in [false, true] {
            add.tap()
            XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1.2)
            if isPulledTwice {
                pullDown(to: 0.16)
                Thread.sleep(forTimeInterval: 0.8)
                XCTAssertTrue(app.buttons["save"].isHittable, "a small pull leaves it open")
            }
            pullDown()
            XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5), "pulling down closes the page")
            Thread.sleep(forTimeInterval: 1.2)
            XCTAssertTrue(add.isHittable)
        }
        app.staticTexts["Send the invoice"].firstMatch.tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.2)
        pullDown()
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.2)
        app.buttons["bin"].tap()
        Thread.sleep(forTimeInterval: 1.8)
        pullDown()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Routine"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.2)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.2)
        XCTAssertTrue(app.buttons["Settings"].isHittable)
        shot("C1 after closing every page")
    }

    private func pullDown(to end: CGFloat = 0.9) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.11))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end)))
    }

    // MARK: Journey

    func testJourney() {
        launch("-journey", "-level", "12")
        shows("Comet")
        XCTAssertEqual(app.staticTexts["level"].firstMatch.label, "Level 12")
        XCTAssertTrue(app.descendants(matching: .any)["streak"].firstMatch.label.hasPrefix("6 days"))
        XCTAssertTrue(app.descendants(matching: .any)["xpToday"].firstMatch.label.hasPrefix("+40 XP"))
        shot("D1 journey")
        // A look at a stage that is still far away, and back.
        app.buttons["Crystal"].tap()
        shows("From level 40")
        XCTAssertTrue(app.buttons["Crystal"].isSelected)
        shot("D2 a later stage")
        app.buttons["Comet"].tap()
        shows("Level 12")
        app.buttons["How XP works"].tap()
        XCTAssertTrue(app.navigationBars["How XP works"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Routine tasks' AND label CONTAINS '24 of 60'")).firstMatch.exists)
        shot("D3 how xp works")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["addButton"].waitForExistence(timeout: 5))
        app.buttons["addButton"].tap()
        XCTAssertTrue(app.navigationBars["New task"].waitForExistence(timeout: 5), "the plus adds a routine task here")
    }

    /// Ticking a to-do pays, and Journey shows it.
    func testXPComesIn() {
        launch("-todo")
        app.buttons["Journey"].tap()
        shows("Stardust")
        XCTAssertEqual(app.staticTexts["level"].firstMatch.label, "Level 1")
        app.buttons["To-do"].tap()
        app.buttons["Mark Return the parcel done"].tap()
        app.buttons["Journey"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["xpToday"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["xpToday"].firstMatch.label.hasPrefix("+3 XP"))
        shot("D4 first xp")
    }

    func testEveryStageOfJourney() {
        for (index, level) in [1, 5, 10, 20, 30, 40, 50].enumerated() {
            launch("-journey", "-level", "\(level)", index % 2 == 0 ? "-light" : "-dark")
            XCTAssertTrue(app.staticTexts["level"].firstMatch.waitForExistence(timeout: 10))
            shot("D5 stage \(index + 1)")
            app.terminate()
        }
    }

    func testLevelFifty() {
        launch("-level", "50", "-dawn")
        shows("Dawn Crystal")
        shows("Level 50. You reached the dawn.")
        shot("D6 level 50")
        app.buttons["goodMorning"].tap()
        XCTAssertTrue(app.staticTexts["level"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["level"].firstMatch.label, "Level 50")
        shot("D7 after level 50")
        app.buttons["Routine"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        shot("D8 crystal in the sky")
        XCTAssertFalse(app.buttons["goodMorning"].exists, "only once")
        app.terminate()

        launch("-journey", "-level", "50", "-suns", "-dark")
        XCTAssertTrue(app.buttons["Crystal 2"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Crystal 3"].isSelected)
        shot("D9 suns")
        app.buttons["Crystal 2"].tap()
        XCTAssertTrue(app.buttons["Crystal 2"].isSelected)
        reach(toggle("showsCrystal"))
        shot("E1 chosen crystal")
    }

    /// The icon of level 50 is there to see, but can't be picked before.
    func testTheIconOfLevelFifty() {
        for (level, isOpen) in [("12", false), ("50", true)] {
            launch("-level", level)
            openSettings("App icon")
            let icon = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dawn Crystal'")).firstMatch
            // The list is open already when the icon in use is in it. Another test may have picked one of those.
            if !icon.waitForExistence(timeout: 2) { app.buttons["moreIcons"].tap() }
            XCTAssertTrue(icon.waitForExistence(timeout: 5))
            for _ in 0..<4 where !icon.isHittable { app.swipeUp() }
            XCTAssertEqual(icon.isEnabled, isOpen)
            shot("E2 icon at level \(level)")
            app.terminate()
        }
    }

    func testMotionOfLevelFifty() {
        launch("-motion", "-level", "50", "-dawn")
        XCTAssertTrue(app.buttons["goodMorning"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 8)
        app.buttons["goodMorning"].tap()
        XCTAssertTrue(app.buttons["Routine"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 3)
        app.buttons["Routine"].tap()
        Thread.sleep(forTimeInterval: 3)
        app.buttons["start"].tap()
        Thread.sleep(forTimeInterval: 2)
    }

    func testMotionOfJourney() {
        launch("-motion", "-journey", "-level", "12")
        XCTAssertTrue(app.staticTexts["Comet"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        for stage in ["Stardust", "Meteor", "Bright Comet", "Star Shard", "Crystal", "Dawn Crystal"] {
            app.buttons[stage].tap()
            Thread.sleep(forTimeInterval: 3.5)
        }
    }

    /// XP that comes in, and the step to a new stage.
    func testMotionOfNewXP() {
        launch("-motion", "-todo", "-level", "9")
        app.buttons["Mark Return the parcel done"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        app.terminate()
        launch("-motion", "-todo", "-level", "9", "-almost")
        app.buttons["Mark Return the parcel done"].tap()
        Thread.sleep(forTimeInterval: 3.5)
        app.buttons["Journey"].tap()
        XCTAssertTrue(app.staticTexts["Comet"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.5)
    }

    /// The same way at four stages, to see that the comet gets stronger.
    func testMotionOfTheTabs() {
        for level in ["1", "12", "42", "50"] {
            launch("-motion", "-level", level)
            XCTAssertTrue(app.buttons["To-do"].waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1.5)
            for tab in ["To-do", "Journey", "Routine"] {
                app.buttons[tab].tap()
                Thread.sleep(forTimeInterval: 1.8)
            }
            app.terminate()
        }
    }

    func testAPackThatArrivesWhileSettingsIsOpen() {
        launch("-pack", "-later")
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 10))
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let pack = app.staticTexts["Train and rest"].firstMatch
        XCTAssertTrue(pack.waitForExistence(timeout: 20))
        XCTAssertFalse(app.navigationBars["Settings"].exists)
        // On a slow device Settings closed so late that it took the pack along.
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(pack.exists, "the pack stays open")
    }

    func testMotionOfTheStartPage() {
        launch("-motion", "-profiles")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["profileMenu"].tap()
        app.buttons["Work"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set a start time'")).firstMatch
        card.tap()
        turnOn("startTime")
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "the card goes once the page is back in it")
        Thread.sleep(forTimeInterval: 1.5)
        // The same for a task that is deleted on its own page.
        launch("-motion", "-onePage")
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        reach(task("Shower"))
        task("Shower").tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        let delete = app.buttons["Delete task"]
        reach(delete)
        delete.tap()
        XCTAssertTrue(app.buttons["Delete"].firstMatch.waitForExistence(timeout: 5))
        answer(app.buttons["Delete"].firstMatch)
        XCTAssertTrue(task("Shower").waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
    }

    /// Every icon in pictures, to see that they look right next to each other.
    func testLookingThroughAllIcons() {
        launch("-empty")
        app.buttons["Add a task"].firstMatch.tap()
        typeName("Shower")
        app.swipeUp()
        app.buttons["allIcons"].tap()
        XCTAssertTrue(app.buttons["Icon: shower"].waitForExistence(timeout: 5))
        let last = app.buttons["Icon: tenth"]
        for page in 0..<30 {
            shot(String(format: "L%02d icons", page))
            if last.exists, last.isHittable { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(last.isHittable, "the end of the library must be in reach")
        last.tap()
        XCTAssertTrue(app.buttons["Icon: tenth"].firstMatch.isSelected)
    }

    func testPresetsOnlyWhenAsked() {
        launch("-empty")
        shows("Nothing planned for today")
        XCTAssertFalse(app.staticTexts["Ready-made routines"].exists)
        openSettings("Routine")
        XCTAssertEqual(toggle("suggestsPresets").value as? String, "0")
        turnOn("suggestsPresets")
        shot("28 settings")
        app.buttons["Done"].tap()
        shows("Ready-made routines")
        app.swipeUp()
        shot("29 presets on start")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quick start'")).firstMatch.tap()
        shot("30 preset")
        app.buttons["addPreset"].tap()
        shows("4 tasks, 13 min with cooldowns")
    }

    // MARK: Folders

    func testFolders() {
        launch("-todo", "-folders")
        shows("Send the invoice")
        shot("31 folders")
        XCTAssertFalse(app.staticTexts["Fix the lamp"].exists, "a closed folder must hide its to-dos")
        folder("Home").tap()
        shows("Fix the lamp")
        // It opened near the end of the page. So the page moves up, and what is in it does not stay behind the tab bar.
        let list = list("Groceries"), height = app.frame.height
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for _ in 0..<10 where list.frame.midY > height * 0.75 { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertLessThan(list.frame.midY, height * 0.75, "the page does not move up for what was opened")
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
        XCTAssertTrue(app.buttons["Add a task to Groceries"].waitForExistence(timeout: 5))
        reach(app.buttons["Add a task to Groceries"])
        app.buttons["Add a task to Groceries"].tap()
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
        XCTAssertTrue(app.buttons["Throw everything in the bin"].waitForExistence(timeout: 5))
        shot("36 folder question")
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
        openSettings("Connections", "Reminders")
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

    func testCopyingMyReminders() {
        launch("-empty", "-todo")
        app.buttons["Routine"].tap()
        openSettings("Connections", "Reminders")
        app.buttons["copyReminders"].tap()
        XCTAssertTrue(app.buttons["Copy 4 reminders"].waitForExistence(timeout: 5))
        shot("A6 copy my reminders")
        toggle("copy-Groceries").tap()
        XCTAssertTrue(app.buttons["Copy 2 reminders"].waitForExistence(timeout: 3))
        app.buttons["copyNow"].tap()
        shows("2 reminders copied")
        shows("Water grandpa's plants")
        shot("A7 reminders copied")
        app.buttons["copyDone"].tap()

        // Once more: only what was left out before.
        XCTAssertTrue(app.buttons["copyReminders"].waitForExistence(timeout: 5))
        XCTAssertEqual(toggle("syncReminders").value as? String, "0")
        app.buttons["copyReminders"].tap()
        XCTAssertTrue(app.buttons["Copy 2 reminders"].waitForExistence(timeout: 5))
        app.buttons["copyNow"].tap()
        shows("2 reminders copied")
        app.buttons["copyDone"].tap()
        app.buttons["copyReminders"].tap()
        shows("Nothing to copy")
        app.buttons["Close"].firstMatch.tap()

        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        app.buttons["To-do"].tap()
        XCTAssertTrue(folder("Family").waitForExistence(timeout: 5))
        XCTAssertTrue(folder("Groceries").exists)
        folder("Groceries").tap()
        XCTAssertTrue(app.buttons["Mark Buy milk done"].waitForExistence(timeout: 5))
        shot("A8 copied reminders in To-do")
    }

    // MARK: Calendar

    func testTodaysEventsShowUnderTheRoutine() {
        launch()
        XCTAssertFalse(app.staticTexts["Calendar"].exists, "events must stay away until they are switched on")
        openSettings("Connections", "Calendar")
        toggle("showEvents").tap()
        XCTAssertTrue(app.switches["Work"].firstMatch.waitForExistence(timeout: 5))
        turnOn("addTodos")
        XCTAssertEqual(toggle("addRoutine").value as? String, "0", "the routine is a choice of its own")
        turnOn("addRoutine")
        shot("52 calendar settings")
        app.buttons["Done"].tap()
        shows("If you start now, Team meeting begins before your routine ends.")
        app.swipeUp()
        shot("53 events under the routine")
    }

    // MARK: Obsidian

    func testAVaultFillsBothSections() {
        launch("-empty", "-todo")
        app.buttons["Routine"].tap()
        openSettings("Connections")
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
        openSettings("Connections", "Obsidian")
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
        app.buttons["Options for Work"].tap()
        app.buttons["Remove folder"].tap()
        let answers = ["Keep what's inside", "Throw everything in the bin"].map { app.buttons[$0] }
        XCTAssertTrue(answers[1].waitForExistence(timeout: 5))
        shot("46 large text question")
        XCTAssertTrue(answers.allSatisfy(\.isHittable), "an answer is out of reach")
    }

    // MARK: Introduction, start time, profiles and icons

    func testTheIntroductionAsksOnce() {
        launch("-intro")
        XCTAssertTrue(app.buttons["continue"].waitForExistence(timeout: 10))
        shot("54 intro")
        app.buttons["continue"].tap()
        shows("All in one place")
        shot("55 intro contents")
        app.buttons["continue"].tap()
        shows("Start on time?")
        shot("56 intro question")
        app.buttons["Back"].tap()
        shows("All in one place")
        app.buttons["continue"].tap()
        XCTAssertEqual(toggle("introRepeats").value as? String, "1")
        toggle("introStartsOnOpen").tap()
        app.buttons["Turn on"].tap()
        shows("Nothing planned for today")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set a start time'")).firstMatch.exists)
        openSettings("Start time")
        XCTAssertEqual(toggle("startTime").value as? String, "1")
        XCTAssertEqual(toggle("repeats").value as? String, "1")
        XCTAssertEqual(toggle("startsOnOpen").value as? String, "0", "the answer must be kept")
        shot("57 start time settings")
        toggle("startTime").tap()
        XCTAssertTrue(app.switches["repeats"].firstMatch.waitForNonExistence(timeout: 5))
    }

    func testTheIntroductionInDarkAndLargeText() {
        launch("-intro", "-dark")
        app.buttons["continue"].tap()
        shot("58 dark intro contents")
        app.buttons["continue"].tap()
        shot("59 dark intro question")
        launch("-intro", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 10))
        shot("60 large text intro")
        app.buttons["Skip"].tap()
        shows("Nothing planned for today")
    }

    func testOpeningInTheMorningStartsTheRoutineOnce() {
        launch("-morning")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 10), "the routine did not start by itself")
        shows("Drink water")
        app.buttons["End routine"].firstMatch.tap()
        XCTAssertTrue(app.buttons["endRoutine"].waitForExistence(timeout: 5))
        app.buttons["endRoutine"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        // Opening it again the same morning leaves it alone.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.buttons["start"].exists, "the routine started a second time")
    }

    func testMakingAProfile() {
        launch()
        XCTAssertFalse(app.buttons["profileMenu"].exists, "profiles must not show until there are two")
        openSettings("Routine", "Profiles")
        app.buttons["addProfile"].tap()
        typeName("Work")
        shot("61 new profile")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["planDay"].waitForExistence(timeout: 5))
        shot("62 profiles")
        // Today gets the new profile, which is still empty.
        app.buttons["planDay"].tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        shot("63 choose a date")
        app.buttons["save"].tap()
        shot("64 planned date")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["profileMenu"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["profileMenu"].value as? String, "Work")
        shows("Nothing planned for today")
        app.buttons["Add a task"].firstMatch.tap()
        typeName("Pack my bag")
        app.buttons["save"].tap()
        shows("1 task, 10 min")
        shot("65 work profile")
    }

    // MARK: Several routines

    private func stop(_ name: String) -> XCUIElement { app.buttons["routine \(name)"].firstMatch }

    /// From one routine to two: the line comes with the second one.
    func testAddingARoutine() {
        launch()
        XCTAssertFalse(app.buttons["routine Morning"].exists, "nothing shows until there are two")
        let add = app.buttons["addRoutine"].firstMatch
        reach(add)
        shot("R0 add another")
        add.tap()
        typeName("Evening")
        app.buttons["startWith"].firstMatch.tap()
        app.buttons["Wind down"].firstMatch.tap()
        toggle("routineTime").tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        shot("R1 new routine")
        app.buttons["save"].tap()
        XCTAssertTrue(stop("Evening").waitForExistence(timeout: 5))
        XCTAssertTrue(stop("Evening").isSelected, "the new one is shown")
        XCTAssertTrue(stop("Morning").exists)
        shows("6 tasks, 51 min with cooldowns")
        shot("R2 the line")
        // A tap on the one that is shown opens it.
        stop("Evening").tap()
        XCTAssertTrue(app.buttons["routineTasks"].waitForExistence(timeout: 5))
        shot("R3 edit routine")
        app.buttons["Delete routine"].firstMatch.tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(stop("Evening").waitForNonExistence(timeout: 5))
        shows("5 tasks, 38 min with cooldowns")
    }

    func testSwitchingRoutines() {
        launch("-routines", "-untimed")
        shows("5 tasks, 38 min with cooldowns")
        shot("R4 three routines")
        stop("Gym").tap()
        XCTAssertTrue(stop("Gym").isSelected)
        shows("7 tasks, 90 min with cooldowns")
        shot("R5 gym")
        app.swipeUp()
        XCTAssertTrue(task("Workout").waitForExistence(timeout: 5))
        XCTAssertFalse(task("Get dressed").exists, "only this routine's tasks belong here")
        app.swipeDown()
        // The sun can be pulled along the line.
        let from = stop("Gym").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)), to = stop("Morning").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(stop("Morning").isSelected)
        shows("5 tasks, 38 min with cooldowns")
        stop("Evening").tap()
        app.buttons["start"].tap()
        shows("Tidy up")
        shot("R6 the evening runs")
    }

    /// When one is done, the light goes on to the next one.
    func testTheNextRoutine() {
        launch("-routines", "-untimed", "-morningDone")
        XCTAssertTrue(stop("Morning").waitForExistence(timeout: 5))
        XCTAssertEqual(stop("Morning").value as? String, "Done")
        XCTAssertTrue(stop("Evening").isSelected)
        shot("R7 morning done")
        stop("Morning").tap()
        shows("Morning complete")
        shows("All 5 tasks are done. Evening is next.")
        shot("R8 morning complete")
    }

    func testRoutinesInOtherLooks() {
        launch("-routines", "-ink")
        XCTAssertTrue(stop("Gym").waitForExistence(timeout: 5))
        shot("R9 white lines")
        launch("-routines", "-gold", "-morningDone")
        XCTAssertTrue(stop("Gym").waitForExistence(timeout: 5))
        stop("Evening").tap()
        XCTAssertTrue(stop("Evening").isSelected)
        shot("RA gold lines")
        launch("-routines", "-dark", "-hour", "22")
        XCTAssertTrue(stop("Gym").waitForExistence(timeout: 5))
        shot("RB at night")
        launch("-routines", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(stop("Gym").waitForExistence(timeout: 5))
        shot("RC large text")
    }

    func testRoutinesInSettings() {
        launch("-routines", "-profiles")
        openSettings("Routine", "Routines")
        XCTAssertTrue(app.buttons["edit Gym"].waitForExistence(timeout: 5))
        shot("RD routines in settings")
        app.buttons["edit Gym"].tap()
        XCTAssertTrue(app.buttons["routineTasks"].waitForExistence(timeout: 5))
        app.buttons["routineTasks"].tap()
        XCTAssertTrue(task("Workout").waitForExistence(timeout: 5))
        shot("RE tasks of the gym")
    }

    /// Only for its film: the sun glides along the line, and the lines part.
    func testMotionOfTheRoutines() {
        for look in [[], ["-ink"]] {
            launch(["-routines", "-untimed", "-motion"] + look)
            XCTAssertTrue(stop("Gym").waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            for name in ["Gym", "Evening", "Morning", "Evening"] {
                stop(name).tap()
                Thread.sleep(forTimeInterval: 1.4)
            }
            let from = stop("Evening").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)), to = stop("Morning").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 1.4)
            XCTAssertTrue(stop("Morning").isSelected)
        }
    }

    func testSwitchingProfiles() {
        launch("-profiles")
        shows("5 tasks, 38 min with cooldowns")
        app.buttons["profileMenu"].tap()
        XCTAssertTrue(app.buttons["Work"].waitForExistence(timeout: 5))
        shot("66 profile menu")
        app.buttons["Work"].tap()
        shows("4 tasks, 13 min with cooldowns")
        shot("67 switched to work")
        app.swipeUp()
        XCTAssertTrue(task("Wash face").waitForExistence(timeout: 5))
        XCTAssertFalse(task("Stretch").exists, "only this profile's tasks belong here")
        app.swipeDown()
        app.buttons["start"].tap()
        shows("Drink water")
    }

    // MARK: Packs

    func testMakingAPack() {
        launch("-profiles")
        openSettings("Routine", "Packs")
        XCTAssertTrue(app.buttons["makePack"].waitForExistence(timeout: 5))
        shot("94 no packs yet")
        app.buttons["makePack"].tap()
        typeName("Strong start")
        shot("95 new pack")
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Work'")).firstMatch
        reach(work)
        work.tap()
        XCTAssertTrue(work.isSelected)
        shot("96 pack routines")
        app.buttons["save"].tap()
        // The page as others will see it.
        XCTAssertTrue(app.buttons["sharePack"].waitForExistence(timeout: 5))
        let personal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Personal'")).firstMatch
        personal.tap()
        shows("Breakfast")
        shot("97 own pack")
        app.buttons["sharePack"].tap()
        // iOS shows what is sent, with its name.
        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Strong start'"))
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(sent.count, 0)
        shot("98 sharing a pack")
    }

    func testOpeningAPack() {
        launch("-pack")
        shows("Train and rest")
        shows("Made by Sam")
        shot("99 opened pack")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gym day'")).firstMatch.tap()
        shows("Workout")
        shot("A0 pack routine open")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gym day'")).firstMatch.tap()
        toggle("usesTimes").tap()
        shot("A1 pack options")
        app.buttons["addPack"].tap()
        // Both are there, and what was there before stayed.
        shows("Gym day")
        shows("Rest day")
        shows("Personal")
        shot("A2 profiles from a pack")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["profileMenu"].waitForExistence(timeout: 5))
    }

    /// The same pack for one day: both come onto the line, beside the routine that was there.
    func testAPackBecomesRoutines() {
        launch("-pack")
        shows("Train and rest")
        let target = app.buttons["packTarget"].firstMatch
        reach(target)
        target.tap()
        app.buttons["New routines"].firstMatch.tap()
        XCTAssertEqual(app.buttons["addPack"].label, "Add 2 routines")
        shot("RF pack as routines")
        app.buttons["addPack"].tap()
        XCTAssertTrue(stop("Rest day").waitForExistence(timeout: 5))
        XCTAssertTrue(stop("Rest day").isSelected)
        XCTAssertTrue(stop("Gym day").exists && stop("Morning").exists)
        shot("RG routines from a pack")
    }

    func testOnePackRoutineReplacesMine() {
        launch("-pack", "-dark")
        shows("Train and rest")
        app.buttons["Add Gym day"].tap()
        XCTAssertFalse(app.buttons["Add Gym day"].isSelected)
        shot("A3 one routine chosen")
        let target = app.buttons["packTarget"].firstMatch
        reach(target)
        target.tap()
        app.buttons["My routine"].firstMatch.tap()
        toggle("replaces").tap()
        shot("A4 replace")
        app.buttons["addPack"].tap()
        app.buttons["Replace"].firstMatch.tap()
        shows("5 tasks, 50 min with cooldowns")
        XCTAssertFalse(app.buttons["profileMenu"].exists)
    }

    func testAPackFillsAnEmptyRoutine() {
        launch("-empty", "-pack")
        shows("Train and rest")
        app.buttons["Add Rest day"].tap()
        XCTAssertEqual(app.buttons["addPack"].label, "Add to my routine")
        app.buttons["addPack"].tap()
        shows("7 tasks, 90 min with cooldowns")
    }

    func testAFileThatIsNoPack() {
        launch("-badPack")
        shows("This pack can't be opened")
        shot("A5 not a pack")
        app.buttons["Close"].tap()
        shows("5 tasks, 38 min with cooldowns")
    }

    func testChoosingAnIcon() {
        launch()
        openSettings("App icon")
        XCTAssertTrue(app.buttons["icon steps"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["icon dawn"].isSelected, "the sun behind the line is the app's own")
        XCTAssertFalse(app.buttons["icon comet"].exists, "the others stay out of the way")
        shot("69 app icons")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // The last one is the app's own again.
        for (number, name) in [("70", "white"), ("71", "steps"), ("72", "automatic"), ("73", "dark"), ("C2", "comet"), ("74", "dawn")] {
            if name == "dawn" {
                // One of the others is in use now, so the page opens with them.
                app.navigationBars.buttons.firstMatch.tap()
                app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'App icon'")).firstMatch.tap()
                XCTAssertTrue(app.buttons["icon comet"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["icon comet"].isSelected)
                shot("C3 comet chosen")
            }
            if name == "automatic" {
                app.buttons["moreIcons"].tap()
                XCTAssertTrue(app.buttons["icon sunrise"].waitForExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 1)
                shot("C1 more app icons")
            }
            app.buttons["icon \(name)"].tap()
            let ok = springboard.alerts.firstMatch.buttons.firstMatch
            // The first change can take iOS a while.
            XCTAssertTrue(ok.waitForExistence(timeout: 40), "iOS did not say that it changed the icon")
            answer(ok)
            for _ in 0..<10 where !app.buttons["icon \(name)"].isSelected { Thread.sleep(forTimeInterval: 0.5) }
            XCTAssertTrue(app.buttons["icon \(name)"].isSelected, "\(name) was not taken")
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 2)
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = "\(number) home screen \(name)"
            picture.lifetime = .keepAlways
            add(picture)
            app.activate()
            XCTAssertTrue(app.buttons["icon \(name)"].waitForExistence(timeout: 5))
        }
    }

    // MARK: Upcoming

    /// The Upcoming in a folder, or the one on the page.
    private func upcoming(_ folder: String? = nil) -> XCUIElement { app.buttons[folder.map { "upcoming \($0)" } ?? "upcoming"].firstMatch }

    private func dayFromNow(_ days: Int, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.setLocalizedDateFormatFromTemplate(format)
        return formatter.string(from: Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now)
    }

    /// In a folder and on the page, everything stands under a title that says what it is. A list looks like one, even when it is empty.
    func testEverythingHasItsPlace() {
        launch("-todo", "-sorted", "-corners", "round", "-dark")
        let groceries = list("Groceries"), parcel = app.staticTexts["Return the parcel"].firstMatch
        XCTAssertTrue(groceries.waitForExistence(timeout: 10))
        XCTAssertEqual(groceries.value as? String, "Empty list, open")
        XCTAssertLessThan(title("today").frame.maxY, title("folders").frame.minY)
        XCTAssertLessThan(title("today", inFolder: true).frame.maxY, parcel.frame.minY)
        XCTAssertLessThan(parcel.frame.maxY, title("lists", inFolder: true).frame.minY)
        XCTAssertLessThan(title("lists", inFolder: true).frame.maxY, groceries.frame.midY)
        shot("O1 sorted")

        // It closes and opens like a folder.
        let add = app.buttons["Add an item to Groceries"]
        groceries.tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 5))
        XCTAssertEqual(groceries.value as? String, "Empty list, closed")
        groceries.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        // Whoever adds an item can type right away.
        reach(add)
        add.tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        app.typeText("Oat milk")
        shot("O2 adding an item")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["Oat milk"].waitForExistence(timeout: 5))
        XCTAssertEqual(groceries.value as? String, "List, 0 of 1 done, open")
        app.buttons["Oat milk"].tap()
        XCTAssertEqual(groceries.value as? String, "List, all done, open")

        // A folder takes a list just as easily as a task.
        let addList = app.buttons["Add a list to Travel"]
        reach(addList)
        addList.tap()
        typeName("Packing")
        shot("O3 a list for a folder")
        app.buttons["save"].tap()
        XCTAssertTrue(list("Packing").waitForExistence(timeout: 5))
        XCTAssertEqual(folder("Travel").value as? String, "1 empty list, open")
        shot("O4 a list in a folder")
        reach(upcoming())
        upcoming().tap()
        shows("Renew the passport")
        shot("O5 the end of the page")
    }

    /// The same page with other corners, and with the look of before in the light.
    func testTheSortedPageInOtherLooks() {
        launch("-todo", "-sorted")
        XCTAssertTrue(list("Groceries").waitForExistence(timeout: 10))
        shot("O6 smooth corners")
        launch("-todo", "-sorted", "-classic", "-corners", "round")
        XCTAssertTrue(list("Groceries").waitForExistence(timeout: 10))
        shot("O7 in the light")
        app.swipeUp()
        reach(upcoming())
        upcoming().tap()
        shows("Renew the passport")
        shot("O8 the end in the light")
    }

    func testLaterTasksWaitInUpcoming() {
        launch("-todo", "-upcoming")
        shows("Return the parcel")
        for later in ["Pay rent", "Pack the bags", "Book the train"] { XCTAssertFalse(app.staticTexts[later].exists, "\(later) is not for today") }
        // All of it is in one place, and a folder only says how many wait.
        XCTAssertEqual(folder("Personal").value as? String, "Nothing today, 2 upcoming, open")
        XCTAssertFalse(upcoming("Personal").exists, "never twice")
        let page = upcoming()
        XCTAssertEqual(page.label, "Upcoming")
        XCTAssertEqual(page.value as? String, "4 tasks, next tomorrow, closed")
        shot("74 today only")

        // It opens and closes where it was tapped.
        reach(page)
        page.tap()
        for later in ["Book the train", "Pay rent", "Pack the bags", "Renew the passport"] {
            XCTAssertTrue(app.staticTexts[later].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts.matching(identifier: later).count, 1, "never twice")
        }
        XCTAssertTrue(app.descendants(matching: .any)[dayFromNow(2, "EEEEdMMMM")].exists, "each day has its date")
        Thread.sleep(forTimeInterval: 1)
        shot("75 upcoming")
        XCTAssertTrue(page.isHittable, "it can be closed from the same place")
        page.tap()
        XCTAssertTrue(app.staticTexts["Pay rent"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(page.value as? String, "4 tasks, next tomorrow, closed")
        page.tap()

        // Without its date it belongs to now, so it goes up into its folder.
        let rent = app.staticTexts["Pay rent"]
        XCTAssertTrue(rent.waitForExistence(timeout: 5))
        reach(rent)
        rent.tap()
        let date = app.switches["dateToggle"].firstMatch
        for _ in 0..<4 where !(date.exists && date.isHittable) { app.swipeUp() }
        turnOff("dateToggle")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(folder("Personal").value as? String, "1 left, open")
        XCTAssertEqual(page.value as? String, "3 tasks, next tomorrow, open")
        XCTAssertEqual(app.staticTexts.matching(identifier: "Pay rent").count, 1, "never twice")
    }

    /// Every task has a tag that says where it belongs. What has no folder says so, and is put into one from its menu.
    func testTagsSayWhereSomethingBelongs() {
        launch("-todo", "-upcoming", "-corners", "round")
        let page = upcoming(), inVacation = app.staticTexts.matching(identifier: "In Vacation")
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        XCTAssertEqual(inVacation.count, 1, "the one in Vacation for today")
        shot("37 tags")
        reach(page)
        page.tap()
        let train = app.staticTexts["Book the train"].firstMatch
        XCTAssertTrue(train.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["In Personal"].firstMatch.exists)
        XCTAssertEqual(inVacation.count, 2)
        Thread.sleep(forTimeInterval: 1)
        shot("37b tags in upcoming")
        reach(train)
        train.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Move to"].waitForExistence(timeout: 5))
        app.buttons["Move to"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("39 move to")
        // The folder itself lies below the menu.
        app.buttons.matching(NSPredicate(format: "label == 'Vacation'")).allElementsBoundByIndex.first { $0.isHittable }?.tap()
        for _ in 0..<10 where inVacation.count < 3 { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(inVacation.count, 3, "it says so right away")
        XCTAssertEqual(page.value as? String, "4 tasks, next tomorrow, open", "it still waits in the same place")
        shot("40 moved")
        // In its folder the name on top says enough for those who switch the tags off. Outside of it, they stay.
        let menu = app.buttons["sectionMenu"]
        for _ in 0..<6 where !(menu.exists && menu.isHittable) { app.swipeDown() }
        menu.tap()
        XCTAssertTrue(app.buttons["Folder tags"].waitForExistence(timeout: 5))
        app.buttons["Folder tags"].tap()
        for _ in 0..<10 where inVacation.count > 2 { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(inVacation.count, 2)
    }

    func testTickingAheadOfTime() {
        launch("-todo", "-upcoming", "-dark")
        let page = upcoming()
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        reach(page)
        page.tap()
        XCTAssertTrue(done("Book the train").waitForExistence(timeout: 5))
        // It drops into the light, and the next one is the first.
        reach(done("Book the train"))
        done("Book the train").tap()
        XCTAssertTrue(undone("Book the train").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(page.value as? String, "3 tasks, next on \(dayFromNow(2, "EEEE")), open")
        XCTAssertGreaterThan(rest(undone("Book the train")), rest(page))
        shot("79 upcoming on the page")
        // With the look of before it stays in there for the day.
        launch("-todo", "-upcoming", "-dark", "-classic")
        reach(page)
        page.tap()
        XCTAssertTrue(done("Book the train").waitForExistence(timeout: 5))
        done("Book the train").tap()
        XCTAssertTrue(undone("Book the train").waitForExistence(timeout: 5))
        XCTAssertEqual(page.value as? String, "3 tasks, next on \(dayFromNow(2, "EEEE")), open")
    }

    /// For those who want what comes later in its folder.
    func testUpcomingInsideFolders() {
        launch("-todo", "-upcoming", "-dark")
        XCTAssertTrue(upcoming().waitForExistence(timeout: 10))
        chooseUpcomingInFolders()
        let personal = upcoming("Personal"), rentDay = dayFromNow(2, "EEEE")
        XCTAssertTrue(personal.waitForExistence(timeout: 5))
        XCTAssertEqual(folder("Personal").value as? String, "Nothing today, open", "how many wait is said once, in the title below")
        XCTAssertEqual(personal.value as? String, "2 tasks, next on \(rentDay), closed")
        XCTAssertEqual(upcoming("Vacation").value as? String, "1 task, on \(dayFromNow(3, "EEEE")), closed")
        reach(personal)
        personal.tap()
        XCTAssertTrue(app.staticTexts["Pay rent"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        shot("78 upcoming in folders")
        let date = app.descendants(matching: .any)[dayFromNow(2, "EEEEdMMMM")].firstMatch, height = date.frame.height
        reach(upcoming())
        XCTAssertEqual(upcoming().label, "Upcoming in no folder")
        XCTAssertEqual(upcoming().value as? String, "1 task, tomorrow, closed")
        // Closed, the folder says it itself.
        for _ in 0..<6 where !(folder("Personal").exists && folder("Personal").isHittable) { app.swipeDown() }
        folder("Personal").tap()
        XCTAssertTrue(personal.waitForNonExistence(timeout: 5))
        XCTAssertEqual(folder("Personal").value as? String, "Nothing today, 2 upcoming, closed")
        folder("Personal").tap()
        XCTAssertTrue(personal.waitForExistence(timeout: 5))
        chooseUpcomingInFolders()
        XCTAssertTrue(personal.waitForNonExistence(timeout: 5), "and back again")
        reach(upcoming())
        upcoming().tap()
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(date.frame.height, height, accuracy: 1, "a date is as large in a folder as on the page")
    }

    private func chooseUpcomingInFolders() {
        let menu = app.buttons["sectionMenu"]
        for _ in 0..<6 where !(menu.exists && menu.isHittable) { app.swipeDown() }
        menu.tap()
        let choice = app.buttons["Upcoming inside folders"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        // The menu stays open for the next choice.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95)).tap()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 5))
    }

    /// The page is at its end, and can only move once it has become longer. On a slow Mac that takes a moment, so it is tried several times.
    func testOpeningAtTheEndOfThePage() {
        launch("-todo", "-busy")
        let page = upcoming(), height = app.frame.height
        XCTAssertTrue(folder("Folder 1").waitForExistence(timeout: 10))
        for turn in 1...4 {
            for _ in 0..<8 where !(page.exists && page.isHittable && page.frame.maxY < app.buttons["addButton"].frame.minY) { app.swipeUp() }
            XCTAssertGreaterThan(page.frame.midY, height * 0.5, "it has to start at the end")
            page.tap()
            var isUp = false
            for _ in 0..<12 where !isUp {
                Thread.sleep(forTimeInterval: 0.3)
                isUp = page.frame.midY < height * 0.45
            }
            XCTAssertTrue(isUp, "the page moves up to show what came out, also the \(turn). time")
            page.tap()
            Thread.sleep(forTimeInterval: 1.2)
        }
    }

    /// Someone who plans a lot: ten folders, sixty to-dos for later.
    func testMotionOfManyLaterTasks() {
        launch("-motion", "-todo", "-busy")
        XCTAssertTrue(folder("Folder 1").waitForExistence(timeout: 10))
        chooseUpcomingInFolders()
        let first = upcoming("Folder 1")
        reach(first)
        for _ in 0..<2 {
            Thread.sleep(forTimeInterval: 1.5)
            first.tap()
        }
        Thread.sleep(forTimeInterval: 1.5)
        app.swipeDown()
        chooseUpcomingInFolders()
        let page = upcoming()
        for _ in 0..<8 where !(page.exists && page.isHittable && page.frame.maxY < app.buttons["addButton"].frame.minY) { app.swipeUp() }
        XCTAssertTrue((page.value as? String ?? "").hasPrefix("61 tasks, next tomorrow"))
        let height = app.frame.height
        XCTAssertGreaterThan(page.frame.midY, height * 0.5, "low enough that what it opens goes on behind the tab bar")
        for opens in [true, false] {
            Thread.sleep(forTimeInterval: 1.5)
            page.tap()
            guard opens else { continue }
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertLessThan(page.frame.midY, height * 0.45, "the page moves up to show what came out")
            XCTAssertTrue(page.isHittable)
        }
        Thread.sleep(forTimeInterval: 1.5)
    }

    func testChoosingWhatShows() {
        launch("-todo", "-upcoming")
        shows("Return the parcel")
        app.buttons["sectionMenu"].tap()
        XCTAssertTrue(app.buttons["Folders"].waitForExistence(timeout: 5))
        shot("76 section menu")
        app.buttons["Folders"].tap()
        XCTAssertTrue(app.buttons["Lists"].waitForExistence(timeout: 5), "the menu stays open for the next choice")
        app.buttons["Lists"].tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95)).tap()
        XCTAssertTrue(folder("Personal").waitForNonExistence(timeout: 5))
        XCTAssertFalse(list("Groceries").exists)
        shows("Return the parcel")
        XCTAssertEqual(app.buttons["sectionMenu"].value as? String, "2 hidden")
        shot("77 folders hidden")
    }

    // MARK: Dynamic Island and Lock Screen

    private var board: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    /// All of the screen, with what iOS shows on top of the app.
    private func screen(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    private func openIsland() {
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.2)
        Thread.sleep(forTimeInterval: 1.2)
    }

    /// Off, and on again: then the Lock Screen is there.
    private func lock() {
        let button = NSSelectorFromString("pressLockButton")
        XCUIDevice.shared.perform(button)
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.perform(button)
        Thread.sleep(forTimeInterval: 2)
    }

    /// iOS asks once, under the first card. It needs a while to draw that one.
    private func allowIsland() {
        let allow = board.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 60) { allow.tap() }
        Thread.sleep(forTimeInterval: 2)
    }

    /// Someone leaves the app in the middle of the routine, and goes on without opening it.
    func testTheRoutineInTheDynamicIsland() {
        // For every tap iOS starts a helper of its own first. An iPhone does that at once, a Mac in up to a minute and a half. The app answers right after it.
        let patience = 150.0
        launch("-island", "-running", "-patient", "-dark")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 15))
        XCUIDevice.shared.press(.home)
        lock()
        allowIsland()
        let pause = board.buttons["Pause"].firstMatch, goOn = board.buttons["Go on"].firstMatch, done = board.buttons["Done"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 30))
        screen("X1 locked")
        pause.tap()
        let isPaused = goOn.waitForExistence(timeout: patience)
        screen("X2 paused")
        if !isPaused {
            // Did the app never hear of it, or did the card not follow?
            app.activate()
            Thread.sleep(forTimeInterval: 3)
            shot("X2b in the app")
        }
        XCTAssertTrue(isPaused, "paused without opening the app")
        goOn.tap()
        XCTAssertTrue(done.waitForExistence(timeout: patience))
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        screen("X3 beside the camera")
        openIsland()
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        screen("X4 opened")
        done.tap()
        // It closes by itself after a while.
        let next = board.buttons["Start now"].firstMatch
        for _ in 0..<3 where !next.waitForExistence(timeout: patience / 3) { openIsland() }
        XCTAssertTrue(next.waitForExistence(timeout: 15), "the cooldown has begun")
        screen("X5 cooldown")
        app.activate()
        shows("Cooldown")
    }

    /// What else can be there: a quick task, the time someone takes, and what is left today. That one only for those who switch it on.
    func testOtherThingsInTheIsland() {
        func leave(until text: String, _ name: String) {
            XCUIDevice.shared.press(.home)
            lock()
            allowIsland()
            XCTAssertTrue(board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 60), "\(text) is not on the Lock Screen")
            screen(name)
        }
        launch("-island", "-quickPage", "-dark", "-corners", "round")
        XCTAssertTrue(app.buttons["quick 15"].waitForExistence(timeout: 15))
        app.buttons["quick 15"].tap()
        XCTAssertTrue(quick("15 min timer").waitForExistence(timeout: 5))
        leave(until: "15 min timer", "X6 quick task")
        launch("-island", "-tracking", "-dark", "-corners", "round")
        XCTAssertTrue(app.buttons["finishTrack"].waitForExistence(timeout: 15))
        leave(until: "in your routine", "X7 taking the time")
        launch("-island", "-dark", "-corners", "round")
        openSettings("Dynamic Island")
        XCTAssertEqual(toggle("liveTimers").value as? String, "1")
        XCTAssertEqual(toggle("liveLeft").value as? String, "0", "off until someone wants it")
        turnOn("liveLeft")
        shot("X8 its settings")
        app.navigationBars["Dynamic Island"].buttons["Done"].tap()
        leave(until: "left today", "X9 left today")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        screen("X10 left today, beside the camera")
        openIsland()
        screen("X11 left today, opened")
    }

    /// Nobody touches the iPhone and the app sleeps, while one task follows the other.
    func testTheLockScreenGoesOnWithoutTheApp() {
        let begin = Date.now
        launch("-island", "-brief", "-dark")
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 15))
        XCUIDevice.shared.press(.home)
        lock()
        allowIsland()
        for (name, moment) in [("Y1 first task", 0.0), ("Y2 its time is up", 78), ("Y3 second task", 115), ("Y4 third task", 170), ("Y5 all over", 225)] {
            let left = moment - Date.now.timeIntervalSince(begin)
            if left > 0 { Thread.sleep(forTimeInterval: left) }
            screen(name)
        }
    }

    // MARK: Taking the time of a task

    /// Someone chooses a task, does it, and keeps the time it had.
    func testTakingTheTimeOfATask() {
        launch("-dark", "-corners", "round")
        let track = app.buttons["trackTime"]
        reach(track)
        shot("V1 beside edit")
        track.tap()
        let start = app.buttons["startTrack"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["cardPlace"].firstMatch.label, "1 of 5")
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["Stretch"].firstMatch.waitForExistence(timeout: 5), "a slide brings the next task")
        XCTAssertEqual(app.staticTexts["cardPlace"].firstMatch.label, "2 of 5")
        shot("V2 choose a task")
        start.tap()
        let done = app.buttons["finishTrack"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["strip Shower"].exists, "there is only this one now")
        // After a second or two it was a slip, so nothing is asked.
        done.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 7)
        shot("V3 on its way")
        done.tap()
        XCTAssertTrue(app.buttons["Keep 5 min"].waitForExistence(timeout: 5))
        app.buttons["Keep 5 min"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["strip Shower"].waitForExistence(timeout: 5), "and the others are back")
        app.buttons["closeTasks"].tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["trackRow"].exists)
    }

    /// Seven and a half minutes into a task, someone opens the app again. Its card is there, and the routine gets the exact time.
    func testATrackedTimeGoesIntoTheRoutine() {
        launch("-tracking", "-dark", "-corners", "round")
        let done = app.buttons["finishTrack"]
        XCTAssertTrue(done.waitForExistence(timeout: 15), "its card comes back by itself")
        shot("V4 seven minutes later")
        app.buttons["closeTasks"].tap()
        let row = app.buttons["trackRow"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        shot("V5 its row on the page")
        row.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        let use = app.buttons["useTrack"]
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Skincare took"].exists)
        shot("V6 how long it took")
        use.tap()
        XCTAssertTrue(app.buttons["startTrack"].waitForExistence(timeout: 5))
        shot("V7 in the routine")
        app.buttons["closeTasks"].tap()
        let skincare = task("Skincare")
        reach(skincare)
        XCTAssertNotNil(skincare.label.range(of: "[78] min [0-9]+ sec", options: .regularExpression), skincare.label)
        shot("V8 in the list")
        // Minus goes to the whole minute below.
        skincare.tap()
        let length = app.descendants(matching: .any)["Time to finish"].firstMatch
        XCTAssertTrue(length.waitForExistence(timeout: 5))
        XCTAssertTrue((length.value as? String ?? "").hasSuffix("sec"))
        shot("V9 its card")
    }

    /// In the light, with very large text, and the answer that waits on the page.
    func testTakingTheTimeInOtherLooks() {
        launch("-tracked", "-classic")
        let row = app.buttons["trackRow"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the answer can wait")
        shot("W1 the answer waits")
        row.tap()
        XCTAssertTrue(app.buttons["useTrack"].waitForExistence(timeout: 5))
        shot("W2 in the light")
        launch("-tracking", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(app.buttons["finishTrack"].waitForExistence(timeout: 15))
        shot("W3 large text")
        app.buttons["finishTrack"].tap()
        XCTAssertTrue(app.buttons["useTrack"].waitForExistence(timeout: 5))
        shot("W4 large text, how long it took")
    }

    /// Filmed: the cards come, one starts, ends and gives its time to the routine.
    func testMotionOfTakingTheTime() {
        launch("-motion", "-dark", "-corners", "round")
        let track = app.buttons["trackTime"]
        reach(track)
        Thread.sleep(forTimeInterval: 1)
        track.tap()
        Thread.sleep(forTimeInterval: 1.8)
        app.swipeLeft()
        Thread.sleep(forTimeInterval: 1.4)
        app.buttons["startTrack"].tap()
        Thread.sleep(forTimeInterval: 8)
        app.buttons["finishTrack"].tap()
        Thread.sleep(forTimeInterval: 2)
        app.buttons["useTrack"].tap()
        Thread.sleep(forTimeInterval: 2)
        app.buttons["closeTasks"].tap()
        Thread.sleep(forTimeInterval: 1.6)
    }

    // MARK: Quick tasks

    private func quick(_ name: String) -> XCUIElement { app.buttons["quick \(name)"].firstMatch }
    private var nothingRuns: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Nothing is running'")).firstMatch }

    /// One tap starts one. It can get more time, and is gone once it is ticked.
    func testQuickTasks() {
        launch("-quickPage", "-dark", "-corners", "round")
        XCTAssertTrue(nothingRuns.waitForExistence(timeout: 10))
        shot("Q1 nothing running")
        app.buttons["quick 5"].tap()
        let plain = quick("5 min timer"), oven = quick("Check the oven"), name = app.textFields["quickName"].firstMatch
        XCTAssertTrue(plain.waitForExistence(timeout: 5), "it needs no name")
        XCTAssertFalse(nothingRuns.exists)
        name.tap()
        name.typeText("Check the oven")
        shot("Q2 typing")
        app.buttons["quick 10"].tap()
        XCTAssertTrue(oven.waitForExistence(timeout: 5))
        XCTAssertNotEqual(name.value as? String, "Check the oven", "ready for the next one")
        XCTAssertLessThan(plain.frame.minY, oven.frame.minY, "the one that ends first is on top")

        plain.tap()
        let more = app.buttons["more 5 5 min timer"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        shot("Q3 its buttons")
        more.tap()
        more.tap()
        for _ in 0..<12 where plain.frame.minY < oven.frame.minY { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertGreaterThan(plain.frame.minY, oven.frame.minY, "with more time it goes down")
        done("Check the oven").tap()
        XCTAssertTrue(oven.waitForNonExistence(timeout: 5))
        XCTAssertTrue(plain.exists)
    }

    /// The only one is ticked. Filmed: the tap has to count at once, and the row leaves with its tick on.
    func testMotionOfTickingAQuickTask() {
        launch("-quickPage", "-dark", "-corners", "round", "-motion")
        XCTAssertTrue(nothingRuns.waitForExistence(timeout: 10))
        // Tapped twice in a hurry: still only one.
        app.buttons["quick 5"].doubleTap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier == 'quick 5 min timer'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertEqual(rows.count, 1)
        done("5 min timer").tap()
        XCTAssertTrue(nothingRuns.waitForExistence(timeout: 3))
        XCTAssertFalse(rows.firstMatch.exists)
        Thread.sleep(forTimeInterval: 1.5)
        // One of two, while its buttons are open.
        app.buttons["quick 5"].tap()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["quick 10"].tap()
        XCTAssertTrue(quick("10 min timer").waitForExistence(timeout: 5))
        rows.firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
        done("5 min timer").tap()
        XCTAssertTrue(rows.firstMatch.waitForNonExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(quick("10 min timer").exists)
    }

    /// What is over, by day. One starts again, one is deleted, and then all of it is cleared.
    func testTheHistoryOfQuick() {
        launch("-quickPage", "-history", "-dark", "-corners", "round")
        let button = app.buttons["quickHistory"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        shot("H1 its button")
        button.tap()
        let oven = app.buttons["Start Check the oven again"].firstMatch, mia = app.buttons["Start Call Mia back again"].firstMatch
        XCTAssertTrue(oven.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Yesterday"].exists)
        XCTAssertLessThan(oven.frame.minY, mia.frame.minY, "the last one first")
        shot("H2 day by day")
        mia.tap()
        XCTAssertTrue(quick("Call Mia back").waitForExistence(timeout: 5), "it runs again")
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertTrue(done("Call Mia back").waitForExistence(timeout: 5))
        done("Call Mia back").tap()
        XCTAssertTrue(nothingRuns.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(mia.waitForExistence(timeout: 5))
        XCTAssertLessThan(mia.frame.minY, oven.frame.minY, "now it was the last one")
        XCTAssertEqual(app.buttons.matching(identifier: "Start Call Mia back again").count, 2, "and the one from before is still there")
        shot("H3 done again")
        app.buttons["clearHistory"].tap()
        XCTAssertTrue(app.buttons["Clear history"].waitForExistence(timeout: 5))
        shot("H4 clear")
        app.buttons["Clear history"].tap()
        XCTAssertTrue(mia.waitForNonExistence(timeout: 5))
        shot("H5 empty")
        launch("-quickPage", "-history", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(oven.waitForExistence(timeout: 5))
        shot("H6 large text")
    }

    func testQuickTasksInOtherLooks() {
        launch("-quickPage", "-timers", "-dark", "-corners", "round")
        XCTAssertTrue(quick("Call Mia back").waitForExistence(timeout: 10))
        XCTAssertTrue(quick("Turn the pizza").frame.minY < quick("Call Mia back").frame.minY)
        shot("Q4 running")
        quick("Call Mia back").tap()
        shot("Q5 one opened")
        launch("-quickPage", "-timers", "-classic", "-bin")
        XCTAssertTrue(quick("Call Mia back").waitForExistence(timeout: 10))
        shot("Q6 in the light")
        launch("-quickPage", "-timers", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(quick("Call Mia back").waitForExistence(timeout: 10))
        shot("Q7 large text")
    }

    /// Its time runs out while someone looks at it. It says so for a moment, and is gone.
    func testAQuickTaskEndsByItself() {
        launch("-quickPage", "-ending", "-dark", "-motion")
        let pizza = quick("Turn the pizza")
        XCTAssertTrue(pizza.waitForExistence(timeout: 10))
        let isUp = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Time is up'"), object: pizza)
        XCTAssertEqual(XCTWaiter.wait(for: [isUp], timeout: 40), .completed)
        shot("Q8 time is up")
        XCTAssertTrue(pizza.waitForNonExistence(timeout: 15))
        XCTAssertTrue(nothingRuns.waitForExistence(timeout: 5))
        // The others are one tap away, and so is this page.
        app.buttons["To-do"].tap()
        XCTAssertTrue(app.buttons["sectionMenu"].waitForExistence(timeout: 5))
        app.buttons["Quick"].tap()
        XCTAssertTrue(app.buttons["quick 5"].waitForExistence(timeout: 5))
    }

    /// "28:42 left, open" in seconds.
    private func secondsLeft(_ row: XCUIElement) -> Int {
        (row.value as? String ?? "").prefix { $0 != " " }.split(separator: ":").compactMap { Int($0) }.reduce(0) { $0 * 60 + $1 }
    }

    func testAQuickTaskWithReminders() {
        launch("-quickPage", "-dark")
        let name = app.textFields["quickName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Take out the laundry")
        app.buttons["quickMore"].tap()
        XCTAssertTrue(app.buttons["length 30"].waitForExistence(timeout: 5))
        app.buttons["length 30"].tap()
        XCTAssertTrue(app.buttons["length 30"].isSelected)
        let add = app.buttons["addReminder"]
        reach(add)
        add.tap()
        XCTAssertTrue(app.buttons["reminder 15"].waitForExistence(timeout: 5), "the first one comes in the middle")
        add.tap()
        XCTAssertTrue(app.buttons["reminder 10"].waitForExistence(timeout: 5))
        shot("Q9 more")
        app.buttons["Remove the reminder after 10 min"].tap()
        XCTAssertTrue(app.buttons["reminder 10"].waitForNonExistence(timeout: 5))
        // At the top of the page, a swipe down would close it.
        if !app.segmentedControls.firstMatch.isHittable { app.swipeDown() }
        app.segmentedControls.firstMatch.buttons["Ends at"].tap()
        shot("Q10 ends at")
        app.segmentedControls.firstMatch.buttons["Ends in"].tap()
        XCTAssertTrue(app.buttons["length 30"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["length 30"].isSelected, "going back and forth changes nothing")
        app.buttons["save"].tap()
        let laundry = quick("Take out the laundry")
        XCTAssertTrue(laundry.waitForExistence(timeout: 5))
        // A new name leaves its time alone.
        Thread.sleep(forTimeInterval: 2)
        let before = secondsLeft(laundry)
        laundry.tap()
        app.buttons["Edit Take out the laundry"].tap()
        typeName(" now")
        app.buttons["save"].tap()
        // Wherever the tap put the cursor in the name.
        let renamed = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'quick ' AND label CONTAINS 'now' AND label CONTAINS 'laundry'")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        // On a slow Mac all of this can take minutes, so only the order counts.
        let after = secondsLeft(renamed)
        XCTAssertTrue(after > 0 && after < before, "\(before) seconds were left, and then \(after)")
    }
}
