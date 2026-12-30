import AgentNotifyKit
import AppKit
import OSLog

@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    static let repository = "gioahumada/agent-notify"
    static let publicKey = "b53342ba85f19f6958185970565da70e4d01be4562639199881738eb60091d36"
    static var feed: URL { URL(string: "https://github.com/\(repository)/releases/latest/download/latest.json")! }
    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases")! }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case installing
        case failed(String)
    }

    @Published private(set) var state = State.idle
    @Published var checksAutomatically: Bool {
        didSet { defaults.set(checksAutomatically, forKey: "checkForUpdates") }
    }

    private let defaults = UserDefaults.standard
    private let log = Logger(subsystem: "com.gioahumada.agentnotify", category: "updates")
    private let checkInterval: TimeInterval = 24 * 60 * 60

    private init() {
        defaults.register(defaults: ["checkForUpdates": true])
        checksAutomatically = defaults.bool(forKey: "checkForUpdates")
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    var available: Release? {
        if case .available(let release) = state { return release }
        return nil
    }

    var canInstall: Bool { Self.installableBundle != nil }

    func checkIfDue() {
        guard checksAutomatically else { return }
        let last = defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) >= checkInterval else { return }
        check()
    }

    func check() {
        guard state != .checking, state != .installing else { return }
        state = .checking
        Task {
            do {
                var request = URLRequest(url: Self.feed, cachePolicy: .reloadIgnoringLocalCacheData)
                request.timeoutInterval = 20
                let (data, response) = try await URLSession.shared.data(for: request)
                defaults.set(Date(), forKey: "lastUpdateCheck")
                if (response as? HTTPURLResponse)?.statusCode == 404 {
                    state = .upToDate
                    return
                }
                let release = try Release.parse(data)
                state = release.isNewer(than: currentVersion) ? .available(release) : .upToDate
            } catch {
                log.error("Update check failed: \(error.localizedDescription, privacy: .public)")
                state = .failed(String(localized: "Could not check for updates."))
            }
        }
    }

    func install() {
        guard let release = available, let bundle = Self.installableBundle else { return }
        state = .installing
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: release.url)
                try release.verify(download: data, appID: Self.appID, publicKey: Self.publicKey)
                let staged = try Self.stage(data, version: release.version)
                try Self.swap(staged: staged, into: bundle)
                NSApp.terminate(nil)
            } catch {
                log.error("Update failed: \(error.localizedDescription, privacy: .public)")
                state = .failed(error.localizedDescription)
            }
        }
    }

    private static var appID: String { Bundle.main.bundleIdentifier ?? "com.gioahumada.agentnotify" }

    private static var installableBundle: URL? {
        #if DEBUG
        return nil
        #else
        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "app", !CommandLink.isTranslocated,
              FileManager.default.isWritableFile(atPath: bundle.deletingLastPathComponent().path)
        else { return nil }
        return bundle
        #endif
    }

    private static func stage(_ data: Data, version: String) throws -> URL {
        let files = FileManager.default
        let folder = Paths.support.appendingPathComponent("Update", isDirectory: true)
        try? files.removeItem(at: folder)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let zip = folder.appendingPathComponent("update.zip")
        try data.write(to: zip)
        let unpacked = folder.appendingPathComponent("unpacked", isDirectory: true)
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, unpacked.path]
        try ditto.run()
        ditto.waitUntilExit()
        try? files.removeItem(at: zip)
        guard ditto.terminationStatus == 0 else { throw UpdateError.unpack }
        let app = unpacked.appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == appID,
              info?["CFBundleShortVersionString"] as? String == version
        else { throw UpdateError.mismatch }
        return app
    }

    private static let swapScript = #"""
    pid="$1"; new="$2"; app="$3"; old="$4"
    while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
    rm -rf "$old"
    mv "$app" "$old" || exit 1
    if mv "$new" "$app"; then
      xattr -dr com.apple.quarantine "$app" 2>/dev/null
      trash="$HOME/.Trash/$(basename "$app" .app) (previous).app"
      rm -rf "$trash"
      mv "$old" "$trash" 2>/dev/null || rm -rf "$old"
    else
      mv "$old" "$app"
    fi
    open "$app"
    """#

    private static func swap(staged: URL, into bundle: URL) throws {
        let old = bundle.deletingLastPathComponent().appendingPathComponent(".Agent Notify-previous.app")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", swapScript, "update", String(ProcessInfo.processInfo.processIdentifier),
                             staged.path, bundle.path, old.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}

enum UpdateError: LocalizedError {
    case unpack
    case mismatch

    var errorDescription: String? {
        switch self {
        case .unpack: return String(localized: "The update could not be unpacked.")
        case .mismatch: return String(localized: "The download is not the expected version of Agent Notify.")
        }
    }
}
