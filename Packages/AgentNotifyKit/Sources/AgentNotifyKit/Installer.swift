import Foundation

public enum InstallState: Equatable, Sendable {
    case notInstalled
    case installed
    case outdated
}

public enum InstallerError: LocalizedError, Equatable {
    case unreadable(String)
    case unexpectedFormat(String)
    case foreignFile(String)

    public var path: String {
        switch self {
        case .unreadable(let path), .unexpectedFormat(let path), .foreignFile(let path): return path
        }
    }

    public var errorDescription: String? {
        switch self {
        case .unreadable(let path): return "\(path) is not valid JSON. Nothing was changed."
        case .unexpectedFormat(let path): return "\(path) has an unexpected structure. Nothing was changed."
        case .foreignFile(let path): return "\(path) was not created by Agent Notify. Nothing was changed."
        }
    }
}

public struct Installer {
    let home: URL
    let command: String
    let backups: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                command: String = Paths.command.path, backups: URL = Paths.backups) {
        self.home = home
        self.command = command
        self.backups = backups
    }

    public func isDetected(_ agent: Agent) -> Bool {
        FileManager.default.fileExists(atPath: home.appendingPathComponent(agent.marker).path)
    }

    public func configURL(_ agent: Agent) -> URL {
        switch agent.integration {
        case .hooks(let spec): return home.appendingPathComponent(spec.file)
        case .plugin(let spec): return home.appendingPathComponent(spec.file)
        }
    }

    public func state(_ agent: Agent) throws -> InstallState {
        let url = configURL(agent)
        switch agent.integration {
        case .plugin(let spec):
            guard let text = try? String(contentsOf: url, encoding: .utf8),
                  text.hasPrefix(PluginSource.header) else { return .notInstalled }
            return text == spec.source(command) ? .installed : .outdated
        case .hooks(let spec):
            let document = try load(url)
            let clean = try removingOwnEntries(from: document.root, spec: spec, path: url.path)
            if clean == document.root { return .notInstalled }
            return Set(ownCommands(document.root, spec)) == Set(expectedCommands(agent, spec)) ? .installed : .outdated
        }
    }

    public func install(_ agent: Agent) throws {
        let url = configURL(agent)
        switch agent.integration {
        case .plugin(let spec):
            try requireOwnPlugin(url)
            try write(Data(spec.source(command).utf8), to: url, agent: agent)
        case .hooks(let spec):
            var document = try load(url)
            var root = try removingOwnEntries(from: document.root, spec: spec, path: url.path)
            if let version = spec.version, root["version"] == nil { root["version"] = .int(version) }
            var events = root[spec.rootKey] ?? .object([])
            for entry in spec.events {
                let current = events[entry.name] ?? .array([])
                guard let items = current.arrayValue else { throw InstallerError.unexpectedFormat(url.path) }
                events[entry.name] = .array(items + [element(agent, spec, entry)])
            }
            root[spec.rootKey] = events
            document.root = root
            try write(document.serialized(), to: url, agent: agent)
        }
    }

    public func uninstall(_ agent: Agent) throws {
        let url = configURL(agent)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        switch agent.integration {
        case .plugin:
            try requireOwnPlugin(url)
            try FileManager.default.removeItem(at: url)
        case .hooks(let spec):
            var document = try load(url)
            let clean = try removingOwnEntries(from: document.root, spec: spec, path: url.path)
            guard clean != document.root else { return }
            document.root = clean
            try write(document.serialized(), to: url, agent: agent)
        }
    }

    func hookCommand(_ agent: Agent, _ spec: Agent.HookSpec, _ event: AgentEvent) -> String {
        let quoted = "'" + command.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let run = "if [ -x \(quoted) ]; then \(quoted) hook \(agent.id) \(event.rawValue); else cat; fi >/dev/null 2>&1 || true"
        guard let reply = spec.reply else { return run }
        return run + "; printf '%s\\n' '\(reply)'"
    }

    private func expectedCommands(_ agent: Agent, _ spec: Agent.HookSpec) -> [String] {
        spec.events.map { $0.name + "\n" + ($0.matcher ?? "") + "\n" + hookCommand(agent, spec, $0.event) }
    }

    private func ownCommands(_ root: JSONValue, _ spec: Agent.HookSpec) -> [String] {
        guard case .object(let events)? = root[spec.rootKey] else { return [] }
        return events.flatMap { event in
            (event.value.arrayValue ?? []).flatMap { item in
                (item["hooks"]?.arrayValue ?? [item]).filter(isOwn).map {
                    event.key + "\n" + (item["matcher"]?.stringValue ?? "") + "\n" + ($0["command"]?.stringValue ?? "")
                }
            }
        }
    }

    private func element(_ agent: Agent, _ spec: Agent.HookSpec, _ entry: Agent.HookSpec.Event) -> JSONValue {
        var handler: [(String, JSONValue)] = spec.includesType ? [("type", .string("command"))] : []
        handler.append(("command", .string(hookCommand(agent, spec, entry.event))))
        handler.append(("timeout", .int(spec.timeout)))
        switch spec.layout {
        case .flat:
            return .dictionary(handler)
        case .grouped:
            var group: [(String, JSONValue)] = []
            if let matcher = entry.matcher { group.append(("matcher", .string(matcher))) }
            group.append(("hooks", .array([.dictionary(handler)])))
            return .dictionary(group)
        }
    }

    private func isOwn(_ handler: JSONValue) -> Bool {
        handler["command"]?.stringValue?.contains("Agent Notify/bin/agent-notify' hook ") == true
    }

    private func removingOwnEntries(from root: JSONValue, spec: Agent.HookSpec, path: String) throws -> JSONValue {
        guard root.isObject else { throw InstallerError.unexpectedFormat(path) }
        guard let container = root[spec.rootKey] else { return root }
        guard case .object(let members) = container else { throw InstallerError.unexpectedFormat(path) }

        var changed = false
        var kept: [JSONMember] = []
        for member in members {
            guard let items = member.value.arrayValue else { kept.append(member); continue }
            let filtered = items.compactMap { item -> JSONValue? in
                if isOwn(item) { return nil }
                guard let hooks = item["hooks"]?.arrayValue else { return item }
                let others = hooks.filter { !isOwn($0) }
                if others.count == hooks.count { return item }
                if others.isEmpty { return nil }
                var copy = item
                copy["hooks"] = .array(others)
                return copy
            }
            if filtered == items { kept.append(member); continue }
            changed = true
            if !filtered.isEmpty {
                var copy = member
                copy.value = .array(filtered)
                kept.append(copy)
            }
        }
        guard changed else { return root }
        var result = root
        result[spec.rootKey] = kept.isEmpty ? nil : .object(kept)
        return result
    }

    private func load(_ url: URL) throws -> JSONDocument {
        guard FileManager.default.fileExists(atPath: url.path) else { return JSONDocument() }
        let data = try Data(contentsOf: url)
        if data.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) { return JSONDocument() }
        do { return try JSONDocument(data: data) } catch { throw InstallerError.unreadable(url.path) }
    }

    private func requireOwnPlugin(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8), text.hasPrefix(PluginSource.header) else {
            throw InstallerError.foreignFile(url.path)
        }
    }

    private func write(_ data: Data, to url: URL, agent: Agent) throws {
        let files = FileManager.default
        let target = url.resolvingSymlinksInPath()
        try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        var permissions: Any?
        if files.fileExists(atPath: target.path) {
            if try Data(contentsOf: target) == data { return }
            permissions = try files.attributesOfItem(atPath: target.path)[.posixPermissions]
            try backUp(target, agent: agent)
        }
        try data.write(to: target, options: .atomic)
        if let permissions { try files.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path) }
    }

    private func backUp(_ url: URL, agent: Agent) throws {
        try FileManager.default.createDirectory(
            at: backups, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let name = "\(agent.id)-\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(4))-\(url.lastPathComponent)"
        try FileManager.default.copyItem(at: url, to: backups.appendingPathComponent(name))
    }
}
