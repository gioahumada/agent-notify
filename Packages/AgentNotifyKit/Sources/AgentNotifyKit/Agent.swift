import Foundation

public enum AgentEvent: String, Codable, CaseIterable, Sendable {
    case finished
    case permission
}

public struct Agent: Identifiable, Sendable {
    public let id: String
    public let name: String
    let marker: String
    let integration: Integration
    public let requiresHookApproval: Bool

    public var events: [AgentEvent] {
        switch integration {
        case .hooks(let spec): return spec.events.map(\.event)
        case .plugin(let spec): return spec.events
        }
    }

    enum Integration: Sendable {
        case hooks(HookSpec)
        case plugin(PluginSpec)
    }

    struct HookSpec: Sendable {
        enum Layout: Sendable {
            case grouped
            case flat
        }
        struct Event: Sendable {
            let event: AgentEvent
            let name: String
            var matcher: String?
        }
        let file: String
        let rootKey: String
        let layout: Layout
        let events: [Event]
        var timeout = 10
        var version: Int?
        var includesType = true
        var reply: String?
    }

    struct PluginSpec: Sendable {
        let file: String
        let events: [AgentEvent]
        let source: @Sendable (_ command: String) -> String
    }
}

extension Agent {
    public static let all: [Agent] = [
        Agent(id: "claude", name: "Claude Code", marker: ".claude",
              integration: .hooks(HookSpec(
                file: ".claude/settings.json", rootKey: "hooks", layout: .grouped,
                events: [.init(event: .finished, name: "Stop"),
                         .init(event: .permission, name: "Notification", matcher: "permission_prompt")])),
              requiresHookApproval: false),
        Agent(id: "codex", name: "Codex", marker: ".codex",
              integration: .hooks(HookSpec(
                file: ".codex/hooks.json", rootKey: "hooks", layout: .grouped,
                events: [.init(event: .finished, name: "Stop"),
                         .init(event: .permission, name: "PermissionRequest")])),
              requiresHookApproval: true),
        Agent(id: "gemini", name: "Gemini CLI", marker: ".gemini/settings.json",
              integration: .hooks(HookSpec(
                file: ".gemini/settings.json", rootKey: "hooks", layout: .grouped,
                events: [.init(event: .finished, name: "AfterAgent"),
                         .init(event: .permission, name: "Notification")],
                timeout: 10_000)),
              requiresHookApproval: false),
        Agent(id: "antigravity", name: "Antigravity", marker: ".gemini/config",
              integration: .hooks(HookSpec(
                file: ".gemini/config/hooks.json", rootKey: "agent-notify-app", layout: .flat,
                events: [.init(event: .finished, name: "Stop")],
                reply: #"{"decision":"stop"}"#)),
              requiresHookApproval: false),
        Agent(id: "cursor", name: "Cursor", marker: ".cursor",
              integration: .hooks(HookSpec(
                file: ".cursor/hooks.json", rootKey: "hooks", layout: .flat,
                events: [.init(event: .finished, name: "stop")],
                version: 1, includesType: false)),
              requiresHookApproval: false),
        Agent(id: "opencode", name: "OpenCode", marker: ".config/opencode",
              integration: .plugin(PluginSpec(
                file: ".config/opencode/plugins/agent-notify.js",
                events: [.finished, .permission], source: PluginSource.openCode)),
              requiresHookApproval: false),
        Agent(id: "pi", name: "Pi", marker: ".pi/agent",
              integration: .plugin(PluginSpec(
                file: ".pi/agent/extensions/agent-notify.ts",
                events: [.finished], source: PluginSource.pi)),
              requiresHookApproval: false),
        Agent(id: "droid", name: "Factory Droid", marker: ".factory",
              integration: .hooks(HookSpec(
                file: ".factory/settings.json", rootKey: "hooks", layout: .grouped,
                events: [.init(event: .finished, name: "Stop"),
                         .init(event: .permission, name: "Notification", matcher: "permission_prompt")])),
              requiresHookApproval: false),
    ]

    public static func named(_ name: String) -> Agent? {
        let id = name == "agy" ? "antigravity" : name
        return all.first { $0.id == id }
    }
}
