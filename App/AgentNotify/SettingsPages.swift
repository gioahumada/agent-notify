import AgentNotifyKit
import SwiftUI
import UniformTypeIdentifiers

struct GeneralPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.showInDock) {
                    Text("Show in Dock")
                    Text("Agent Notify is always in the menu bar.")
                }
            }
            UpdatesSection(updater: .shared)
        }
    }
}

private struct UpdatesSection: View {
    @ObservedObject var updater: Updater

    var body: some View {
        Section("Updates") {
            LabeledContent("Version", value: updater.currentVersion)
            Toggle("Check for updates automatically", isOn: $updater.checksAutomatically)
            LabeledContent {
                switch updater.state {
                case .available:
                    if updater.canInstall {
                        Button("Install and Relaunch", action: updater.install).buttonStyle(.borderedProminent)
                    } else {
                        Link("Download", destination: Updater.releasesPage)
                    }
                case .checking, .installing:
                    ProgressView().controlSize(.small)
                default:
                    Button("Check Now", action: updater.check)
                }
            } label: {
                Text(status).foregroundStyle(.secondary)
            }
            if let release = updater.available, !release.notes.isEmpty {
                Text(LocalizedStringKey(release.notes)).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var status: String {
        switch updater.state {
        case .idle: return String(localized: "Updates come from GitHub releases.")
        case .checking: return String(localized: "Checking…")
        case .upToDate: return String(localized: "Agent Notify is up to date.")
        case .available(let release): return String(localized: "Version \(release.version) is available.")
        case .installing: return String(localized: "Installing the update…")
        case .failed(let message): return message
        }
    }
}

struct NotificationsPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var templates: TemplateStore
    let show: ShowNotice

    var body: some View {
        Form {
            Section {
                Toggle("Pause notifications", isOn: $settings.paused)
            }
            Section("Notify Me") {
                Toggle("When an agent finishes", isOn: $settings.notifyFinished)
                Toggle("When an agent needs permission", isOn: $settings.notifyPermission)
            }
            .disabled(settings.paused)
            Section {
                Picker("When an agent finishes", selection: $templates.finishedID) {
                    ForEach(templates.templates) { Text($0.name).tag($0.id) }
                }
                Picker("When an agent needs permission", selection: $templates.permissionID) {
                    ForEach(templates.templates) { Text($0.name).tag($0.id) }
                }
            } header: {
                Text("Style")
            } footer: {
                Text("A style sets the look and sound of a notice. Change them in Styles.")
            }
            Section {
                Picker("Close automatically", selection: $settings.autoDismiss) {
                    Text("Never").tag(0)
                    Divider()
                    ForEach([5, 10, 30, 60], id: \.self) { Text("After \($0) seconds").tag($0) }
                }
                LabeledContent("Test notification") {
                    Button("Show") { show(NoticeRequest(message: String(localized: "This is how a notification looks")), nil) }
                }
            }
        }
    }
}

struct QuietAppsPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                if settings.quietApps.isEmpty { Text("No apps").foregroundStyle(.secondary) }
                ForEach(settings.quietApps, id: \.self) { id in
                    HStack {
                        QuietAppLabel(bundleID: id)
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") { settings.quietApps.removeAll { $0 == id } }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                    }
                }
                Button("Add App…", action: addApp)
            } footer: {
                Text("No notification appears while one of these apps is in front.")
            }
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier,
              !settings.quietApps.contains(id) else { return }
        settings.quietApps.append(id)
    }
}

struct AgentsPane: View {
    @ObservedObject var model: AgentsModel
    let show: ShowNotice

    var body: some View {
        Form {
            if CommandLink.isTranslocated {
                Section {
                    Label("Move Agent Notify to the Applications folder and reopen it before installing.",
                          systemImage: "exclamationmark.triangle")
                }
            }
            Section {
                if model.detected.isEmpty { Text("No supported agents found").foregroundStyle(.secondary) }
                ForEach(model.detected) { row($0) }
            } header: {
                Text("On This Mac")
            } footer: {
                if !previous.isEmpty {
                    Text("\(previous) still use the previous agent-notify hook, so installing may show two notifications.")
                }
            }
            if !model.missing.isEmpty {
                Section("Not on This Mac") {
                    ForEach(model.missing) { agent in
                        HStack(spacing: 12) {
                            AgentIcon(agent: agent.id, size: 18).frame(width: 22)
                            Text(agent.name)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .alert("The change could not be made", isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") {}
        } message: { Text(model.error ?? "") }
    }

    private var previous: String {
        model.detected.filter { model.previousHooks.contains($0.id) }.map(\.name).formatted(.list(type: .and))
    }

    private func row(_ agent: Agent) -> some View {
        let status = model.statuses[agent.id]
        return HStack(spacing: 12) {
            AgentIcon(agent: agent.id, size: 18).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(agent.name)
                statusText(agent, status).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            switch status {
            case .state(.installed):
                Button("Uninstall") { model.uninstall(agent) }
            case .state(.outdated):
                Button("Update") { model.install(agent) }.disabled(CommandLink.isTranslocated)
            case .state(.notInstalled):
                Button("Install") { model.install(agent) }.disabled(CommandLink.isTranslocated)
            default: EmptyView()
            }
            Menu("More", systemImage: "ellipsis.circle") {
                Button("Preview “Finished”") { show(NoticeRequest(agent: agent.id), nil) }
                if agent.events.contains(.permission) {
                    Button("Preview “Needs Permission”") { show(NoticeRequest(agent: agent.id, event: .permission), nil) }
                }
                Divider()
                Button("Show Configuration in Finder") { model.reveal(agent) }
                if case .state(.outdated) = status {
                    Divider()
                    Button("Uninstall") { model.uninstall(agent) }
                }
            }
            .labelStyle(.iconOnly)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private func statusText(_ agent: Agent, _ status: AgentsModel.Status?) -> Text {
        switch status {
        case .state(.installed):
            return agent.requiresHookApproval
                ? Text("Installed. Run /hooks in \(agent.name) and trust the new hook.") : Text("Installed")
        case .state(.outdated): return Text("Needs an update")
        case .failed(let message): return Text(message)
        default: return Text("Not installed")
        }
    }
}

private struct QuietAppLabel: View {
    let bundleID: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Label {
                Text(FileManager.default.displayName(atPath: url.path))
            } icon: {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
            }
        } else {
            Text(bundleID).foregroundStyle(.secondary)
        }
    }
}
