import Foundation

#if canImport(ActivityKit)
import ActivityKit

@MainActor
enum LiveActivityBridge {
    static func sync(
        sessions: [SessionInfo],
        working: [String: Bool],
        statuses: [String: LiveStatus],
        starts: [String: Date],
        modelNames: [String: String]
    ) {
        if #available(iOS 16.2, *) {
            LiveActivityCoordinator.shared.sync(
                sessions: sessions,
                working: working,
                statuses: statuses,
                starts: starts,
                modelNames: modelNames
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

    private var requesting = false
    private var canStartIdle = true

    func sync(
        sessions: [SessionInfo],
        working: [String: Bool],
        statuses: [String: LiveStatus],
        starts: [String: Date],
        modelNames: [String: String]
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let entries = buildEntries(
            sessions: sessions,
            working: working,
            statuses: statuses,
            starts: starts,
            modelNames: modelNames
        )
        let activities = Activity<OtrackerActivityAttributes>.activities
        let main = activities.first(where: { $0.attributes.id == "main" })

        guard !entries.isEmpty else {
            if let main = main {
                Task { await main.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }

        let state = OtrackerActivityAttributes.ContentState(sessions: entries)

        if let main = main {
            if main.content.state != state {
                let content = ActivityContent(state: state, staleDate: nil)
                Task { await main.update(content) }
            }
            canStartIdle = false
            return
        }

        let hasWorking = entries.contains { $0.endedAt == nil }
        guard canStartIdle || hasWorking, !requesting else { return }

        requesting = true
        defer { requesting = false }
        do {
            _ = try Activity.request(
                attributes: OtrackerActivityAttributes(id: "main"),
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            canStartIdle = false
        } catch {
            // The app may be backgrounded, or Live Activities may be disabled.
        }
    }

    func endAll() {
        for activity in Activity<OtrackerActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private func buildEntries(
        sessions: [SessionInfo],
        working: [String: Bool],
        statuses: [String: LiveStatus],
        starts: [String: Date],
        modelNames: [String: String]
    ) -> [OtrackerLiveSession] {
        let running = sessions.filter { working[$0.id] == true }
        let rest = sessions.filter { working[$0.id] != true }
        let visible = Array((running + rest).prefix(3))

        return visible.map { session in
            let isWorking = working[session.id] == true
            let startedAt = starts[session.id]
                ?? dateFromMillis(session.time?.busy)
                ?? dateFromMillis(session.time?.created)
                ?? Date()

            let status: String
            if isWorking {
                if let live = statuses[session.id], live.type == "retry" {
                    status = "Retry \(live.attempt ?? 0)"
                } else {
                    status = "Working"
                }
            } else {
                switch session.outcome {
                case "failed":
                    status = "Failed"
                case "interrupted":
                    status = "Stopped"
                case "succeeded":
                    status = "Finished"
                default:
                    status = "Idle"
                }
            }

            let endedAt = isWorking
                ? nil
                : dateFromMillis(session.time?.idle ?? session.time?.updated)

            return OtrackerLiveSession(
                id: session.id,
                project: session.directoryName.isEmpty ? "server" : session.directoryName,
                model: modelNames[session.id] ?? session.model?.id ?? "default",
                startedAt: startedAt,
                endedAt: endedAt,
                status: status
            )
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
        starts: [String: Date],
        modelNames: [String: String]
    ) {}

    static func endAll() {}
}
#endif
