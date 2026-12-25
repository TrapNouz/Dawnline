import ActivityKit
import Foundation

/// What the Dynamic Island and the Lock Screen know about a routine.
struct RunActivity: ActivityAttributes {
    struct Step: Codable, Hashable {
        var name: String
        var symbol: String
        var start: Date
        var end: Date
    }

    struct ContentState: Codable, Hashable {
        /// The current one first, then all that come after it.
        var steps: [Step]
        var done: Int
    }
}
