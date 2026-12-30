import AgentNotifyKit
import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class NoticePresenter {
    private let settings: AppSettings
    private let templates: TemplateStore
    private var testTemplate: NoticeTemplate?
    private var notices: [NoticeRequest] = []
    private var panel: NSPanel?
    private var monitors: [Any] = []
    private var escape: EscapeKey?
    private var dismissal: Task<Void, Never>?
    private var sound: NSSound?

    init(settings: AppSettings, templates: TemplateStore) {
        self.settings = settings
        self.templates = templates
    }

    func receive(_ request: NoticeRequest) {
        guard !settings.paused else { return }
        switch request.event {
        case .finished: guard settings.notifyFinished else { return }
        case .permission: guard settings.notifyPermission else { return }
        }
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, settings.quietApps.contains(front) {
            return
        }
        show(request)
    }

    func show(_ request: NoticeRequest, template: NoticeTemplate? = nil) {
        if let template {
            if !notices.isEmpty { dismiss() }
            testTemplate = template
        }
        scheduleDismissal()
        guard !notices.contains(request) else { return }
        let isFirst = notices.isEmpty
        notices.append(request)
        present(animated: isFirst)
        guard isFirst else { return }
        sound = currentTemplate.play()
        listenForDismissal()
    }

    private func dismiss() {
        dismissal?.cancel()
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        escape = nil
        sound?.stop()
        notices = []
        testTemplate = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func scheduleDismissal() {
        dismissal?.cancel()
        let seconds = settings.autoDismiss
        guard seconds > 0 else { return }
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    private func listenForDismissal() {
        escape = EscapeKey { [weak self] in self?.dismiss() }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            let number = event.windowNumber
            let handled = MainActor.assumeIsolated {
                guard let self, number == self.panel?.windowNumber else { return false }
                self.dismiss()
                return true
            }
            return handled ? nil : event
        }) { monitors.append(monitor) }
    }

    private var currentTemplate: NoticeTemplate {
        testTemplate ?? templates.template(for: notices.last?.event ?? .finished)
    }

    private func present(animated: Bool) {
        guard let screen = panel?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let template = currentTemplate
        let content = NSHostingView(rootView: NoticeView(template: template, notices: notices, screenWidth: screen.frame.width))
        let size = content.fittingSize
        content.frame = NSRect(origin: .zero, size: size)
        let y = switch template.layout {
        case .banner, .island: screen.visibleFrame.maxY - size.height
        case .card, .cinematic, .terminal: screen.frame.midY - size.height / 2
        }

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = content
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: y, width: size.width, height: size.height),
                       display: true)
        if animated {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup {
                $0.duration = 0.3
                panel.animator().alphaValue = 1
            }
        }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: notices.last.map(template.title(for:)) ?? "",
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }
}

private final class EscapeKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: @MainActor () -> Void

    init(action: @escaping @MainActor () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let key = Unmanaged<EscapeKey>.fromOpaque(context!).takeUnretainedValue()
            let action = key.action
            DispatchQueue.main.async { MainActor.assumeIsolated { action() } }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x4147_4E54, id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
