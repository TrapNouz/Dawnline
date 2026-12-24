import Foundation

/// A ready-made routine. Nothing is added until the person chooses one.
public struct RoutinePreset: Identifiable, Hashable, Sendable {
    public struct Step: Hashable, Sendable {
        public let name: String
        public let minutes: Int
        public var isWater = false
    }

    public let id: String
    public let name: String
    public let summary: String
    public let symbol: String
    public let weekdays: Set<Int>
    public let steps: [Step]

    public var minutes: Int { steps.reduce(0) { $0 + $1.minutes } }

    /// New tasks each time, so a preset can be added more than once.
    public func makeTasks() -> [RoutineTask] {
        steps.map { step in
            RoutineTask(name: step.name, symbol: IconCatalog.match(step.name) ?? symbol, minutes: step.minutes,
                        kind: step.isWater ? .water(bottleML: 500, goal: 4) : .timed, weekdays: weekdays)
        }
    }

    private static let workdays = Set(2...6)

    public static let all: [RoutinePreset] = [
        RoutinePreset(id: "quick", name: "Quick start", summary: "Up and out in ten minutes", symbol: "bolt.fill", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Drink water", minutes: 1, isWater: true), Step(name: "Wash face", minutes: 2),
            Step(name: "Brush teeth", minutes: 2), Step(name: "Get dressed", minutes: 5)
        ]),
        RoutinePreset(id: "full", name: "Full morning", summary: "A calm, complete start", symbol: "sun.horizon.fill", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Drink water", minutes: 2, isWater: true), Step(name: "Stretch", minutes: 5), Step(name: "Shower", minutes: 10),
            Step(name: "Get dressed", minutes: 5), Step(name: "Breakfast", minutes: 12)
        ]),
        RoutinePreset(id: "gym", name: "Gym morning", summary: "Train first, then the day", symbol: "dumbbell.fill", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Drink water", minutes: 2, isWater: true), Step(name: "Eat a snack", minutes: 5), Step(name: "Pack gym bag", minutes: 4),
            Step(name: "Warm up", minutes: 8), Step(name: "Workout", minutes: 40), Step(name: "Shower", minutes: 10), Step(name: "Breakfast", minutes: 15)
        ]),
        RoutinePreset(id: "work", name: "Work day", summary: "Ready before you leave", symbol: "briefcase.fill", weekdays: workdays, steps: [
            Step(name: "Drink water", minutes: 2, isWater: true), Step(name: "Shower", minutes: 10), Step(name: "Get dressed", minutes: 6),
            Step(name: "Coffee", minutes: 8), Step(name: "Check calendar", minutes: 3), Step(name: "Leave for work", minutes: 5)
        ]),
        RoutinePreset(id: "school", name: "School day", summary: "Nothing left behind", symbol: "backpack.fill", weekdays: workdays, steps: [
            Step(name: "Make the bed", minutes: 2), Step(name: "Wash face", minutes: 3), Step(name: "Brush teeth", minutes: 3),
            Step(name: "Get dressed", minutes: 6), Step(name: "Breakfast", minutes: 12), Step(name: "Pack backpack", minutes: 4)
        ]),
        RoutinePreset(id: "calm", name: "Calm morning", summary: "Slow down before you speed up", symbol: "figure.mind.and.body", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Make tea", minutes: 5), Step(name: "Meditate", minutes: 10), Step(name: "Stretch", minutes: 8),
            Step(name: "Write in my journal", minutes: 8), Step(name: "Read a book", minutes: 15)
        ]),
        RoutinePreset(id: "study", name: "Study session", summary: "Two focused rounds with a break", symbol: "graduationcap.fill", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Tidy the desk", minutes: 3), Step(name: "Review notes", minutes: 7), Step(name: "Study", minutes: 25),
            Step(name: "Take a break", minutes: 5), Step(name: "Study", minutes: 25)
        ]),
        RoutinePreset(id: "home", name: "Tidy home", summary: "A quick reset of the house", symbol: "house.fill", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Make the bed", minutes: 2), Step(name: "Wash the dishes", minutes: 10), Step(name: "Start the laundry", minutes: 5),
            Step(name: "Vacuum", minutes: 12), Step(name: "Take out the trash", minutes: 3)
        ]),
        RoutinePreset(id: "weekend", name: "Slow weekend", summary: "Time for what you like", symbol: "sun.max.fill", weekdays: [1, 7], steps: [
            Step(name: "Coffee", minutes: 15), Step(name: "Cook breakfast", minutes: 25), Step(name: "Go for a walk", minutes: 30),
            Step(name: "Call family", minutes: 15), Step(name: "Buy groceries", minutes: 40)
        ]),
        RoutinePreset(id: "evening", name: "Wind down", summary: "For the end of the day", symbol: "moon.stars.fill", weekdays: RoutineTask.everyDay, steps: [
            Step(name: "Tidy up", minutes: 8), Step(name: "Choose clothes for tomorrow", minutes: 4), Step(name: "Skincare", minutes: 6),
            Step(name: "Brush teeth", minutes: 3), Step(name: "Read a book", minutes: 20), Step(name: "Go to sleep", minutes: 5)
        ])
    ]
}

extension AppData {
    public mutating func add(_ preset: RoutinePreset, replacing: Bool, to profile: UUID = RoutineProfile.mainID) {
        let id = profile == RoutineProfile.mainID ? nil : profile
        if replacing { tasks.removeAll { $0.profileID == id } }
        let cooldown = cooldownForNewTask(in: profile)
        tasks += preset.makeTasks().map { task in
            var task = task
            task.profileID = id
            task.cooldown = cooldown
            return task
        }
    }
}
