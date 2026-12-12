import SwiftUI

struct SessionsView: View {
    @ObservedObject var app: AppModel

    @State private var showSettings = false
    @State private var showNewSession = false
    @State private var selectedSession: SessionInfo?

    var body: some View {
        NavigationView {
            ZStack {
                Ink.bg.ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                    Hairline()
                    statusRail
                    Hairline()

                    if case .offline = app.state, let message = app.lastError {
                        offlineStrip(message)
                    }

                    sessionList
                }

                navigationLink
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showSettings) {
            SettingsView(app: app)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showNewSession) {
            NewSessionView(app: app) { _ in
                showNewSession = false
                Task { await app.refreshSessions() }
            }
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            DotMark(size: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("OTRACKER")
                    .font(Mono.font(16, weight: .medium))
                    .tracking(2.4)
                    .foregroundColor(Ink.heading)
                Eyebrow(text: "Remote for opencode", color: Ink.dim, size: 8)
            }

            Spacer()

            IconButton(
                systemName: "arrow.clockwise",
                label: "Refresh sessions",
                tint: app.isLoading ? Ink.dim : Ink.body
            ) {
                Task { await app.refreshSessions() }
            }

            IconButton(systemName: "plus", label: "New session", tint: Ink.heading) {
                showNewSession = true
            }

            IconButton(systemName: "gearshape", label: "Settings", tint: Ink.body) {
                showSettings = true
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var statusRail: some View {
        HStack(spacing: 8) {
            if app.state == .connecting {
                PulseDot()
            } else {
                StatusDot(color: app.state.color, size: 6)
            }

            Eyebrow(text: app.state.label, color: app.state.color)

            if let version = app.serverInfo?.version {
                Text("· v\(version)")
                    .font(Mono.font(9))
                    .foregroundColor(Ink.dim)
            }

            Spacer()

            Eyebrow(text: "\(app.sessions.count) sessions", color: Ink.dim)
        }
        .padding(.horizontal, 18)
        .frame(height: 34)
    }

    private func offlineStrip(_ message: String) -> some View {
        HStack(spacing: 10) {
            StatusDot(color: Ink.danger, size: 6)
            Text(message)
                .font(Mono.font(10))
                .foregroundColor(Ink.muted)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button("RETRY") {
                Task { await app.reconnect() }
            }
            .buttonStyle(SmallButtonStyle(tint: Ink.heading))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Ink.panel)
    }

    // MARK: - List

    private var sessionList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if app.sessions.isEmpty {
                    emptyState
                } else {
                    ForEach(app.sessions) { session in
                        Button {
                            selectedSession = session
                        } label: {
                            SessionRow(session: session, app: app)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Hairline()
                    }
                }

                Text("The list follows the server live. Tap + to start a session in any directory.")
                    .font(Mono.font(9))
                    .foregroundColor(Ink.dim)
                    .lineSpacing(3)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Ink.bg)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "No sessions", color: Ink.muted)
                .padding(.top, 54)

            Text("Start an agent on your computer, or create a session from here.")
                .font(Sans.font(15))
                .foregroundColor(Ink.body)
                .lineSpacing(4)

            Button("NEW SESSION") {
                showNewSession = true
            }
            .buttonStyle(SmallButtonStyle(tint: Ink.heading))
            .padding(.top, 4)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Navigation

    private var navigationLink: some View {
        NavigationLink(
            destination: Group {
                if let session = selectedSession {
                    SessionView(session: session, app: app)
                }
            },
            isActive: Binding(
                get: { selectedSession != nil },
                set: { isActive in
                    if !isActive {
                        selectedSession = nil
                    }
                }
            )
        ) {
            EmptyView()
        }
        .hidden()
    }
}

struct SessionRow: View {
    let session: SessionInfo
    @ObservedObject var app: AppModel

    private var working: Bool {
        app.isWorking(session)
    }

    private var retry: LiveStatus? {
        app.retryStatus(session)
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(working ? Ink.accent : Color.clear)
                .frame(width: 2)

            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(session.displayTitle)
                        .font(Mono.font(14, weight: .medium))
                        .foregroundColor(Ink.heading)
                        .lineLimit(1)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 6)

                    if let updated = session.updatedAt {
                        Text(shortAgo(updated))
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                    }
                }

                HStack(spacing: 7) {
                    if working {
                        PulseDot()
                        Eyebrow(
                            text: retry.map { "Retry \($0.attempt ?? 0)" } ?? "Working",
                            color: Ink.accent
                        )
                        if let start = app.busyStart(session) {
                            ElapsedText(since: start)
                        }
                    } else {
                        StatusDot(
                            color: session.outcome == "failed" ? Ink.danger : Ink.dim,
                            size: 6
                        )
                        Eyebrow(
                            text: session.outcome ?? "Idle",
                            color: session.outcome == "failed" ? Ink.danger : Ink.muted
                        )
                        Text(session.directoryName)
                            .font(Mono.font(10))
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    if let agent = session.agent, !agent.isEmpty {
                        Text(agent.uppercased())
                            .font(Mono.font(9))
                            .tracking(0.8)
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .padding(.vertical, 14)
        }
        .background(Ink.bg)
        .contentShape(Rectangle())
    }
}
