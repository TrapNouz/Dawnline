import Foundation
import Testing
@testable import DawnlineCore

@Suite struct PackTests {
    private let gym = Pack(name: "Gym morning", about: "Train first.", author: "Sam", symbol: "dumbbell.fill", tint: .green, routines: [
        Pack.Routine(name: "Gym", symbol: "dumbbell.fill", weekdays: [2, 4], start: 390, tasks: [
            RoutineTask(name: "Drink water", symbol: "drop.fill", minutes: 2, kind: .water(bottleML: 750, goal: 3)),
            RoutineTask(name: "Workout", symbol: "dumbbell.fill", minutes: 40, weekdays: [2, 4, 6])
        ]),
        Pack.Routine(name: "Rest day", symbol: "bed.double.fill", tasks: [RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 10)])
    ])
    /// Everything but the ids, which are new each time.
    private func plain(_ pack: Pack) -> [String] {
        [pack.name, pack.about, pack.author, pack.symbol, pack.tint.rawValue] + pack.routines.flatMap { routine in
            ["\(routine.name) \(routine.symbol) \(routine.weekdays.sorted()) \(routine.start ?? -1)"] + routine.tasks.map { "\($0.name) \($0.symbol) \($0.minutes) \($0.kind) \($0.weekdays.sorted())" }
        }
    }
    private func read(_ text: String) throws -> Pack { try Pack(fileData: Data(text.utf8)) }

    @Test func aPackSurvivesItsFile() throws {
        #expect(try plain(Pack(fileData: gym.fileData())) == plain(gym))
    }

    /// Written down once and never to be changed: packs that people already have must keep opening.
    @Test func theFirstFormatKeepsOpening() throws {
        let pack = try read("""
        {"dawnline":1,"name":"Calm","author":"Sam","color":"violet","icon":"leaf.fill","routines":[
          {"name":"Evening","icon":"moon.stars.fill","days":[1,7],"start":1290,"tasks":[
            {"name":"Read","minutes":20,"icon":"book.fill","days":[1,2]},{"name":"Drink water","minutes":1,"water":{"bottle":250,"goal":8}}]}]}
        """)
        #expect(pack.name == "Calm" && pack.author == "Sam" && pack.tint == .violet && pack.symbol == "leaf.fill")
        #expect(pack.routines[0].weekdays == [1, 7] && pack.routines[0].start == 1290)
        #expect(pack.routines[0].tasks.map(\.name) == ["Read", "Drink water"])
        #expect(pack.routines[0].tasks[0].weekdays == [1, 2] && pack.routines[0].tasks[1].weekdays == RoutineTask.everyDay)
        #expect(pack.routines[0].tasks[1].kind == .water(bottleML: 250, goal: 8))
    }

    @Test(arguments: [("", Pack.Problem.notAPack), ("hello", .notAPack), ("{}", .notAPack), ("[]", .notAPack), (#"{"dawnline":"1"}"#, .notAPack), (#"{"dawnline":0,"name":"x","routines":[]}"#, .notAPack),
                      (#"{"dawnline":1,"name":"x"}"#, .notAPack), (#"{"dawnline":2,"something":"else"}"#, .newer), (#"{"dawnline":1,"name":"x","routines":[]}"#, .empty),
                      (#"{"dawnline":1,"name":"x","routines":[{"name":"y","tasks":[{"name":"  ","minutes":3}]}]}"#, .empty)])
    func whatIsNotAPackSaysWhy(text: String, problem: Pack.Problem) {
        #expect(throws: problem) { try read(text) }
    }

    @Test func hugeFilesAreRefused() {
        #expect(throws: Pack.Problem.tooLarge) { try Pack(fileData: Data(count: Pack.maxBytes + 1)) }
        let task = #"{"name":"a","minutes":1}"#
        let tasks = Array(repeating: task, count: Pack.maxTasks + 1).joined(separator: ",")
        #expect(throws: Pack.Problem.tooLarge) { try read(#"{"dawnline":1,"name":"x","routines":[{"name":"y","tasks":[\#(tasks)]}]}"#) }
        let routines = Array(repeating: #"{"name":"y","tasks":[\#(task)]}"#, count: Pack.maxRoutines + 1).joined(separator: ",")
        #expect(throws: Pack.Problem.tooLarge) { try read(#"{"dawnline":1,"name":"x","routines":[\#(routines)]}"#) }
    }

    @Test func strangeValuesAreMadeSafe() throws {
        let long = String(repeating: "x", count: 5000)
        let pack = try read("""
        {"dawnline":1,"name":"\(long)","about":"One\\nTwo\\u202Eevil","color":"nope","icon":"no.such.icon","routines":[
          {"name":"","icon":"nope","days":[0,3,99],"start":99999,"tasks":[
            {"name":"Brush\\n\\tteeth","minutes":-5,"icon":"nope","days":[88]},{"name":"Forever","minutes":999999999},{"name":"Sip","minutes":1,"water":{"bottle":-1,"goal":100000}}]}]}
        """)
        #expect(pack.name.count == 80 && pack.about == "One Twoevil" && pack.tint == .orange)
        #expect(pack.routines[0].name == pack.name && pack.routines[0].weekdays == [3] && pack.routines[0].start == nil)
        let tasks = pack.routines[0].tasks
        #expect(tasks.map(\.name) == ["Brush teeth", "Forever", "Sip"])
        #expect(tasks.map(\.minutes) == [1, 180, 1])
        #expect(tasks[0].weekdays == RoutineTask.everyDay)
        #expect(tasks[2].kind == .water(bottleML: 100, goal: 12))
        let known = Set(IconCatalog.all.map(\.symbol))
        #expect(([pack.symbol, pack.routines[0].symbol] + tasks.map(\.symbol)).allSatisfy(known.contains))
    }

    @Test func otherLanguagesAndEmojiStayWhole() throws {
        let name = "Matin d'été 🏋️‍♀️ 朝 صباح"
        let pack = Pack(name: name, routines: gym.routines)
        #expect(try Pack(fileData: pack.fileData()).name == name)
    }

    @Test(arguments: [("Gym morning", "Gym morning.dawnline"), ("../../etc/passwd", "etc passwd.dawnline"), ("a/b:c", "a b c.dawnline"), ("???", "Pack.dawnline"), ("Été 朝", "Été 朝.dawnline")])
    func fileNamesAreSafe(name: String, file: String) { #expect(Pack(name: name, routines: []).fileName == file) }

    // MARK: Adding

    @Test func newProfilesLeaveEverythingElseAlone() {
        var data = AppData(tasks: [RoutineTask(name: "Mine", symbol: "star.fill", minutes: 3)])
        data.save(RoutineProfile(name: "Gym", weekdays: [2]))
        data.add(gym, routines: [0, 1], to: .newProfiles(withTimes: false))
        #expect(data.allProfiles.map(\.name) == ["Personal", "Gym", "Gym 2", "Rest day"])
        #expect(data.profiles[1].weekdays.isEmpty && data.profiles[1].minutes == nil, "times only when asked for")
        #expect(data.tasks(in: RoutineProfile.mainID).map(\.name) == ["Mine"])
        #expect(data.tasks(in: data.profiles[1].id).map(\.name) == ["Drink water", "Workout"])
        #expect(data.currentProfile == nil, "the profile in use does not change")
    }

    @Test func timesNeverTakeADayFromAnotherProfile() {
        var data = AppData()
        data.save(RoutineProfile(name: "Work", weekdays: [2, 3]))
        data.add(gym, routines: [0], to: .newProfiles(withTimes: true))
        #expect(data.profiles[0].weekdays == [2, 3])
        #expect(data.profiles[1].weekdays == [4] && data.profiles[1].minutes == 390)
    }

    @Test func tasksCanJoinOrReplaceARoutine() {
        var data = AppData(tasks: [RoutineTask(name: "Mine", symbol: "star.fill", minutes: 3)])
        data.add(gym, routines: [1], to: .tasks(of: RoutineProfile.mainID, replacing: false))
        #expect(data.tasks.map(\.name) == ["Mine", "Stretch"])
        data.add(gym, routines: [1], to: .tasks(of: RoutineProfile.mainID, replacing: true))
        #expect(data.tasks.map(\.name) == ["Stretch"] && !data.usesProfiles)
        data.add(gym, routines: [1], to: .tasks(of: RoutineProfile.mainID, replacing: false))
        #expect(Set(data.tasks.map(\.id)).count == 2, "added twice, they are different tasks")
        data.add(gym, routines: [], to: .tasks(of: RoutineProfile.mainID, replacing: true))
        #expect(data.tasks.count == 2, "nothing chosen changes nothing")
    }

    /// Names from a stranger end up in the notes of someone's vault. They must stay names there.
    @Test func strangeNamesDoNoHarmInAVault() {
        let names = ["Read ^abc123", "# Heading", "- [ ] Box", "Nap (5 min)", "%% hidden", "100%%%", "```", "[[Diary]]", "^", "1. First", "---", "Sip (500 ml x 4)"]
        var bench = Bench(AppData(tasks: [RoutineTask(name: "Mine", symbol: "star.fill", minutes: 3)]))
        bench.sync()
        let pack = Pack(name: "Odd", routines: names.prefix(3).map { heading in
            Pack.Routine(name: heading, symbol: "star.fill", tasks: names.map { RoutineTask(name: $0, symbol: "star.fill", minutes: 7) })
        })
        bench.data.add(pack, routines: [0, 1, 2], to: .newProfiles(withTimes: true))
        bench.data.add(pack, routines: [0], to: .tasks(of: RoutineProfile.mainID, replacing: false))
        let before = bench.data
        for _ in 0..<3 { bench.sync() }
        #expect(bench.data.allProfiles.map(\.name) == before.allProfiles.map(\.name))
        for profile in before.allProfiles {
            #expect(bench.data.tasks(in: profile.id).map(\.name) == before.tasks(in: profile.id).map(\.name), "\(profile.name)\n\(bench.routine ?? "")")
            #expect(bench.data.tasks(in: profile.id).map(\.minutes) == before.tasks(in: profile.id).map(\.minutes))
        }
        let note = bench.routine
        bench.sync()
        #expect(bench.routine == note, "the note must settle")
    }

    // MARK: Making

    @Test func aPackHoldsNothingPrivate() throws {
        var task = RoutineTask(name: "Workout", symbol: "dumbbell.fill", minutes: 40)
        task.vaultID = "secret-line"
        var data = AppData(tasks: [task], todos: [TodoItem(title: "Secret to-do")])
        data.setWater(ml: 500, on: .now, calendar: .current)
        data.mainProfile.weekdays = [2]
        data.mainProfile.minutes = 400
        let pack = try #require(data.pack(OwnPack(name: "Strong", profiles: [RoutineProfile.mainID])))
        let text = String(decoding: try pack.fileData(), as: UTF8.self)
        for hidden in ["secret", "Secret", task.id.uuidString, "Personal", "start", "days"] { #expect(!text.contains(hidden), "\(hidden)") }
        #expect(pack.routines.map(\.name) == ["Strong"])
        let timed = try #require(data.pack(OwnPack(name: "Strong", profiles: [RoutineProfile.mainID], includesTimes: true)))
        #expect(timed.routines[0].weekdays == [2] && timed.routines[0].start == 400)
    }

    @Test func itFollowsTheProfilesAsTheyAreNow() {
        var data = AppData(tasks: [RoutineTask(name: "One", symbol: "star.fill", minutes: 3)])
        let work = RoutineProfile(name: "Work", symbol: "briefcase.fill")
        data.save(work)
        data.copyTasks(from: RoutineProfile.mainID, to: work.id)
        let own = OwnPack(name: "Both", profiles: [work.id, RoutineProfile.mainID])
        #expect(data.pack(own)?.routines.map(\.name) == ["Personal", "Work"])
        data.removeProfile(work.id)
        #expect(data.pack(own)?.routines.map(\.name) == ["Both"])
        data.tasks = []
        #expect(data.pack(own) == nil)
    }

    @Test func ownPacksAreSavedAndOldFilesStillOpen() throws {
        var data = AppData()
        var own = OwnPack(name: "Mine", profiles: [RoutineProfile.mainID])
        data.save(own)
        own.name = "Mine too"
        data.save(own)
        #expect(data.packs == [own])
        let bytes = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: bytes) == data)
        var json = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["packs"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json)).packs.isEmpty)
    }
}
