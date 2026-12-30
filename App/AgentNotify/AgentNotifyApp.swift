import AgentNotifyKit
import SwiftUI

@main
struct AgentNotifyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(settings: delegate.settings, updater: .shared, openSettings: delegate.showSettings,
                        test: delegate.showTest)
        } label: {
            MenuBarIcon(settings: delegate.settings)
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…", action: delegate.showSettings).keyboardShortcut(",")
            }
        }
    }
}

private struct MenuBarIcon: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Image(settings.paused ? "menubar-paused" : "menubar")
            .accessibilityLabel("Agent Notify")
    }
}

private struct MenuContent: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var updater: Updater
    let openSettings: () -> Void
    let test: () -> Void

    var body: some View {
        Toggle("Pause notifications", isOn: $settings.paused)
        Button("Show a test notification", action: test)
        Divider()
        Button("Settings…", action: openSettings).keyboardShortcut(",")
        if let release = updater.available {
            Button("Update to \(release.version)") {
                if updater.canInstall { updater.install() } else { NSWorkspace.shared.open(Updater.releasesPage) }
            }
        } else {
            Button("Check for Updates", action: updater.check)
        }
        Divider()
        Button("Quit Agent Notify") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
