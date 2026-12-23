import Foundation
import Testing
import DawnlineCore
@testable import Dawnline

/// Works on real folders, made for each test.
@MainActor
@Suite struct VaultFilesTests {
    private struct NoReminders: ReminderSource {
        func hasAccess() async -> Bool { false }
        func askForAccess() async -> Bool { false }
        func lists() async -> [ReminderListInfo] { [] }
        func reminders(hiding lists: Set<String>, known: [String]) async -> [RemoteReminder]? { nil }
        func apply(_ change: ReminderChange) async throws {}
    }

    private let files = FileManager.default

    private func withVault(_ test: @MainActor (URL) async throws -> Void) async throws {
        let home = files.temporaryDirectory.appending(path: UUID().uuidString), vault = home.appending(path: "My notes")
        try files.createDirectory(at: vault.appending(path: ".obsidian"), withIntermediateDirectories: true)
        defer { try? files.removeItem(at: home) }
        try put("My diary.\n- [ ] not for Dawnline\n", in: vault.appending(path: "Diary.md"))
        try await test(vault)
        #expect(try text(vault.appending(path: "Diary.md")) == "My diary.\n- [ ] not for Dawnline\n", "another note was changed")
    }

    private func put(_ text: String, in file: URL) throws {
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func text(_ file: URL) throws -> String { String(decoding: try Data(contentsOf: file), as: UTF8.self) }

    private func model(_ data: AppData = AppData()) -> AppModel { AppModel(data: data, reminders: NoReminders()) }

    @Test func connectsAndSyncsBothWays() async throws {
        try await withVault { vault in
            let tasks = vault.appending(path: "Dawnline/Tasks.md"), routine = vault.appending(path: "Dawnline/Routine.md")
            let model = model(AppData(tasks: [RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5)], todos: [TodoItem(title: "One")]))
            await model.connectVault(vault)
            #expect(model.vaultProblem == nil)
            #expect(model.data.vault?.name == "My notes")
            #expect(try text(tasks).contains("- [ ] One ^dl-"))
            #expect(try text(routine).contains("- Stretch (5 min) ^dl-"))

            try put(try text(tasks).replacingOccurrences(of: "- [ ] One", with: "- [x] One") + "- [ ] Two\n", in: tasks)
            try put(try text(routine) + "- Tea (4 min)\n", in: routine)
            await model.syncVault()
            #expect(model.data.todos.map(\.title) == ["One", "Two"])
            #expect(model.data.todos.first?.isDone == true)
            #expect(model.data.tasks.map(\.name) == ["Stretch", "Tea"])

            let two = try #require(model.data.todos.last)
            model.toggle(two)
            // By itself, a moment after the change.
            try await Task.sleep(for: .seconds(4))
            #expect(try text(tasks).contains("- [x] Two ✅"))

            let written = try files.attributesOfItem(atPath: tasks.path)[.modificationDate] as? Date
            await model.syncVault()
            let after = try files.attributesOfItem(atPath: tasks.path)[.modificationDate] as? Date
            #expect(after == written, "written without a change")
        }
    }

    @Test func followsAMovedFolder() async throws {
        try await withVault { vault in
            let model = model(AppData(todos: [TodoItem(title: "One")]))
            await model.connectVault(vault)
            try files.createDirectory(at: vault.appending(path: "Personal"), withIntermediateDirectories: true)
            try files.moveItem(at: vault.appending(path: "Dawnline"), to: vault.appending(path: "Personal/Dawnline"))
            await model.syncVault()
            #expect(model.data.vault?.path == "Personal/Dawnline")
            #expect(!files.fileExists(atPath: vault.appending(path: "Dawnline").path))
            model.saveTodo(TodoItem(title: "Two"))
            await model.syncVault()
            #expect(try text(vault.appending(path: "Personal/Dawnline/Tasks.md")).contains("Two"))
        }
    }

    @Test func aMissingVaultChangesNothing() async throws {
        try await withVault { vault in
            let model = model(AppData(todos: [TodoItem(title: "One")]))
            await model.connectVault(vault)
            let away = vault.deletingLastPathComponent().appending(path: ".Trash")
            try files.createDirectory(at: away, withIntermediateDirectories: true)
            try files.moveItem(at: vault, to: away.appending(path: "My notes"))
            await model.syncVault()
            #expect(model.vaultProblem == .lost)
            #expect(model.data.todos.count == 1)
            #expect(!files.fileExists(atPath: vault.path), "the vault was made again")

            // Back again: choosing it once more continues without copies.
            try files.moveItem(at: away.appending(path: "My notes"), to: vault)
            await model.connectVault(vault)
            #expect(model.vaultProblem == nil)
            #expect(model.data.todos.count == 1)
        }
    }

    @Test func leavesANoteItCannotReadAlone() async throws {
        try await withVault { vault in
            let tasks = vault.appending(path: "Dawnline/Tasks.md"), strange = Data([0xFF, 0xFE, 0x00, 0xD8, 0x41])
            try files.createDirectory(at: tasks.deletingLastPathComponent(), withIntermediateDirectories: true)
            try strange.write(to: tasks)
            let model = model(AppData(todos: [TodoItem(title: "One")]))
            await model.connectVault(vault)
            #expect(model.vaultProblem == .notText("Tasks.md"))
            #expect(try Data(contentsOf: tasks) == strange)
            #expect(model.data.todos.count == 1)
        }
    }

    @Test func aNoteChangedAfterReadingIsNotOverwritten() async throws {
        try await withVault { vault in
            let tasks = vault.appending(path: "Dawnline/Tasks.md"), access = VaultFiles()
            try put("- [ ] One\n", in: tasks)
            guard case .vault(let link) = try await access.examine(vault, evenIfUnsure: false) else {
                Issue.record("not seen as a vault")
                return
            }
            let read = try await access.read(link)
            try put("- [ ] One, changed in Obsidian\n", in: tasks)
            var new = read.notes
            new.tasks = "- [x] One\n"
            let isWritten = try await access.write(new, replacing: read.notes, in: link)
            #expect(!isWritten)
            #expect(try text(tasks) == "- [ ] One, changed in Obsidian\n")
        }
    }

    @Test func recognisesWhatWasPicked() async throws {
        try await withVault { vault in
            let access = VaultFiles(), home = vault.deletingLastPathComponent()
            // The folder around the only vault.
            guard case .vault(let link) = try await access.examine(home, evenIfUnsure: false) else {
                Issue.record("the vault inside was not found")
                return
            }
            #expect(link.name == "My notes")
            #expect(link.subfolder == "My notes")
            let model = model(AppData(todos: [TodoItem(title: "One")]))
            await model.connectVault(home)
            #expect(try text(vault.appending(path: "Dawnline/Tasks.md")).contains("One"))
            #expect(!files.fileExists(atPath: home.appending(path: "Dawnline").path))

            // Dawnline's own folder.
            guard case .vault(let own) = try await access.examine(vault.appending(path: "Dawnline"), evenIfUnsure: false) else {
                Issue.record("the Dawnline folder was not accepted")
                return
            }
            #expect(own.path.isEmpty)

            let plain = home.appending(path: "Plain")
            try files.createDirectory(at: plain, withIntermediateDirectories: true)
            let unsure = try await access.examine(plain, evenIfUnsure: false)
            #expect(unsure == .unsure)
            try files.createDirectory(at: home.appending(path: "Second/.obsidian"), withIntermediateDirectories: true)
            let several = try await access.examine(home, evenIfUnsure: false)
            #expect(several == .several)
        }
    }
}
