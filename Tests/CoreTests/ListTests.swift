import Foundation
import Testing
@testable import DawnlineCore

@Suite struct ListTests {
    private func groceries(removesDone: Bool) -> TodoList {
        var list = TodoList(name: "Groceries", entries: [ListEntry(title: "Chicken"), ListEntry(title: "Eggs"), ListEntry(title: "Milk")])
        list.removesDone = removesDone
        return list
    }

    @Test func tickedItemsLeaveOnlyTheListsThatWantIt() {
        var data = AppData(lists: [groceries(removesDone: true), groceries(removesDone: false)])
        data.lists[0].entries[0].isDone = true
        data.lists[1].entries[0].isDone = true
        #expect(data.hasDoneEntriesToRemove(except: []))
        data.removeDoneEntries(except: [])
        #expect(data.lists[0].entries.map(\.title) == ["Eggs", "Milk"])
        #expect(data.lists[1].entries.map(\.title) == ["Chicken", "Eggs", "Milk"])
        #expect(!data.hasDoneEntriesToRemove(except: []))
    }

    @Test func anItemThatWasJustTickedCanStillBeKept() {
        var data = AppData(lists: [groceries(removesDone: true)])
        data.lists[0].entries[0].isDone = true
        let chicken = data.lists[0].entries[0].id
        #expect(!data.hasDoneEntriesToRemove(except: [chicken]))
        data.removeDoneEntries(except: [chicken])
        #expect(data.lists[0].entries.count == 3)
        data.lists[0].entries[0].isDone = false
        data.removeDoneEntries(except: [])
        #expect(data.lists[0].entries.count == 3, "ticked by mistake, and unticked in time")
    }

    @Test func theListStaysWhenItsLastItemLeaves() {
        var data = AppData(lists: [groceries(removesDone: true)])
        for index in 0..<3 { data.lists[0].entries[index].isDone = true }
        data.removeDoneEntries(except: [])
        #expect(data.lists.count == 1)
        #expect(data.lists[0].entries.isEmpty)
    }

    @Test func theChoiceIsSavedAndOldListsStillOpen() throws {
        let list = groceries(removesDone: true)
        let bytes = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(TodoList.self, from: bytes) == list)
        var json = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["removesDone"] = nil
        #expect(try JSONDecoder().decode(TodoList.self, from: JSONSerialization.data(withJSONObject: json)).removesDone == false)
    }

    @Test func itAlsoLeavesTheNoteInObsidian() {
        var bench = Bench(AppData(lists: [groceries(removesDone: true)]))
        bench.sync()
        #expect(bench.line("Chicken") != nil)
        // Ticked and removed here.
        bench.data.lists[0].entries[0].isDone = true
        bench.sync()
        bench.data.removeDoneEntries(except: [])
        bench.sync()
        bench.sync()
        #expect(bench.line("Chicken") == nil)
        #expect(bench.data.lists[0].entries.map(\.title) == ["Eggs", "Milk"], "it must not come back")
        // Ticked over there.
        bench.edit("[ ] Eggs", "[x] Eggs")
        bench.sync()
        bench.data.removeDoneEntries(except: [])
        bench.sync()
        #expect(bench.line("Eggs") == nil)
        #expect(bench.line("Milk") != nil)
        #expect(bench.data.lists[0].entries.map(\.title) == ["Milk"])
        #expect(bench.data.lists[0].removesDone, "syncing keeps the choice")
    }

    @Test func oneOfTwoWithTheSameNameLeaves() {
        var list = TodoList(name: "Groceries", entries: [ListEntry(title: "Milk", isDone: true), ListEntry(title: "Milk")])
        list.removesDone = true
        var bench = Bench(AppData(lists: [list]))
        bench.sync()
        bench.data.removeDoneEntries(except: [])
        bench.sync()
        #expect(bench.data.lists[0].entries.map(\.isDone) == [false])
        #expect(bench.tasks?.components(separatedBy: "Milk").count == 2)
        #expect(bench.line("Milk")?.contains("[ ]") == true)
    }
}
