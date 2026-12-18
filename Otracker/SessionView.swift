import SwiftUI
import UIKit

@MainActor
final class SessionViewModel: ObservableObject {
    let sessionID: String

    @Published var messages: [ChatMessage] = []
    @Published var draft: String = ""
    @Published var attachments: [PendingAttachment] = []
    @Published var sending = false
    @Published var loadingOlder = false
    @Published var initialLoading = true
    @Published var error: String?
    @Published var olderCursor: String?
    @Published var permissions: [PermissionRequest] = []
    @Published var replyingPermissions: Set<String> = []
    @Published var forms: [FormInfo] = []

    private let app: AppModel
    private let session: SessionInfo

    init(session: SessionInfo, app: AppModel) {
        self.session = session
        self.sessionID = session.id
        self.app = app
    }

    var canSend: Bool {
        !sending && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty)
    }

    private var currentSession: SessionInfo {
        app.sessions.first(where: { $0.id == sessionID }) ?? session
    }

    func run() async {
        await refresh()

        while !Task.isCancelled {
            let delay: UInt64 = app.isWorking(currentSession) ? 2 : 12
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            if Task.isCancelled { return }
            await refresh()
        }
    }

    func refresh() async {
        guard let client = app.client else { return }

        do {
            let page = try await client.messages(sessionID: sessionID, limit: 60)
            merge(page.data)
            olderCursor = page.cursor?.next
            if let list = try? await client.permissions(sessionID: sessionID) {
                permissions = list
            }
            if let list = try? await client.forms(sessionID: sessionID) {
                forms = list
            }
            initialLoading = false
            error = nil
        } catch let thrown {
            initialLoading = false
            error = friendly(thrown)
        }
    }

    func loadOlder() async {
        guard let client = app.client, let cursor = olderCursor, !loadingOlder else { return }
        loadingOlder = true
        defer { loadingOlder = false }

        do {
            let page = try await client.messages(sessionID: sessionID, limit: 60, cursor: cursor)
            merge(page.data)
            olderCursor = page.cursor?.next
        } catch let thrown {
            error = friendly(thrown)
        }
    }

    func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!text.isEmpty || !attachments.isEmpty), !sending, let client = app.client else { return }

        let directory = currentSession.directory.isEmpty ? nil : currentSession.directory
        await app.loadCommands(directory: directory)
        let command = app.parseCommand(text, directory: directory)
        let payload = text.isEmpty ? "See attached." : text
        let pending = attachments
        let uploads = pending.map { $0.upload }

        draft = ""
        attachments = []
        sending = true
        do {
            if let command = command {
                try await client.command(
                    sessionID: sessionID,
                    name: command.name,
                    arguments: command.arguments,
                    attachments: uploads
                )
            } else {
                try await client.prompt(sessionID: sessionID, text: payload, attachments: uploads)
            }
            try? await Task.sleep(nanoseconds: 700_000_000)
            await refresh()
            await app.refreshSessions()
        } catch let thrown {
            draft = text
            attachments = pending
            error = friendly(thrown)
        }
        sending = false
    }

    func interrupt() async {
        guard let client = app.client else { return }
        do {
            try await client.interrupt(sessionID: sessionID)
            await refresh()
            await app.refreshSessions()
        } catch let thrown {
            error = friendly(thrown)
        }
    }

    func reply(to permission: PermissionRequest, decision: String) async {
        guard !replyingPermissions.contains(permission.id), let client = app.client else { return }
        replyingPermissions.insert(permission.id)
        defer { replyingPermissions.remove(permission.id) }

        do {
            try await client.replyPermission(
                sessionID: sessionID,
                requestID: permission.id,
                decision: decision
            )
            permissions.removeAll { $0.id == permission.id }
            await refresh()
            await app.refreshSessions()
        } catch let thrown {
            error = friendly(thrown)
        }
    }

    func submit(form: FormInfo, answer: [String: Any]) async throws {
        try await app.replyForm(sessionID: sessionID, formID: form.id, answer: answer)
        forms.removeAll { $0.id == form.id }
        await refresh()
    }

    func clearError() {
        error = nil
    }

    func setError(_ message: String) {
        error = message
    }

    private func merge(_ page: [ChatMessage]) {
        var byID: [String: ChatMessage] = [:]
        for message in messages {
            byID[message.id] = message
        }
        for message in page {
            byID[message.id] = message
        }
        messages = byID.values.sorted {
            ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
        }
    }

    private func friendly(_ error: Error) -> String {
        if let api = error as? APIError {
            return api.localizedDescription
        }
        return error.localizedDescription
    }
}

struct SessionView: View {
    let session: SessionInfo
    @ObservedObject var app: AppModel
    let onMenu: () -> Void

