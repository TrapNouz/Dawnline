import Testing
import UIKit
import DawnlineCore
@testable import Dawnline

@MainActor
@Suite struct IconTests {
    /// A misspelled symbol name shows as an empty badge, so every one has to exist.
    @Test func everyIconExists() {
        let used = ["sun.horizon.fill", "plus", "minus", "checkmark", "xmark", "gearshape.fill", "chevron.right", "chevron.down", "minus.circle.fill"]
        let starter = AppData.starter().tasks.map(\.symbol)
        let defaults = [TodoItem(title: "").symbol, TodoList(name: "").symbol]
        let missing = (Icons.all + used + starter + defaults).filter { UIImage(systemName: $0) == nil }
        #expect(missing.isEmpty)
    }

    @Test func noIconIsListedTwice() {
        #expect(Set(Icons.all).count == Icons.all.count)
    }
}
