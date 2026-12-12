import BackgroundTasks
import Foundation
import SwiftUI

enum ConnState: Equatable {
    case connecting
    case online
    case offline(String)

    var label: String {
        switch self {
        case .connecting:
            return "LINKING"
        case .online:
            return "LINKED"
        case .offline(let reason):
            return reason.uppercased()
        }
    }

    var color: Color {
        switch self {
        case .connecting:
            return Ink.muted
        case .online:
            return Ink.accent
        case .offline:
            return Ink.dim
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var serverURL: String
    @Published var isConfigured: Bool
    @Published var state: ConnState
    @Published var sessions: [SessionInfo] = []
    @Published var working: [String: Bool] = [:]
    @Published var statusDetail: [String: LiveStatus] = [:]
    @Published var serverInfo: ServerInfo?
    @Published var isLoading = false
    @Published var lastError: String?
    @Published var notificationsEnabled: Bool
    @Published var activeSessionID: String?
    @Published var permissionPings: [String: Int] = [:]
    @Published var formPings: [String: Int] = [:]
    @Published var models: [ModelInfo] = []
    @Published var preferredModel: ModelChoice?
    @Published var defaultModel: ModelChoice?
    @Published var lastDirectory: String

    var client: APIClient?

    private enum Keys {
        static let serverURL = "otracker.server.url"
        static let secret = "otracker.server.secret"
        static let notifications = "otracker.notifications"
        static let preferredModel = "otracker.preferredModel"
        static let lastDirectory = "otracker.lastDirectory"
    }

    private static let backgroundTaskID = "app.otracker.ios.refresh"

    private var eventTask: Task<Void, Never>?
    private var listTask: Task<Void, Never>?
    private var appActive = true
    private var lastKnownBusy: [String: Bool] = [:]
    private var busySince: [String: Date] = [:]
    private var pendingOutcome: [String: String] = [:]
    private var refreshing = false

    init() {
        let storedURL = UserDefaults.standard.string(forKey: Keys.serverURL) ?? ""
        serverURL = storedURL
        notificationsEnabled = UserDefaults.standard.object(forKey: Keys.notifications) as? Bool ?? true
        lastDirectory = UserDefaults.standard.string(forKey: Keys.lastDirectory) ?? ""
        if let data = UserDefaults.standard.data(forKey: Keys.preferredModel) {
            preferredModel = try? JSONDecoder().decode(ModelChoice.self, from: data)
        }
        isConfigured = false
        state = .offline("Not connected")

        if let secret = Keychain.read(Keys.secret),
           let url = APIClient.normalize(storedURL) {
            client = APIClient(baseURL: url, secret: secret)
            isConfigured = true
            state = .connecting
        }

        #if DEBUG
        if !isConfigured,
           ProcessInfo.processInfo.arguments.contains("-otracker-ui-test"),
           let url = URL(string: "http://127.0.0.1:4096") {
            client = APIClient(baseURL: url, secret: "ui-test")
            isConfigured = true
            state = .offline("Offline")
        }
        #endif

        registerBackgroundTask()

        if isConfigured {
            Task { await self.bootstrap() }
        }
    }

    // MARK: - Connection

    func connect(urlString: String, password rawSecret: String) async throws {
        guard let url = APIClient.normalize(urlString) else {
            throw APIError.invalidURL
        }
        let candidate = rawSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else {
            throw APIError.message("Enter the server password or a pairing code.")
        }

        var secret = candidate
        var info: ServerInfo
        do {
            info = try await APIClient(baseURL: url, secret: candidate).info()
        } catch {
            if let api = error as? APIError, case .unauthorized = api {
                secret = try await APIClient.redeemPairingCode(baseURL: url, code: candidate)
                info = try await APIClient(baseURL: url, secret: secret).info()
            } else {
                throw error
            }
        }

        Keychain.save(secret, key: Keys.secret)
        UserDefaults.standard.set(url.absoluteString, forKey: Keys.serverURL)
        serverURL = url.absoluteString
        client = APIClient(baseURL: url, secret: secret)
        serverInfo = info
        isConfigured = true
        state = .online
        lastError = nil

        startStreams()
        await refreshSessions()
        await loadModels()
        if notificationsEnabled {
            LocalNotify.requestAuthorization()
        }
        scheduleBackgroundRefresh()
    }

    func reconnect() async {
        guard let client = client else { return }
        state = .connecting
        do {
            serverInfo = try await client.info()
            state = .online
            lastError = nil
            startStreams()
            await refreshSessions()
            await loadModels()
        } catch {
            state = .offline("Offline")
            lastError = friendly(error)
        }
    }

    func disconnect() {
        eventTask?.cancel()
        eventTask = nil
        listTask?.cancel()
        listTask = nil
        client = nil
        Keychain.delete(Keys.secret)
        UserDefaults.standard.removeObject(forKey: Keys.serverURL)
        serverURL = ""
        isConfigured = false
        sessions = []
        working = [:]
        statusDetail = [:]
        lastKnownBusy = [:]
        busySince = [:]
        serverInfo = nil
        lastError = nil
        state = .offline("Not connected")
        LiveActivityBridge.endAll()
    }

    private func bootstrap() async {
        guard let client = client else { return }
        do {
            serverInfo = try await client.info()
            state = .online
            startStreams()
            await refreshSessions()
            await loadModels()
        } catch {
            state = .offline("Offline")
            lastError = friendly(error)
        }
    }

    // MARK: - Sessions

    func refreshSessions() async {
        guard let client = client, !refreshing else { return }
        refreshing = true
        isLoading = true
        defer {
            refreshing = false
            isLoading = false
        }

        do {
            let list = try await client.sessions(limit: 60)
            apply(list)
            state = .online
            lastError = nil
        } catch {
            if Task.isCancelled { return }
            if let api = error as? APIError, case .unauthorized = api {
                state = .offline("Password rejected")
            } else {
                state = .offline("Offline")
            }
            lastError = friendly(error)
        }
    }

    private func apply(_ list: [SessionInfo]) {
        sessions = list
        for session in list {
            let busy = session.isBusy
            if busy {
                pendingOutcome[session.id] = nil
                if busySince[session.id] == nil,
                   let started = dateFromMillis(session.time?.busy) {
                    busySince[session.id] = started
                }
            }
            updateWorking(id: session.id, busy: busy, outcomeHint: session.outcome)
        }
        syncLiveActivities()
    }

    func isWorking(_ session: SessionInfo) -> Bool {
        working[session.id] ?? session.isBusy
    }

    func busyStart(_ session: SessionInfo) -> Date? {
        let now = Date()
        let serverStart = dateFromMillis(session.time?.busy).flatMap { $0 <= now ? $0 : nil }
        if let localStart = busySince[session.id] {
            if let serverStart = serverStart {
                return min(localStart, serverStart)
            }
            return localStart
        }
        return serverStart
    }

    func retryStatus(_ session: SessionInfo) -> LiveStatus? {
        guard let status = statusDetail[session.id], status.type == "retry" else { return nil }
        return status
    }

    private func updateWorking(id: String, busy: Bool, outcomeHint: String? = nil) {
        let was = lastKnownBusy[id] ?? false
        lastKnownBusy[id] = busy
        if working[id] != busy {
            working[id] = busy
        }

        if busy {
            if busySince[id] == nil {
                busySince[id] = Date()
            }
            return
        }

        guard was else { return }
        statusDetail[id] = nil
        let session = sessions.first(where: { $0.id == id })
        let title = session?.displayTitle ?? "Session"
        let now = Date()
        let serverStart = dateFromMillis(session?.time?.busy).flatMap { $0 <= now ? $0 : nil }
        let earliest = [busySince[id], serverStart]
            .compactMap { $0 }
            .min()
        let elapsed = earliest.map { elapsedText(since: $0) } ?? ""
        busySince[id] = nil
        let outcome = pendingOutcome.removeValue(forKey: id) ?? outcomeHint

        guard shouldNotify(sessionID: id) else { return }

        let body: String
        switch outcome {
        case "failed":
            body = elapsed.isEmpty ? "Run failed." : "Failed after \(elapsed)."
        case "interrupted":
            body = elapsed.isEmpty ? "Run stopped." : "Stopped after \(elapsed)."
        default:
            body = elapsed.isEmpty ? "Finished." : "Finished in \(elapsed)."
        }
        LocalNotify.post(title: title, body: body)
    }

    private func shouldNotify(sessionID: String) -> Bool {
        guard notificationsEnabled else { return false }
        return activeSessionID != sessionID || !appActive
    }

    func setNotifications(_ enabled: Bool) {
        notificationsEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Keys.notifications)
        if enabled {
            LocalNotify.requestAuthorization()
        }
    }

    // MARK: - Models and new chats

    func loadModels() async {
        guard let client = client else { return }
        do {
            let list = try await client.models()
            models = list.filter { $0.isEnabled }.sorted { left, right in
                let providerOrder = left.providerName.caseInsensitiveCompare(right.providerName)
                if providerOrder == .orderedSame {
                    return left.displayName.caseInsensitiveCompare(right.displayName) == .orderedAscending
                }
                return providerOrder == .orderedAscending
            }
            defaultModel = (try? await client.defaultModel())?.choice
        } catch {
            // Keep an existing list. The picker shows the connection problem.
        }
    }

    func setPreferredModel(_ model: ModelChoice?) {
        preferredModel = model
        if let model = model, let data = try? JSONEncoder().encode(model) {
            UserDefaults.standard.set(data, forKey: Keys.preferredModel)
        } else {
            UserDefaults.standard.removeObject(forKey: Keys.preferredModel)
        }
    }

    func setLastDirectory(_ directory: String) {
        lastDirectory = directory
        UserDefaults.standard.set(directory, forKey: Keys.lastDirectory)
    }

    func modelName(for ref: ModelRef?) -> String {
        guard let id = ref?.id else { return "DEFAULT MODEL" }
        if let info = models.first(where: {
            $0.id == id && (ref?.providerID == nil || $0.providerID == ref?.providerID)
        }) {
            return info.displayName
        }
        return id
    }

    func switchModel(sessionID: String, to model: ModelChoice) async throws {
        guard let client = client else {
            throw APIError.message("Not connected to a server.")
        }
        try await client.switchModel(sessionID: sessionID, to: model)
        if let index = sessions.firstIndex(where: { $0.id == sessionID }) {
            sessions[index].model = ModelRef(
                id: model.modelID,
                providerID: model.providerID,
                variant: model.variant
            )
        }
        await refreshSessions()
    }

    func createAndPrompt(
        text: String,
        directory: String?,
        model: ModelChoice?,
        attachments: [PendingUpload]
    ) async throws -> SessionInfo {
        guard let client = client else {
            throw APIError.message("Not connected to a server.")
        }

        let session = try await client.createSession(
            title: nil,
            directory: directory,
            model: model
        )
        if let directory = directory, !directory.isEmpty {
            setLastDirectory(directory)
        }

        do {
            try await client.prompt(
                sessionID: session.id,
                text: text,
                attachments: attachments
            )
        } catch {
            await refreshSessions()
            throw error
        }

        await refreshSessions()
        return session
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        appActive = phase == .active
        if phase == .active {
            Task { await refreshSessions() }
            if eventTask == nil {
                startStreams()
            }
        } else if phase == .background {
            scheduleBackgroundRefresh()
        }
    }

    // MARK: - Live stream

    private func startStreams() {
        eventTask?.cancel()
        listTask?.cancel()
        guard client != nil else { return }

        eventTask = Task { [weak self] in
            await self?.runEvents()
        }
        listTask = Task { [weak self] in
            await self?.runList()
        }
    }

    private func runEvents() async {
        var backoff: UInt64 = 1

        while !Task.isCancelled {
            guard let client = client else { return }
            do {
                for try await event in client.events() {
                    if Task.isCancelled { return }
                    handle(event)
                    if state != .online {
                        state = .online
                    }
                    backoff = 1
                }
            } catch {
                if Task.isCancelled { return }
                state = .offline("Live link lost")
            }

            if Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: backoff * 1_000_000_000)
            backoff = min(backoff * 2, 15)

            if Task.isCancelled { return }
            if let info = try? await client.info() {
                serverInfo = info
                state = .online
            }
        }
    }

