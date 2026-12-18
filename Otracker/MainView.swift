import SwiftUI

struct MainView: View {
    @ObservedObject var app: AppModel

    @State private var selectedID: String?
    @State private var pendingSession: SessionInfo?
    @State private var sidebarOpen = false
    @State private var showSettings = false

    private var selectedSession: SessionInfo? {
        guard let id = selectedID else { return nil }
        if let session = app.sessions.first(where: { $0.id == id }) {
            return session
        }
        return pendingSession?.id == id ? pendingSession : nil
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Ink.bg.ignoresSafeArea()

                Group {
                    if let session = selectedSession {
                        SessionView(
                            session: session,
                            app: app,
                            onMenu: openSidebar
                        )
                        .id(session.id)
                    } else {
                        HomeView(
                            app: app,
                            onMenu: openSidebar,
                            onSettings: { showSettings = true },
                            onStarted: { session in
                                pendingSession = session
                                selectedID = session.id
                                closeSidebar()
                            }
                        )
                    }
                }

                if sidebarOpen {
                    Color.black.opacity(0.6)
                        .ignoresSafeArea()
                        .onTapGesture(perform: closeSidebar)
                        .transition(.opacity)

                    SidebarView(
                        app: app,
                        selectedID: $selectedID,
                        isOpen: $sidebarOpen,
                        showSettings: $showSettings
                    )
                    .frame(width: min(330, geometry.size.width * 0.86))
                    .transition(.move(edge: .leading))
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(app: app)
                .preferredColorScheme(.dark)
        }
        .animation(.easeOut(duration: 0.2), value: sidebarOpen)
    }

    private func openSidebar() {
        withAnimation(.easeOut(duration: 0.2)) {
            sidebarOpen = true
        }
    }

    private func closeSidebar() {
        withAnimation(.easeOut(duration: 0.2)) {
            sidebarOpen = false
        }
    }
}

struct HomeView: View {
    @ObservedObject var app: AppModel

    let onMenu: () -> Void
    let onSettings: () -> Void
    let onStarted: (SessionInfo) -> Void

    @State private var text = ""
    @State private var attachments: [PendingAttachment] = []
    @State private var showModelPicker = false
    @State private var showAgentPicker = false
    @State private var showDirectoryPicker = false
    @State private var activeForm: FormInfo?
    @State private var creating = false
    @State private var errorText: String?

    private var directoryValue: String? {
        app.lastDirectory.isEmpty ? nil : app.lastDirectory
    }

    private var runningCount: Int {
        app.sessions.filter { app.isWorking($0) }.count
    }

    private var projectTitle: String {
        let directory = app.lastDirectory
        if directory.isEmpty { return "Server directory" }
        return (directory as NSString).lastPathComponent
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Hairline()
            statusRail
            Hairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DotMark(size: 84)
                        .accessibilityHidden(true)
                        .padding(.top, 42)

                    Eyebrow(text: "New chat", color: Ink.muted)
                        .padding(.top, 26)

                    Text("What are we building?")
                        .font(Mono.font(24, weight: .regular))
                        .foregroundColor(Ink.heading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)

                    Text("Send a prompt to the agent on your computer. Attach a screenshot or a file when it helps.")
                        .font(Sans.font(15))
                        .foregroundColor(Ink.body)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)

                    if app.sessions.isEmpty {
                        Text("Sessions you start will appear in the sidebar.")
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                            .padding(.top, 18)
                    }

