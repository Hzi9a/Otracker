import Foundation

#if canImport(ActivityKit)
import ActivityKit

@MainActor
enum LiveActivityBridge {
    static func sync(
        sessions: [SessionInfo],
        working: [String: Bool],
        statuses: [String: LiveStatus],
        starts: [String: Date]
    ) {
        if #available(iOS 16.2, *) {
            LiveActivityCoordinator.shared.sync(
                sessions: sessions,
                working: working,
                statuses: statuses,
                starts: starts
            )
        }
    }

    static func endAll() {
        if #available(iOS 16.2, *) {
            LiveActivityCoordinator.shared.endAll()
        }
    }
}

@available(iOS 16.2, *)
@MainActor
private final class LiveActivityCoordinator {
    static let shared = LiveActivityCoordinator()

    private var starting: Set<String> = []

    func sync(
        sessions: [SessionInfo],
        working: [String: Bool],
        statuses: [String: LiveStatus],
        starts: [String: Date]
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let busy = sessions.filter { working[$0.id] == true }
        let busyIDs = Set(busy.map { $0.id })

        for activity in Activity<OtrackerActivityAttributes>.activities
        where !busyIDs.contains(activity.attributes.sessionID) {
            var state = activity.content.state
            if let session = sessions.first(where: { $0.id == activity.attributes.sessionID }) {
                switch session.outcome {
                case "failed":
                    state.status = "Failed"
                case "interrupted":
                    state.status = "Stopped"
                default:
                    state.status = "Finished"
                }
            } else {
                state.status = "Finished"
            }
            let content = ActivityContent(state: state, staleDate: nil)
            Task { await activity.end(content, dismissalPolicy: .default) }
        }

        for session in busy.prefix(3) {
            guard let startedAt = starts[session.id] else { continue }
            let live = statuses[session.id]
            let status: String
            if let live = live, live.type == "retry" {
                status = "Retry \(live.attempt ?? 0)"
            } else {
                status = "Working"
            }

            let state = OtrackerActivityAttributes.ContentState(
                title: session.displayTitle,
                status: status,
                detail: live?.message ?? (session.directoryName.isEmpty ? nil : session.directoryName),
                startedAt: startedAt
            )

            if let activity = Activity<OtrackerActivityAttributes>.activities.first(where: {
                $0.attributes.sessionID == session.id
            }) {
                if activity.content.state != state {
                    let content = ActivityContent(state: state, staleDate: nil)
                    Task { await activity.update(content) }
                }
            } else if !starting.contains(session.id) {
                starting.insert(session.id)
                defer { starting.remove(session.id) }
                do {
                    _ = try Activity.request(
                        attributes: OtrackerActivityAttributes(sessionID: session.id),
                        content: ActivityContent(state: state, staleDate: nil),
                        pushType: nil
                    )
                } catch {
                    // Live Activities may be disabled by the user or the app may
                    // not be in the foreground when the run starts.
                }
            }
        }
    }

    func endAll() {
        for activity in Activity<OtrackerActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
#else
@MainActor
enum LiveActivityBridge {
    static func sync(
        sessions: [SessionInfo],
        working: [String: Bool],
        statuses: [String: LiveStatus],
        starts: [String: Date]
    ) {}

    static func endAll() {}
}
#endif
