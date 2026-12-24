import Foundation
import Testing
import UniformTypeIdentifiers
import DawnlineCore
@testable import Dawnline

@Suite struct PackFileTests {
    private let pack = Pack(name: "Été / 朝", routines: [Pack.Routine(name: "One", symbol: "star.fill", tasks: [RoutineTask(name: "Read", symbol: "book.fill", minutes: 5)])])

    /// Without this, tapping a pack in Messages or Files would not open Dawnline.
    @Test func iOSKnowsThatPacksAreOurs() throws {
        #expect(UTType(filenameExtension: Pack.fileExtension) == .dawnlinePack)
        #expect(UTType.dawnlinePack.preferredFilenameExtension == Pack.fileExtension)
        let types = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]])
        #expect(types.first?["LSItemContentTypes"] as? [String] == [UTType.dawnlinePack.identifier])
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") != nil, "links from Calendar have to keep working")
    }

    @Test func aSentPackCanBeOpened() async throws {
        let file = try PackFile(pack: pack).write()
        #expect(file.lastPathComponent == "Été 朝.dawnline")
        let opened = try await PackFile.read(file).get()
        #expect(opened.name == pack.name && opened.routines[0].tasks.map(\.name) == ["Read"])
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)), "someone's own file is never removed")
    }

    @Test func badFilesSayWhy() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "A.dawnline")
        #expect(await PackFile.read(file) == .failure(.unreadable))
        try Data("hello".utf8).write(to: file)
        #expect(await PackFile.read(file) == .failure(.notAPack))
        try Data(count: Pack.maxBytes + 1).write(to: file)
        #expect(await PackFile.read(file) == .failure(.tooLarge))
        #expect(await PackFile.read(folder) == .failure(.unreadable))
    }

    @Test func theCopyFromAnotherAppIsCleanedUp() async throws {
        let inbox = URL.documentsDirectory.appending(path: "Inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let file = inbox.appending(path: "A b.dawnline")
        try pack.fileData().write(to: file)
        #expect(try await PackFile.read(file).get().name == pack.name)
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }
}

@MainActor @Suite struct OpenPageTests {
    private func model() -> AppModel { AppModel(data: AppData(), reminders: SampleReminders(), events: SampleEvents()) }
    private let pack = AppModel.Sheet.pack(OpenedPack(result: .success(Pack(name: "Gym", routines: []))))

    /// Settings closes to make room for a pack. When iOS says so late, the pack is already there.
    @Test func aLatePageDoesNotCloseThePack() {
        let model = model()
        model.sheet = pack
        model.sheetClosed(growing: true, reduceMotion: false)
        #expect(model.sheet != nil)
        #expect(model.sheet(growing: true, reduceMotion: false) == nil)
        model.sheetClosed(growing: false, reduceMotion: false)
        #expect(model.sheet == nil)
    }

    @Test func aPageThatIsPulledDownCloses() {
        let model = model()
        model.sheet = .settings
        model.sheetClosed(growing: true, reduceMotion: false)
        #expect(model.sheet == nil)
        // With Reduce Motion everything is a sheet.
        model.sheet = .settings
        model.sheetClosed(growing: false, reduceMotion: true)
        #expect(model.sheet == nil)
    }
}
