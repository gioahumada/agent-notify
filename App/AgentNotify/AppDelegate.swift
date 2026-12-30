import AgentNotifyKit
import AppKit
import OSLog
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings()
    let templates = TemplateStore()
    private(set) lazy var notices = NoticePresenter(settings: settings, templates: templates)
    let agents = AgentsModel()
    private var server: NoticeServer?
    private var settingsController: SettingsWindowController?
    private let log = Logger(subsystem: "com.gioahumada.agentnotify", category: "app")

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings.applyDockVisibility()
        do {
            try Paths.createSupportDirectory()
            server = try NoticeServer { [weak self] request in
                Task { @MainActor in self?.notices.receive(request) }
            }
        } catch NoticeServer.StartError.alreadyRunning {
            log.error("Another copy is already running")
            NSApp.terminate(nil)
            return
        } catch {
            log.error("Cannot listen for notifications: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            alert.messageText = String(localized: "Agent Notify cannot receive notifications")
            alert.runModal()
        }
        CommandLink.refresh()
        if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() }

        Updater.shared.checkIfDue()

        if !settings.hasLaunched && !CommandLine.arguments.contains("--background") {
            settings.hasLaunched = true
            showSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { server?.stop() }

    func showTest() {
        notices.show(NoticeRequest(message: String(localized: "This is how a notification looks")))
    }

    func showSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController(settings: settings, agents: agents, templates: templates) {
                [weak self] in self?.notices.show($0, template: $1)
            }
        }
        agents.refresh()
        NSApp.activate(ignoringOtherApps: true)
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
    }
}

enum CommandLink {
    static var isTranslocated: Bool { Bundle.main.bundlePath.contains("/AppTranslocation/") }

    static func refresh() {
        guard !isTranslocated else { return }
        let files = FileManager.default
        let link = Paths.command
        let target = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/agent-notify").path
        if (try? files.destinationOfSymbolicLink(atPath: link.path)) == target { return }
        try? files.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: link)
        try? files.createSymbolicLink(atPath: link.path, withDestinationPath: target)
    }
}