    @StateObject private var vm: SessionViewModel
    @State private var showChanges = false
    @State private var showPreview = false
    @State private var showModelPicker = false
    @State private var showAgentPicker = false
    @State private var activeForm: FormInfo?

    private let bottomAnchor = "otracker.bottom"

    init(session: SessionInfo, app: AppModel, onMenu: @escaping () -> Void) {
        self.session = session
        self.app = app
        self.onMenu = onMenu
        _vm = StateObject(wrappedValue: SessionViewModel(session: session, app: app))
    }

    private var current: SessionInfo {
        app.sessions.first(where: { $0.id == session.id }) ?? session
    }

    private var working: Bool {
        app.isWorking(current)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Hairline()

            if let retry = app.retryStatus(current) {
                retryStrip(retry)
            }

            transcript

            if !vm.permissions.isEmpty {
                permissionStack
            }

            if !vm.forms.isEmpty {
                formStack
            }

            if let error = vm.error {
                errorStrip(error)
            }

            Hairline()

            if working {
                workingStrip
            }

            Composer(
                text: $vm.draft,
                attachments: $vm.attachments,
                modelTitle: app.modelName(for: current.model),
                agentTitle: app.agentName(for: current.agent),
                projectTitle: nil,
                commands: app.commands,
                isSending: vm.sending,
                onSend: { Task { await vm.send() } },
                onModel: { showModelPicker = true },
                onAgent: { showAgentPicker = true }
            )
        }
        .background(Ink.bg.ignoresSafeArea())
        .onAppear {
            app.activeSessionID = session.id
        }
        .onDisappear {
            if app.activeSessionID == session.id {
                app.activeSessionID = nil
            }
        }
        .onChange(of: app.permissionPings[session.id] ?? 0) { _ in
            Task { await vm.refresh() }
        }
        .onChange(of: app.formPings[session.id] ?? 0) { _ in
            Task { await vm.refresh() }
        }
        .sheet(item: $activeForm) { form in
            FormSheet(form: form) { answer in
                try await vm.submit(form: form, answer: answer)
            }
            .preferredColorScheme(.dark)
        }
        .task {
            let directory = current.directory.isEmpty ? nil : current.directory
            await app.loadAgents(directory: directory)
            await app.loadCommands(directory: directory)
            await vm.run()
        }
        .sheet(isPresented: $showChanges) {
            ChangesView(session: current, client: app.client)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showPreview) {
            PreviewView(session: current, app: app)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showModelPicker) {
            ModelPicker(
                models: app.models,
                selectedKey: modelKey,
                allowDefault: false,
                onReload: { Task { await app.loadModels() } }
            ) { choice in
                guard let choice = choice else { return }
                Task { @MainActor in
                    do {
                        try await app.switchModel(sessionID: current.id, to: choice)
                    } catch {
                        vm.setError((error as? APIError)?.localizedDescription ?? error.localizedDescription)
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showAgentPicker) {
            AgentPicker(
                agents: app.agents,
                selectedID: current.agent,
                allowDefault: false,
                onReload: {
                    Task {
                        let directory = current.directory.isEmpty ? nil : current.directory
                        await app.loadAgents(directory: directory, force: true)
                    }
                }
            ) { choice in
                guard let choice = choice else { return }
                Task { @MainActor in
                    do {
                        try await app.switchAgent(sessionID: current.id, to: choice)
                    } catch {
                        vm.setError((error as? APIError)?.localizedDescription ?? error.localizedDescription)
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private var modelKey: String? {
        guard let model = current.model, let id = model.id else { return nil }
        return "\(model.providerID ?? "")/\(id)"
    }

    // MARK: - Header

    private var topBar: some View {
        HStack(spacing: 6) {
            IconButton(systemName: "line.3.horizontal", label: "Sessions", tint: Ink.body, size: 36) {
                onMenu()
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(current.displayTitle)
                    .font(Mono.font(14, weight: .medium))
                    .foregroundColor(Ink.heading)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    StatusDot(color: working ? Ink.accent : Ink.dim, size: 5)
                    Eyebrow(
                        text: working ? "Working" : "Idle",
                        color: working ? Ink.accent : Ink.muted,
                        size: 8
                    )
                    Text("·")
                        .font(Mono.font(8))
                        .foregroundColor(Ink.dim)
                    Text(current.directoryName)
                        .font(Mono.font(9))
                        .foregroundColor(Ink.dim)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            IconButton(systemName: "doc.text", label: "Changes", tint: Ink.body) {
                showChanges = true
            }

            IconButton(systemName: "globe", label: "UI preview", tint: Ink.body) {
                showPreview = true
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }

    private func retryStrip(_ status: LiveStatus) -> some View {
        HStack(spacing: 8) {
            PulseDot()
            Eyebrow(text: "Retry \(status.attempt ?? 0)", color: Ink.accent)
            Text(status.message ?? "Provider retry")
                .font(Mono.font(9))
                .foregroundColor(Ink.muted)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 32)
        .background(Ink.panel)
    }

    // MARK: - Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if vm.olderCursor != nil {
                        loadEarlier
                    }

                    if vm.initialLoading && vm.messages.isEmpty {
                        HStack {
                            Spacer()
                            VStack(spacing: 10) {
                                LoadingBar()
                                    .frame(width: 100)
                                Eyebrow(text: "Loading transcript", color: Ink.dim)
                            }
                            Spacer()
                        }
                        .padding(.top, 64)
                    } else if vm.messages.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Eyebrow(text: "No messages", color: Ink.muted)
                            Text("Send the first prompt below.")
                                .font(Sans.font(14))
                                .foregroundColor(Ink.body)
                        }
                        .padding(.top, 64)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ForEach(vm.messages) { message in
                            MessageRow(message: message)
                        }
                    }

                    Color.clear
                        .frame(height: 1)
                        .id(bottomAnchor)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            .onChange(of: vm.messages.count) { _ in
                guard !vm.loadingOlder else { return }
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo(bottomAnchor, anchor: .bottom)
                }
            }
        }
    }

    private var loadEarlier: some View {
        Button {
            Task { await vm.loadOlder() }
        } label: {
            HStack(spacing: 10) {
                Hairline()
                Eyebrow(text: vm.loadingOlder ? "Loading" : "Load earlier", color: Ink.dim)
                Hairline()
            }
            .padding(.vertical, 12)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(vm.loadingOlder)
    }

    // MARK: - Forms

    private var formStack: some View {
        VStack(spacing: 6) {
            ForEach(vm.forms) { form in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(text: "Question", color: Ink.accent)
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
                .background(Ink.bg)
                .overlay(Rectangle().stroke(Ink.lineStrong, lineWidth: 1))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Ink.panel)
    }

    // MARK: - Permissions

    private var permissionStack: some View {
        VStack(spacing: 6) {
            ForEach(vm.permissions) { permission in
                permissionCard(permission)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Ink.panel)
    }

    private func permissionCard(_ permission: PermissionRequest) -> some View {
        let busy = vm.replyingPermissions.contains(permission.id)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Eyebrow(text: "Permission needed", color: Ink.accent)
                Spacer()
                if busy {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Ink.accent))
                        .scaleEffect(0.7)
                }
            }

            Text(permission.action)
                .font(Mono.font(11, weight: .medium))
                .foregroundColor(Ink.heading)
                .lineLimit(2)

            if !permission.resources.isEmpty {
                Text(permission.resources.joined(separator: " · "))
                    .font(Mono.font(9))
                    .foregroundColor(Ink.muted)
                    .lineLimit(3)
            }

            if let message = permission.message, !message.isEmpty {
                Text(message)
                    .font(Sans.font(12))
                    .foregroundColor(Ink.body)
                    .lineSpacing(2)
                    .lineLimit(3)
            }

            HStack(spacing: 6) {
                Button("ALLOW ONCE") {
                    Task { await vm.reply(to: permission, decision: "once") }
                }
                .buttonStyle(SmallButtonStyle(tint: Ink.heading))

                Button("ALWAYS") {
                    Task { await vm.reply(to: permission, decision: "always") }
                }
                .buttonStyle(SmallButtonStyle(tint: Ink.accent))

                Button("REJECT") {
                    Task { await vm.reply(to: permission, decision: "reject") }
                }
                .buttonStyle(SmallButtonStyle(tint: Ink.danger))

                Spacer(minLength: 0)
            }
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
        }
        .padding(10)
        .background(Ink.bg)
        .overlay(Rectangle().stroke(Ink.accent.opacity(0.55), lineWidth: 1))
    }

    // MARK: - Footer

    private func errorStrip(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            StatusDot(color: Ink.danger, size: 6)
                .padding(.top, 5)
            Text(message)
                .font(Mono.font(10))
                .foregroundColor(Ink.danger)
                .lineLimit(3)
            Spacer(minLength: 6)
            Button {
                vm.clearError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Ink.muted)
                    .padding(6)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Ink.panel)
    }

    private var workingStrip: some View {
        HStack(spacing: 8) {
            PulseDot()
            Eyebrow(text: "Working", color: Ink.accent)
            if let started = app.busyStart(current) {
                Text("·")
                    .font(Mono.font(9))
                    .foregroundColor(Ink.dim)
                Eyebrow(text: "Elapsed", color: Ink.dim, size: 8)
                ElapsedText(since: started)
            }
            Spacer()
            Button("STOP") {
                Task { await vm.interrupt() }
            }
            .buttonStyle(SmallButtonStyle(tint: Ink.danger))
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(Ink.panel)
    }

}

// MARK: - Messages

struct MessageRow: View {
    let message: ChatMessage

    @ViewBuilder
    var body: some View {
        switch message.type {
        case "user":
            userRow
        case "assistant":
            assistantRow
        case "shell":
            shellRow
        case "idle":
            idleRow
        case "system", "synthetic", "skill":
            noteRow
        default:
            EmptyView()
        }
    }

    private var userRow: some View {
        HStack {
            Spacer(minLength: 36)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Eyebrow(text: "You", color: Ink.dim)
                    if let created = message.createdAt {
                        Text(clockTime(created))
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                    }
                }
                Text(message.text ?? "")
                    .font(Sans.font(15))
                    .foregroundColor(Ink.heading)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if let files = message.files, !files.isEmpty {
                    attachedFiles(files)
                }
            }
            .padding(12)
            .background(Ink.raised)
        }
        .padding(.vertical, 8)
    }

    private var assistantRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Eyebrow(text: message.agent ?? "Assistant", color: Ink.muted)
                if let model = message.model?.id, !model.isEmpty {
                    Text(model)
                        .font(Mono.font(9))
                        .foregroundColor(Ink.dim)
                        .lineLimit(1)
                }
                Spacer()
                if let created = message.createdAt {
                    Text(clockTime(created))
                        .font(Mono.font(9))
                        .foregroundColor(Ink.dim)
                }
            }

