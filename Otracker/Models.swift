import Foundation

/// Decodes any JSON value. Used for event payloads and tool inputs, where the
/// server shape is intentionally open-ended.
enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .null
        }
    }

    subscript(key: String) -> JSONValue? {
        guard case .object(let dictionary) = self else { return nil }
        return dictionary[key]
    }

    var stringValue: String? {
        guard case .string(let value) = self else { return nil }
        return value
    }

    var arrayValue: [JSONValue]? {
        guard case .array(let value) = self else { return nil }
        return value
    }

    var boolValue: Bool? {
        guard case .bool(let value) = self else { return nil }
        return value
    }

    var intValue: Int? {
        guard case .number(let value) = self else { return nil }
        return Int(value)
    }

    var displayText: String {
        switch self {
        case .string(let value):
            return value
        case .number(let value):
            return value == value.rounded() ? String(Int(value)) : String(value)
        case .bool(let value):
            return value ? "true" : "false"
        case .null:
            return ""
        case .array, .object:
            return ""
        }
    }
}

struct Envelope<T: Decodable>: Decodable {
    let data: T
}

struct ServerInfo: Decodable {
    let version: String?
    let hostname: String?
    let urls: [String]?
}

struct SessionTime: Decodable, Equatable {
    let created: Double?
    let updated: Double?
    let busy: Double?
    let idle: Double?
}

struct LocationInfo: Decodable, Equatable {
    let directory: String
}

struct ModelRef: Decodable, Equatable {
    let id: String?
    let providerID: String?
    let variant: String?
}

struct ModelInfo: Decodable, Identifiable {
    let id: String
    let modelID: String?
    let providerID: String?
    let name: String?
    let status: String?
    let enabled: Bool?

    var displayName: String {
        name ?? modelID ?? id
    }

    var providerName: String {
        providerID ?? "other"
    }

    var isEnabled: Bool {
        enabled ?? true
    }

    var choice: ModelChoice {
        ModelChoice(modelID: id, providerID: providerID ?? "", name: displayName)
    }
}

struct ModelsResponse: Decodable {
    let data: [ModelInfo]
}

struct AgentsResponse: Decodable {
    let data: [AgentInfo]
}

struct DefaultModelResponse: Decodable {
    let data: ModelInfo?
}

struct AgentInfo: Decodable, Identifiable {
    let id: String
    let name: String
    let description: String?
    let mode: String
    let hidden: Bool

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? id : trimmed
    }

    var isSelectable: Bool {
        !hidden && (mode == "primary" || mode == "all")
    }
}

struct CommandInfo: Decodable, Identifiable {
    let name: String
    let description: String?

    var id: String { name }
}

struct CommandsResponse: Decodable {
    let data: [CommandInfo]
}

struct SlashCommand: Equatable {
    let name: String
    let arguments: String
}

func parseSlashCommand(_ text: String, commands: [CommandInfo]) -> SlashCommand? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.hasPrefix("/") else { return nil }
    let body = trimmed.dropFirst()
    let rawName = body.prefix { !$0.isWhitespace }
    guard !rawName.isEmpty else { return nil }
    let name = String(rawName)
    guard commands.contains(where: { $0.name == name }) else { return nil }
    let rest = String(body.dropFirst(rawName.count))
    return SlashCommand(
        name: name,
        arguments: rest.trimmingCharacters(in: .whitespacesAndNewlines)
    )
}

struct ModelChoice: Codable, Equatable, Identifiable {
    let modelID: String
    let providerID: String
    var name: String
    var variant: String?

    var id: String {
        "\(providerID)/\(modelID)"
    }
}

struct PendingUpload {
    let data: Data
    let mime: String
    let name: String
}

struct MessageFile: Decodable {
    let data: String?
    let mime: String?
    let name: String?
}

struct SessionInfo: Identifiable, Decodable, Equatable {
    let id: String
    var title: String?
    var time: SessionTime?
    var location: LocationInfo?
    var agent: String?
    var model: ModelRef?
    var outcome: String?

    /// A session is running when its last busy mark is newer than its idle mark.
    var isBusy: Bool {
        guard let busy = time?.busy else { return false }
        if let idle = time?.idle {
            return busy > idle
        }
        return true
    }

    var directory: String {
        location?.directory ?? ""
    }

