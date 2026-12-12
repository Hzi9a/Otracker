#if canImport(ActivityKit)
import ActivityKit
import Foundation

struct OtrackerLiveSession: Codable, Hashable, Identifiable {
    var id: String
    var project: String
    var model: String
    var startedAt: Date
    var endedAt: Date?
    var status: String
}

@available(iOS 16.1, *)
struct OtrackerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var sessions: [OtrackerLiveSession]
    }

    var id: String
}
#endif