    private func runList() async {
        while !Task.isCancelled {
            if appActive {
                await refreshSessions()
            }
            try? await Task.sleep(nanoseconds: 8_000_000_000)
        }
    }

    private func handle(_ event: ServerEvent) {
        switch event.type {
        case "server.connected":
            state = .online

        case "session.status":
            guard let id = event.sessionID, let raw = event.data?["status"] else { return }
            let type = raw["type"]?.stringValue ?? ""
            statusDetail[id] = LiveStatus(
                type: type,
                attempt: raw["attempt"]?.intValue,
                message: raw["message"]?.stringValue
            )
            let busy = type == "busy" || type == "retry"
            if busy {
                pendingOutcome[id] = nil
                if busySince[id] == nil {
                    busySince[id] = Date()
                }
            }
            updateWorking(id: id, busy: busy)

        case "session.execution.succeeded":
            if let id = event.sessionID {
                pendingOutcome[id] = "succeeded"
                updateWorking(id: id, busy: false)
            }

        case "session.execution.failed":
            if let id = event.sessionID {
                pendingOutcome[id] = "failed"
                updateWorking(id: id, busy: false)
            }

        case "session.execution.interrupted":
            if let id = event.sessionID {
                pendingOutcome[id] = "interrupted"
                updateWorking(id: id, busy: false)
            }

        case "session.idle":
            if let id = event.sessionID {
                updateWorking(id: id, busy: false)
            }

        case "session.renamed":
            guard let id = event.sessionID,
                  let title = event.data?["title"]?.stringValue,
                  let index = sessions.firstIndex(where: { $0.id == id }) else { return }
            sessions[index].title = title

        case "session.created", "session.deleted", "session.archived", "session.unarchived":
            Task { await refreshSessions() }

        case "permission.asked":
            if let id = event.sessionID {
                permissionPings[id, default: 0] += 1
            }
            guard notificationsEnabled else { return }
            let action = event.data?["action"]?.stringValue ?? "Action needed"
            let resources = (event.data?["resources"]?.arrayValue ?? [])
                .compactMap { $0.stringValue }
                .prefix(2)
                .joined(separator: ", ")
            LocalNotify.post(
                title: "Permission needed",
                body: resources.isEmpty ? action : "\(action) · \(resources)"
            )

        case "form.created":
            if let id = event.data?["form"]?["sessionID"]?.stringValue {
                formPings[id, default: 0] += 1
            }
            guard notificationsEnabled else { return }
            LocalNotify.post(
                title: "Question waiting",
                body: "Open the session to answer the form."
            )

        case "form.replied", "form.cancelled":
            if let id = event.sessionID {
                formPings[id, default: 0] += 1
            }

        default:
            break
        }
        syncLiveActivities()
    }

    private func syncLiveActivities() {
        var starts: [String: Date] = [:]
        var modelNames: [String: String] = [:]
        for session in sessions {
            if let started = busyStart(session) {
                starts[session.id] = started
            }
            modelNames[session.id] = modelName(for: session.model)
        }
        LiveActivityBridge.sync(
            sessions: sessions,
            working: working,
            statuses: statusDetail,
            starts: starts,
            modelNames: modelNames
        )
    }

    // MARK: - Background refresh

    private func registerBackgroundTask() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundTaskID,
            using: nil
        ) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                await AppModel.shared.performBackgroundRefresh(refresh)
            }
        }
    }

    func scheduleBackgroundRefresh() {
        guard isConfigured else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func performBackgroundRefresh(_ task: BGAppRefreshTask) async {
        scheduleBackgroundRefresh()

        let work = Task { await refreshSessions() }
        let deadline = Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            work.cancel()
        }
        await work.value
        deadline.cancel()
        task.setTaskCompleted(success: true)
    }

    // MARK: - Helpers

    private func friendly(_ error: Error) -> String {
        if let api = error as? APIError {
            return api.localizedDescription
        }
        return error.localizedDescription
    }
}
