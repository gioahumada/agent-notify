import AgentNotifyKit
import AppKit
import Combine

@MainActor
final class AgentsModel: ObservableObject {
    enum Status {
        case state(InstallState)
        case failed(String)
    }

    @Published private(set) var detected: [Agent] = []
    @Published private(set) var missing: [Agent] = []
    @Published private(set) var statuses: [String: Status] = [:]
    @Published private(set) var previousHooks: Set<String> = []
    @Published var error: String?
    private let installer = Installer()

    func refresh() {
        detected = Agent.all.filter(installer.isDetected)
        missing = Agent.all.filter { !installer.isDetected($0) }
        for agent in detected {
            do { statuses[agent.id] = .state(try installer.state(agent)) } catch { statuses[agent.id] = .failed(text(error)) }
        }
        previousHooks = Self.findPreviousHooks()
    }

    func install(_ agent: Agent) { perform { try installer.install(agent) } }
    func uninstall(_ agent: Agent) { perform { try installer.uninstall(agent) } }
    func reveal(_ agent: Agent) { NSWorkspace.shared.activateFileViewerSelecting([installer.configURL(agent)]) }

    private func perform(_ change: () throws -> Void) {
        do { try change() } catch { self.error = text(error) }
        refresh()
    }

    private func text(_ error: Error) -> String {
        switch error as? InstallerError {
        case .unreadable(let path): return String(localized: "\(path) is not valid JSON. Nothing was changed.")
        case .unexpectedFormat(let path): return String(localized: "\(path) has an unexpected structure. Nothing was changed.")
        case .foreignFile(let path): return String(localized: "\(path) was not created by Agent Notify. Nothing was changed.")
        case nil: return error.localizedDescription
        }
    }

    private static func findPreviousHooks() -> Set<String> {
        let files = [
            "claude": ".claude/settings.json", "codex": ".codex/hooks.json", "gemini": ".gemini/settings.json",
            "antigravity": ".gemini/config/hooks.json", "cursor": ".cursor/hooks.json",
            "droid": ".factory/settings.json", "opencode": ".config/opencode/opencode-notifier.json",
            "pi": ".pi/agent/pi-notify.json",
        ]
        return Set(files.compactMap { id, file in
            let text = (try? String(contentsOfFile: NSHomeDirectory() + "/" + file, encoding: .utf8)) ?? ""
            return text.replacingOccurrences(of: "\\/", with: "/").contains(".local/bin/agent-notify") ? id : nil
        })
    }
}
