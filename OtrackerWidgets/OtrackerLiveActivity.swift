import ActivityKit
import SwiftUI
import WidgetKit

@main
struct OtrackerWidgets: WidgetBundle {
    var body: some Widget {
        OtrackerLiveActivityWidget()
    }
}

struct OtrackerLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OtrackerActivityAttributes.self) { context in
            OtrackerLockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("OTRACKER")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .tracking(1.4)
                        .foregroundColor(.secondary)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(summary(for: context.state))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.blue)
                }
                DynamicIslandExpandedRegion(.center) {
                    if let first = context.state.sessions.first {
                        Text("\(first.model) · \(first.project)")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let first = context.state.sessions.first {
                        HStack {
                            Text(first.status.uppercased())
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundColor(statusColor(first))
                            Spacer()
                            SessionTime(session: first, size: 13)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "circle.dashed")
                    .foregroundColor(.blue)
            } compactTrailing: {
                Text("\(workingCount(in: context.state))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(.blue)
            } minimal: {
                Image(systemName: "circle.dashed")
                    .foregroundColor(.blue)
            }
        }
    }
}

struct OtrackerLockScreenView: View {
    let context: ActivityViewContext<OtrackerActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Text("OTRACKER")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .tracking(1.4)
                    .foregroundColor(.secondary)
                Text(summary(for: context.state))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .tracking(0.8)
                    .foregroundColor(.blue)
                Spacer()
            }

            ForEach(context.state.sessions) { session in
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.model)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Text(session.project)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 1) {
                        Text(session.status.uppercased())
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .tracking(0.6)
                            .foregroundColor(statusColor(session))
                        SessionTime(session: session, size: 13)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .activityBackgroundTint(Color(red: 0.047, green: 0.047, blue: 0.047))
        .activitySystemActionForegroundColor(.white)
    }
}

struct SessionTime: View {
    let session: OtrackerLiveSession
    let size: CGFloat

    var body: some View {
        if let endedAt = session.endedAt {
            Text(LiveDuration.text(start: session.startedAt, end: endedAt))
                .font(.system(size: size, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(.blue)
        } else {
            Text(timerInterval: session.startedAt...Date.distantFuture, countsDown: false)
                .font(.system(size: size, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(.blue)
        }
    }
}

enum LiveDuration {
    static func text(start: Date, end: Date) -> String {
        let total = max(0, Int(end.timeIntervalSince(start)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

func workingCount(in state: OtrackerActivityAttributes.ContentState) -> Int {
    state.sessions.filter { $0.endedAt == nil }.count
}

func summary(for state: OtrackerActivityAttributes.ContentState) -> String {
    let count = workingCount(in: state)
    return count > 0 ? "\(count) WORKING" : "IDLE"
}

func statusColor(_ session: OtrackerLiveSession) -> Color {
    switch session.status.lowercased() {
    case "failed", "stopped":
        return .red
    case "working", "retry":
        return .blue
    default:
        return .secondary
    }
}