            ForEach(Array((message.content ?? []).enumerated()), id: \.offset) { item in
                partView(item.element)
            }

            if let error = message.errorText {
                errorBlock(error)
            }
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func partView(_ part: ChatPart) -> some View {
        if part.type == "text", let text = part.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            MarkdownView(text: text)
        } else if part.type == "tool" {
            ToolRow(part: part)
        }
    }

    private func attachedFiles(_ files: [MessageFile]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(files.enumerated()), id: \.offset) { item in
                    if let encoded = item.element.data,
                       let data = Data(base64Encoded: encoded),
                       let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 92, height: 92)
                            .clipped()
                            .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
                    } else {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Ink.muted)
                            Text(item.element.name ?? "attachment")
                                .font(Mono.font(9))
                                .foregroundColor(Ink.body)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
                    }
                }
            }
        }
    }

    private var shellRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Eyebrow(text: "Shell", color: Ink.dim)
                Text((message.status ?? "running").uppercased())
                    .font(Mono.font(9))
                    .foregroundColor(message.status == "exited" ? Ink.muted : Ink.accent)
            }

            Text("$ \(message.command ?? "")")
                .font(Mono.font(10))
                .foregroundColor(Ink.strong)
                .lineLimit(2)

            if let output = message.output?.output, !output.isEmpty {
                Text(preview(output))
                    .font(Mono.font(9))
                    .foregroundColor(Ink.muted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.panel)
        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
        .padding(.vertical, 6)
    }

    private var idleRow: some View {
        HStack(spacing: 10) {
            Hairline()
            Eyebrow(
                text: outcomeLabel,
                color: message.outcome == "failed" ? Ink.danger : Ink.dim
            )
            Hairline()
        }
        .padding(.vertical, 16)
    }

    private var noteRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(text: message.type, color: Ink.dim)
            Text(message.text ?? "")
                .font(Mono.font(10))
                .foregroundColor(Ink.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private func errorBlock(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Rectangle()
                .fill(Ink.danger)
                .frame(width: 2)
            Text(text)
                .font(Mono.font(10))
                .foregroundColor(Ink.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Ink.panel)
    }

    private var outcomeLabel: String {
        switch message.outcome {
        case "succeeded":
            return "Finished"
        case "failed":
            return "Failed"
        case "interrupted":
            return "Stopped"
        default:
            return "Idle"
        }
    }

    private func preview(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines).prefix(12)
        var joined = lines.joined(separator: "\n")
        if joined.count > 1200 {
            joined = String(joined.prefix(1200)) + "\n…"
        }
        return joined
    }
}

struct ToolRow: View {
    let part: ChatPart

    private var tint: Color {
        switch part.toolStatus {
        case "running", "streaming":
            return Ink.accent
        case "error", "failed":
            return Ink.danger
        default:
            return Ink.lineStrong
        }
    }

    private var summary: String? {
        guard let value = part.toolSummary else { return nil }
        let firstLine = value.components(separatedBy: .newlines).first ?? value
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Rectangle()
                .fill(tint)
                .frame(width: 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text((part.name ?? "tool").uppercased())
                        .font(Mono.font(10, weight: .medium))
                        .tracking(1.0)
                        .foregroundColor(Ink.strong)
                    Text(part.toolStatus.uppercased())
                        .font(Mono.font(8))
                        .tracking(0.8)
                        .foregroundColor(tint)
                }

                if let summary = summary {
                    Text(summary)
                        .font(Mono.font(10))
                        .foregroundColor(Ink.muted)
                        .lineLimit(2)
                }
            }
            .padding(.vertical, 2)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}
