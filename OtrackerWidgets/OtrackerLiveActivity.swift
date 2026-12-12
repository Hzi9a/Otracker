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
                    Text(context.state.status.uppercased())
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.blue)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.detail ?? "OpenCode")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Spacer()
                        LiveTimer(startedAt: context.state.startedAt, size: 13)
                    }
                }
            } compactLeading: {
                Image(systemName: "circle.dashed")
                    .foregroundColor(.blue)
            } compactTrailing: {
                LiveTimer(startedAt: context.state.startedAt, size: 11)
                    .frame(width: 48)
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
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text("OTRACKER")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .tracking(1.4)
                        .foregroundColor(.secondary)
                    Text(context.state.status.uppercased())
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .tracking(0.8)
                        .foregroundColor(.blue)
                }

                Text(context.state.title)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                if let detail = context.state.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            LiveTimer(startedAt: context.state.startedAt, size: 22)
        }
        .padding(14)
        .activityBackgroundTint(Color(red: 0.047, green: 0.047, blue: 0.047))
        .activitySystemActionForegroundColor(.white)
    }
}

struct LiveTimer: View {
    let startedAt: Date
    let size: CGFloat

    var body: some View {
        Text(timerInterval: startedAt...Date.distantFuture, countsDown: false)
            .font(.system(size: size, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundColor(.blue)
    }
}
