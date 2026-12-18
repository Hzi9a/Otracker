import Foundation

enum APIError: LocalizedError {
    case unauthorized
    case message(String)
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "The server rejected the password."
        case .message(let text):
            return text
        case .invalidURL:
            return "That does not look like a server address."
        }
    }
}

private struct InterruptResult: Decodable {
    let interrupted: Bool
}

struct APIClient {
    let baseURL: URL
    let secret: String
    private let session: URLSession

    init(baseURL: URL, secret: String) {
        self.baseURL = baseURL
        self.secret = secret

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 45
        configuration.timeoutIntervalForResource = 60 * 60 * 24
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: configuration)
    }

    // MARK: - Addresses

    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") {
            text = "http://" + text
        }
        guard var components = URLComponents(string: text) else { return nil }
        if components.scheme == nil { components.scheme = "http" }
        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return nil
        }
        guard components.host?.isEmpty == false else { return nil }
        if components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }
        return components.url
    }

    static func join(base: URL, path: String) -> URL? {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + path
        return components.url
    }

    private func url(path: String, query: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + path
        if !query.isEmpty {
            components.queryItems = query
        }
        return components.url ?? baseURL
    }

    private func request(
        _ path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        json: [String: Any]? = nil,
        timeout: TimeInterval? = nil
    ) -> URLRequest {
        var request = URLRequest(url: url(path: path, query: query))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Otracker/1.0", forHTTPHeaderField: "User-Agent")
        let credentials = Data("opencode:\(secret)".utf8).base64EncodedString()
        request.setValue("Basic \(credentials)", forHTTPHeaderField: "Authorization")
        if let json = json {
            request.httpBody = try? JSONSerialization.data(withJSONObject: json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let timeout = timeout {
            request.timeoutInterval = timeout
        }
        return request
    }

    private static func errorMessage(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return errorMessage(from: object)
    }

    private static func errorMessage(from object: Any) -> String? {
        if let text = object as? String, !text.isEmpty { return text }
        guard let dictionary = object as? [String: Any] else { return nil }
        if let message = dictionary["message"] as? String, !message.isEmpty {
            return message
        }
        if let message = dictionary["error"] as? String, !message.isEmpty {
            return message
        }
        if let nested = dictionary["error"] {
            return errorMessage(from: nested)
        }
        if let nested = dictionary["data"] {
            return errorMessage(from: nested)
        }
        return nil
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.message(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.message("The server did not send an HTTP response.")
        }
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            let detail = Self.errorMessage(from: data) ?? "Server returned \(http.statusCode)."
            throw APIError.message(detail)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.message("Unexpected response from the server.")
        }
    }

    private func sendNoContent(_ request: URLRequest) async throws {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.message(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.message("The server did not send an HTTP response.")
        }
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            let detail = Self.errorMessage(from: data) ?? "Server returned \(http.statusCode)."
            throw APIError.message(detail)
        }
    }

    // MARK: - Routes

    func info() async throws -> ServerInfo {
        try await send(request("/api/info"))
    }

    func location() async throws -> LocationInfo {
        try await send(request("/api/location"))
    }

    func models() async throws -> [ModelInfo] {
        let response: ModelsResponse = try await send(request("/api/model"))
        return response.data
    }

    func defaultModel() async throws -> ModelInfo? {
        let response: DefaultModelResponse = try await send(request("/api/model/default"))
        return response.data
    }

    func switchModel(sessionID: String, to model: ModelChoice) async throws {
        var modelBody: [String: Any] = [
            "id": model.modelID,
            "providerID": model.providerID,
        ]
        if let variant = model.variant, !variant.isEmpty {
            modelBody["variant"] = variant
        }
        try await sendNoContent(
            request(
                "/api/session/\(escape(sessionID))/model",
                method: "POST",
                json: ["model": modelBody]
            )
        )
    }

    func sessions(limit: Int = 60) async throws -> [SessionInfo] {
        let page: SessionsPage = try await send(
            request(
                "/api/session",
                query: [
                    URLQueryItem(name: "limit", value: "\(limit)"),
                    URLQueryItem(name: "order", value: "desc"),
                ]
            )
        )
        return page.data
    }

    func createSession(
        title: String?,
        directory: String?,
        model: ModelChoice? = nil,
        agent: String? = nil
    ) async throws -> SessionInfo {
        var body: [String: Any] = [:]
        if let title = title, !title.trimmingCharacters(in: .whitespaces).isEmpty {
            body["title"] = title
        }
        if let directory = directory, !directory.trimmingCharacters(in: .whitespaces).isEmpty {
            body["location"] = ["directory": directory]
        }
        if let model = model {
            var modelBody: [String: Any] = [
                "id": model.modelID,
                "providerID": model.providerID,
            ]
            if let variant = model.variant, !variant.isEmpty {
                modelBody["variant"] = variant
            }
            body["model"] = modelBody
        }
        if let agent = agent, !agent.trimmingCharacters(in: .whitespaces).isEmpty {
            body["agent"] = agent
        }
        let envelope: Envelope<SessionInfo> = try await send(
            request("/api/session", method: "POST", json: body)
        )
        return envelope.data
    }

    func agents(directory: String?) async throws -> [AgentInfo] {
        let response: AgentsResponse = try await send(
            request("/api/agent", query: locationQuery(directory))
        )
        return response.data
    }

    func commands(directory: String?) async throws -> [CommandInfo] {
        let response: CommandsResponse = try await send(
            request("/api/command", query: locationQuery(directory))
        )
        return response.data
    }

    func switchAgent(sessionID: String, to agent: String) async throws {
        try await sendNoContent(
            request(
                "/api/session/\(escape(sessionID))/agent",
                method: "POST",
                json: ["agent": agent]
            )
        )
    }

    func messages(sessionID: String, limit: Int = 60, cursor: String? = nil) async throws -> MessagesPage {
        var query = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "order", value: "desc"),
        ]
        if let cursor = cursor, !cursor.isEmpty {
            query = [
                URLQueryItem(name: "limit", value: "\(limit)"),
                URLQueryItem(name: "cursor", value: cursor),
            ]
        }
        return try await send(request("/api/session/\(escape(sessionID))/message", query: query))
    }

    func prompt(sessionID: String, text: String, attachments: [PendingUpload] = []) async throws {
        var body: [String: Any] = ["text": text]
        if !attachments.isEmpty {
            body["files"] = Self.filesBody(attachments)
        }
        let _: Envelope<JSONValue> = try await send(
            request(
                "/api/session/\(escape(sessionID))/prompt",
                method: "POST",
                json: body
            )
        )
    }

    func command(
        sessionID: String,
        name: String,
        arguments: String,
        attachments: [PendingUpload] = []
    ) async throws {
        var body: [String: Any] = ["name": name, "text": arguments]
        if !attachments.isEmpty {
            body["files"] = Self.filesBody(attachments)
        }
        try await sendNoContent(
            request(
                "/api/session/\(escape(sessionID))/command",
                method: "POST",
                json: body
            )
        )
    }

    func interrupt(sessionID: String) async throws {
        let _: InterruptResult = try await send(
            request("/api/session/\(escape(sessionID))/interrupt", method: "POST")
        )
    }

    func permissions(sessionID: String) async throws -> [PermissionRequest] {
        let list: PermissionList = try await send(
            request("/api/session/\(escape(sessionID))/permission")
        )
        return list.data
    }

    func replyPermission(sessionID: String, requestID: String, decision: String) async throws {
        try await sendNoContent(
            request(
                "/api/session/\(escape(sessionID))/permission/\(escape(requestID))/reply",
                method: "POST",
                json: ["decision": decision]
            )
        )
    }

    func forms(sessionID: String) async throws -> [FormInfo] {
        let list: FormList = try await send(
            request("/api/session/\(escape(sessionID))/form")
        )
        return list.data
    }

    func forms(directory: String?) async throws -> [FormInfo] {
        let list: FormList = try await send(
            request("/api/form", query: locationQuery(directory))
        )
        return list.data
    }

    func replyForm(sessionID: String, formID: String, answer: [String: Any]) async throws {
        try await sendNoContent(
            request(
                "/api/session/\(escape(sessionID))/form/\(escape(formID))/reply",
                method: "POST",
                json: ["answer": answer]
            )
        )
    }

    func diff(sessionID: String) async throws -> [FileDiff] {
        let envelope: Envelope<[FileDiff]> = try await send(
            request("/api/session/\(escape(sessionID))/diff")
        )
        return envelope.data
    }

    private func escape(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }

    private func locationQuery(_ directory: String?) -> [URLQueryItem] {
        guard let directory = directory?.trimmingCharacters(in: .whitespacesAndNewlines),
              !directory.isEmpty else { return [] }
        return [URLQueryItem(name: "location[directory]", value: directory)]
    }

    private static func filesBody(_ attachments: [PendingUpload]) -> [[String: Any]] {
        attachments.map { attachment in
            [
                "uri": "data:\(attachment.mime);base64,\(attachment.data.base64EncodedString())",
                "name": attachment.name,
                "source": ["type": "inline"],
            ]
        }
    }

    // MARK: - Events

    func events() -> AsyncThrowingStream<ServerEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let eventRequest = request("/api/event", timeout: 60 * 60 * 24)
                    let (bytes, response) = try await session.bytes(for: eventRequest)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        throw APIError.message("The live connection was refused.")
                    }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        guard !payload.isEmpty, let data = payload.data(using: .utf8) else { continue }
                        if let start = payload.range(of: "\"type\":\""),
                           Self.ignoredEventTypes.contains(String(payload[start.upperBound...].prefix { $0 != "\"" })) {
                            continue
                        }
                        if let event = try? JSONDecoder().decode(ServerEvent.self, from: data) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Streaming fragments arrive many times per second; the transcript is
    /// polled instead, so skip decoding them on the phone.
    private static let ignoredEventTypes: Set<String> = [
        "session.text.started",
        "session.text.delta",
        "session.text.ended",
        "session.reasoning.started",
        "session.reasoning.delta",
        "session.reasoning.ended",
        "session.step.started",
        "session.step.first-token",
        "session.step.streamed",
        "session.step.ended",
        "session.tool.input.started",
        "session.tool.input.delta",
        "session.tool.input.ended",
        "session.tool.progress",
        "session.message.content.updated",
        "session.usage.updated",
    ]

    // MARK: - Pairing

    /// Redeem a short-lived pairing code for a session token. This request is
    /// unauthenticated; the token is then used as the Basic auth password.
    static func redeemPairingCode(baseURL: URL, code: String) async throws -> String {
        guard let url = join(base: baseURL, path: "/auth/connect/\(code.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? code)") else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.message(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.message("The server did not send an HTTP response.")
        }
        if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 404 {
            throw APIError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            throw APIError.message("Could not redeem the pairing code.")
        }

        struct Pairing: Decodable { let token: String }
        guard let pairing = try? JSONDecoder().decode(Pairing.self, from: data) else {
            throw APIError.message("The pairing response was not understood.")
        }
        return pairing.token
    }
}
