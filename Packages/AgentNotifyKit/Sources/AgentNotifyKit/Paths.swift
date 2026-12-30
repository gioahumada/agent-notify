import Foundation

public enum Paths {
    public static let supportDirectoryVariable = "AGENT_NOTIFY_SUPPORT_DIR"

    public static var support: URL {
        if let override = ProcessInfo.processInfo.environment[supportDirectoryVariable], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Agent Notify", isDirectory: true)
    }

    public static var socket: URL { support.appendingPathComponent("notify.sock") }
    public static var backups: URL { support.appendingPathComponent("Backups", isDirectory: true) }
    public static var icons: URL { support.appendingPathComponent("Icons", isDirectory: true) }

    public static var command: URL { support.appendingPathComponent("bin/agent-notify") }

    public static func createSupportDirectory() throws {
        try FileManager.default.createDirectory(
            at: support, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
}