    var directoryName: String {
        let trimmed = directory.hasSuffix("/") ? String(directory.dropLast()) : directory
        return (trimmed as NSString).lastPathComponent
    }

    var displayTitle: String {
        let trimmed = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Untitled session" }
        return trimmed
    }

    var updatedAt: Date? {
        dateFromMillis(time?.updated ?? time?.created)
    }
}

struct PageCursor: Decodable {
    let previous: String?
    let next: String?
}

struct SessionsPage: Decodable {
    let data: [SessionInfo]
    let cursor: PageCursor?
}

struct MessageTime: Decodable {
    let created: Double?
    let completed: Double?
}

struct ToolState: Decodable {
    let status: String?
    let input: JSONValue?
    let content: [ChatPart]?
}

struct ChatPart: Decodable {
    let type: String
    let text: String?
    let name: String?
    let state: ToolState?
    let id: String?
}

struct ShellOutput: Decodable {
    let output: String?
}

struct ChatMessage: Identifiable, Decodable {
    let id: String
    let type: String
    let text: String?
    let content: [ChatPart]?
    let time: MessageTime?
    let command: String?
    let status: String?
    let outcome: String?
    let error: JSONValue?
    let agent: String?
    let model: ModelRef?
    let output: ShellOutput?
    let files: [MessageFile]?

    var createdAt: Date? {
        dateFromMillis(time?.created)
    }

    var textParts: [ChatPart] {
        (content ?? []).filter { $0.type == "text" }
    }

    var toolParts: [ChatPart] {
        (content ?? []).filter { $0.type == "tool" }
    }

    var assistantText: String {
        textParts.compactMap { $0.text }.joined(separator: "\n\n")
    }

    var errorText: String? {
        guard let error = error else { return nil }
        let message = error["message"]?.stringValue ?? error.displayText
        return message.isEmpty ? nil : message
    }
}

extension ChatPart {
    var toolStatus: String {
        (state?.status ?? "pending").lowercased()
    }

    var toolSummary: String? {
        guard let input = state?.input else { return nil }
        let keys = ["command", "cmd", "filePath", "file_path", "path", "pattern", "query", "url", "description"]
        for key in keys {
            if let value = input[key]?.stringValue, !value.isEmpty {
                return value
            }
        }
        return nil
    }
}

struct MessagesPage: Decodable {
    let data: [ChatMessage]
    let cursor: PageCursor?
}

struct FileDiff: Decodable, Identifiable {
    let file: String
    let patch: String?
    let additions: Int?
    let deletions: Int?
    let status: String?

    var id: String { file }
}

struct ServerEvent: Decodable {
    let type: String
    let data: JSONValue?

    var sessionID: String? {
        data?["sessionID"]?.stringValue
    }

    var assistantMessageID: String? {
        data?["assistantMessageID"]?.stringValue
    }
}

struct PermissionRequest: Decodable, Identifiable {
    let id: String
    let sessionID: String
    let action: String
    let resources: [String]
    let save: [String]?
    let message: String?
}

struct PermissionList: Decodable {
    let data: [PermissionRequest]
}

struct FormOption: Decodable, Identifiable {
    let value: String
    let label: String
    let description: String?

    var id: String { value }
}

struct FormField: Decodable, Identifiable {
    let key: String
    let type: String
    let title: String?
    let description: String?
    let required: Bool?
    let hidden: Bool?
    let placeholder: String?
    let options: [FormOption]?
    let custom: Bool?
    let format: String?
    let minLength: Int?
    let maxLength: Int?
    let minimum: JSONValue?
    let maximum: JSONValue?
    let minItems: Int?
    let maxItems: Int?
    let url: String?
    let defaultValue: JSONValue?

    enum CodingKeys: String, CodingKey {
        case key, type, title, description, required, hidden, placeholder
        case options, custom, format, minLength, maxLength, minimum, maximum
        case minItems, maxItems, url
        case defaultValue = "default"
    }

    var id: String { key }

    var displayTitle: String {
        let trimmed = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? key : trimmed
    }
}

struct FormInfo: Decodable, Identifiable {
    let id: String
    let sessionID: String
    let title: String
    let fields: [FormField]
}

struct FormList: Decodable {
    let data: [FormInfo]
}

struct LiveStatus: Equatable {
    let type: String
    let attempt: Int?
    let message: String?
}