                    if !app.pendingForms.isEmpty {
                        pendingQuestions
                            .padding(.top, 24)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let errorText = errorText {
                HStack(alignment: .top, spacing: 8) {
                    Rectangle()
                        .fill(Ink.danger)
                        .frame(width: 2)
                    Text(errorText)
                        .font(Mono.font(10))
                        .foregroundColor(Ink.danger)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    Button {
                        self.errorText = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(Ink.muted)
                            .padding(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Ink.panel)
            }

            Composer(
                text: $text,
                attachments: $attachments,
                modelTitle: app.preferredModel?.name ?? "Server default",
                agentTitle: app.preferredAgentTitle(for: directoryValue),
                projectTitle: projectTitle,
                commands: app.commands,
                isSending: creating,
                onSend: startChat,
                onModel: { showModelPicker = true },
                onAgent: { showAgentPicker = true },
                onProject: { showDirectoryPicker = true },
                onReloadCommands: {
                    Task { await app.loadCommands(directory: directoryValue, force: true) }
                }
            )
        }
        .background(Ink.bg.ignoresSafeArea())
        .sheet(isPresented: $showModelPicker) {
            ModelPicker(
                models: app.models,
                selectedKey: app.preferredModel?.id,
                allowDefault: true,
                onReload: { Task { await app.loadModels() } }
            ) { choice in
                app.setPreferredModel(choice)
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showAgentPicker) {
            AgentPicker(
                agents: app.agents,
                selectedID: app.effectiveAgentID(for: directoryValue),
                allowDefault: true,
                onReload: {
                    Task { await app.loadAgents(directory: directoryValue, force: true) }
                }
            ) { choice in
                app.setPreferredAgent(choice)
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showDirectoryPicker) {
            DirectoryPicker(app: app) { path in
                app.setLastDirectory(path ?? "")
                let directory = app.lastDirectory.isEmpty ? nil : app.lastDirectory
                Task {
                    await app.loadAgents(directory: directory, force: true)
                    await app.loadCommands(directory: directory, force: true)
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(item: $activeForm) { form in
            FormSheet(form: form) { answer in
                try await app.replyForm(sessionID: form.sessionID, formID: form.id, answer: answer)
            }
            .preferredColorScheme(.dark)
        }
        .task {
            if app.models.isEmpty {
                await app.loadModels()
            }
            if app.lastDirectory.isEmpty,
               let client = app.client,
               let location = try? await client.location() {
                app.setLastDirectory(location.directory)
            }
            await app.loadAgents(directory: directoryValue)
            await app.loadCommands(directory: directoryValue)
        }
    }

    private var pendingQuestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(
                text: app.pendingForms.count == 1 ? "Question waiting" : "Questions waiting",
                color: Ink.accent
            )

            ForEach(app.pendingForms) { form in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sessionTitle(for: form.sessionID))
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                        Text(form.title)
                            .font(Mono.font(11, weight: .medium))
                            .foregroundColor(Ink.heading)
                            .lineLimit(2)
                        Text("\(form.fields.filter { $0.hidden != true }.count) fields")
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                    }
                    Spacer(minLength: 6)
                    Button("ANSWER") {
                        activeForm = form
                    }
                    .buttonStyle(SmallButtonStyle(tint: Ink.heading))
                }
                .padding(10)
                .background(Ink.panel)
                .overlay(Rectangle().stroke(Ink.lineStrong, lineWidth: 1))
            }
        }
    }

    private func sessionTitle(for id: String) -> String {
        app.sessions.first(where: { $0.id == id })?.displayTitle ?? "Session"
    }

    private var topBar: some View {
        HStack(spacing: 11) {
            IconButton(systemName: "line.3.horizontal", label: "Sessions", tint: Ink.body) {
                onMenu()
            }

            DotMark(size: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("OTRACKER")
                    .font(Mono.font(15, weight: .medium))
                    .tracking(2.2)
                    .foregroundColor(Ink.heading)
                Eyebrow(text: "New chat", color: Ink.dim, size: 8)
            }

            Spacer()

            IconButton(systemName: "gearshape", label: "Settings", tint: Ink.body) {
                onSettings()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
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

            if runningCount > 0 {
                Eyebrow(text: "\(runningCount) running", color: Ink.accent)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 32)
    }

    private func startChat() {
        guard !creating else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }

        let payload = trimmed.isEmpty ? "See attached." : trimmed
        let directory = app.lastDirectory.isEmpty ? nil : app.lastDirectory
        let uploads = attachments.map { $0.upload }

        creating = true
        errorText = nil

        Task { @MainActor in
            do {
                await app.loadCommands(directory: directory)
                let command = app.parseCommand(trimmed, directory: directory)
                let agent = app.effectiveAgentID(for: directory)
                let session: SessionInfo
                if let command = command {
                    session = try await app.createAndRunCommand(
                        name: command.name,
                        arguments: command.arguments,
                        directory: directory,
                        model: app.preferredModel,
                        agent: agent,
                        attachments: uploads
                    )
                } else {
                    session = try await app.createAndPrompt(
                        text: payload,
                        directory: directory,
                        model: app.preferredModel,
                        agent: agent,
                        attachments: uploads
                    )
                }
                text = ""
                attachments = []
                onStarted(session)
            } catch {
                errorText = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            }
            creating = false
        }
    }
}
