import Foundation

public struct NoticeRequest: Codable, Equatable, Sendable {
    public var agent: String?
    public var event: AgentEvent
    public var message: String?
    public var iconPath: String?
    public var project: String?

    public init(agent: String? = nil, event: AgentEvent = .finished, message: String? = nil,
                iconPath: String? = nil, project: String? = nil) {
        self.agent = agent
        self.event = event
        self.message = message
        self.iconPath = iconPath
        self.project = project
    }

    public static func project(fromHookPayload data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let folder = object["cwd"] as? String
            ?? (object["workspacePaths"] as? [String])?.first
            ?? (object["workspace_roots"] as? [String])?.first
        guard let folder, !folder.isEmpty, folder != "/", folder != NSHomeDirectory() else { return nil }
        return URL(fileURLWithPath: folder).lastPathComponent
    }
}
