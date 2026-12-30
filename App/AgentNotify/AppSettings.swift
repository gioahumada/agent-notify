import AppKit
import Combine

@MainActor
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var paused: Bool { didSet { defaults.set(paused, forKey: "paused") } }
    @Published var showInDock: Bool {
        didSet {
            defaults.set(showInDock, forKey: "showInDock")
            applyDockVisibility()
        }
    }
    @Published var notifyFinished: Bool { didSet { defaults.set(notifyFinished, forKey: "notifyFinished") } }
    @Published var notifyPermission: Bool { didSet { defaults.set(notifyPermission, forKey: "notifyPermission") } }
    @Published var autoDismiss: Int { didSet { defaults.set(autoDismiss, forKey: "autoDismiss") } }
    @Published var quietApps: [String] { didSet { defaults.set(quietApps, forKey: "quietApps") } }

    var hasLaunched: Bool {
        get { defaults.bool(forKey: "hasLaunched") }
        set { defaults.set(newValue, forKey: "hasLaunched") }
    }

    init() {
        defaults.register(defaults: [
            "notifyFinished": true, "notifyPermission": true,
            "quietApps": ["com.apple.Terminal", "com.muxy.app"],
        ])
        paused = defaults.bool(forKey: "paused")
        showInDock = defaults.bool(forKey: "showInDock")
        notifyFinished = defaults.bool(forKey: "notifyFinished")
        notifyPermission = defaults.bool(forKey: "notifyPermission")
        autoDismiss = defaults.integer(forKey: "autoDismiss")
        quietApps = defaults.stringArray(forKey: "quietApps") ?? []
    }

    func applyDockVisibility() {
        let policy: NSApplication.ActivationPolicy = showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let window = NSApp.keyWindow
        NSApp.setActivationPolicy(policy)
        if let window {
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    static let availableSounds: [String] = {
        let folders = ["/System/Library/Sounds", "/Library/Sounds", NSHomeDirectory() + "/Library/Sounds"]
        let files = folders.flatMap { (try? FileManager.default.contentsOfDirectory(atPath: $0)) ?? [] }
        return Set(files.filter { !$0.hasPrefix(".") }.map { ($0 as NSString).deletingPathExtension }).sorted()
    }()
}
