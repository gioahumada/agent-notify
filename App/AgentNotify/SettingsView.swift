import AgentNotifyKit
import AppKit
import Combine
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, notifications, templates, quietApps, agents

    var id: Self { self }

    var title: String {
        switch self {
        case .general: return String(localized: "General")
        case .notifications: return String(localized: "Notifications")
        case .templates: return String(localized: "Styles")
        case .quietApps: return String(localized: "Quiet Apps")
        case .agents: return String(localized: "Agents")
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .notifications: return "bell.fill"
        case .templates: return "photo.on.rectangle.angled"
        case .quietApps: return "moon.fill"
        case .agents: return "terminal.fill"
        }
    }

    var keywords: String {
        switch self {
        case .general: return String(localized: "dock menu bar version")
        case .notifications: return String(localized: "pause finished permission close dismiss automatically test style")
        case .templates: return String(localized: "template splash style look image picture background color font sound banner island cinematic title text glass")
        case .quietApps: return String(localized: "quiet silence do not disturb focus terminal apps")
        case .agents: return String(localized: "install uninstall update hooks") + " " + Agent.all.map(\.name).joined(separator: " ")
        }
    }

    func matches(_ query: String) -> Bool {
        let words = query.split(separator: " ")
        let text = title + " " + keywords
        return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    private var colors: (UInt32, UInt32) {
        switch self {
        case .general: return (0x98989D, 0x8A8A8F)
        case .notifications: return (0xFF3D41, 0xF9363A)
        case .templates: return (0x11D1F4, 0x00C6E8)
        case .quietApps: return (0x6B5EFF, 0x5E52EE)
        case .agents: return (0x008FFF, 0x0084F8)
        }
    }

    var icon: NSImage {
        let (top, bottom) = colors
        let image = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { _ in
            let rect = NSRect(x: 2.5, y: 2.5, width: 19, height: 19)
            let path = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: 4.5, style: .continuous).path(in: rect).cgPath)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.22)
            shadow.shadowOffset = NSSize(width: 0, height: -0.5)
            shadow.shadowBlurRadius = 1
            shadow.set()
            NSColor(hex: bottom).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGradient(starting: NSColor(hex: top), ending: NSColor(hex: bottom))?.draw(in: path, angle: -90)
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
            guard let symbol = NSImage(systemSymbolName: self.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return true }
            symbol.draw(in: NSRect(x: 12 - symbol.size.width / 2, y: 12 - symbol.size.height / 2,
                                   width: symbol.size.width, height: symbol.size.height))
            return true
        }
        image.accessibilityDescription = title
        return image
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

@MainActor
final class SettingsNavigation: ObservableObject {
    @Published var pane: SettingsPane {
        didSet { UserDefaults.standard.set(pane.rawValue, forKey: "settingsPane") }
    }

    init() {
        pane = SettingsPane(rawValue: UserDefaults.standard.string(forKey: "settingsPane") ?? "") ?? .general
    }
}

@MainActor
final class SettingsWindowController: NSWindowController, NSToolbarDelegate {
    let navigation = SettingsNavigation()
    private let split = NSSplitViewController()
    private var subscription: AnyCancellable?
    private var findKey: Any?

    init(settings: AppSettings, agents: AgentsModel, templates: TemplateStore, show: @escaping ShowNotice) {
        let sidebarContent = SidebarViewController(navigation: navigation)
        let detailContent = FrameHostingController(
            SettingsDetail(settings: settings, agents: agents, templates: templates, navigation: navigation, show: show))
        let sidebar = NSSplitViewItem(sidebarWithViewController: sidebarContent)
        sidebar.minimumThickness = 200
        sidebar.maximumThickness = 280
        sidebar.canCollapse = true
        let detail = NSSplitViewItem(viewController: detailContent)
        detail.minimumThickness = 400
        sidebar.collapseBehavior = .preferResizingSiblingsWithFixedSplitView
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(detail)

        let window = NSWindow(contentViewController: split)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 740, height: 600))
        window.contentMinSize = NSSize(width: 660, height: 420)
        window.center()
        window.setFrameAutosaveName("Settings")
        window.initialFirstResponder = sidebarContent.table
        super.init(window: window)

        let toolbar = NSToolbar(identifier: "Settings")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        subscription = navigation.$pane.sink { [weak window] in window?.title = $0.title }
        findKey = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak sidebar] event in
            guard let self, event.window === self.window, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers == "f" else { return event }
            if sidebar?.isCollapsed == true { split.toggleSidebar(nil) }
            sidebarContent.focusSearch()
            return nil
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc func toggleSidebar(_ sender: Any?) { split.toggleSidebar(sender) }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? { nil }
}

private final class FrameHostingController<Content: View>: NSViewController {
    private let content: Content

    init(_ content: Content) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func loadView() {
        let container = NSView()
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = true
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        view = container
    }
}

private final class SidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    let table = NSTableView()
    private let search = NSSearchField()
    private let empty = NSTextField(labelWithString: String(localized: "No Results"))
    private let navigation: SettingsNavigation
    private var panes = SettingsPane.allCases
    private var subscription: AnyCancellable?

    init(navigation: SettingsNavigation) {
        self.navigation = navigation
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func loadView() {
        table.addTableColumn(NSTableColumn(identifier: .init("pane")))
        table.headerView = nil
        table.style = .sourceList
        table.rowSizeStyle = .custom
        table.rowHeight = 28
        table.intercellSpacing = NSSize(width: 0, height: 4)
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false

        search.placeholderString = String(localized: "Search")
        search.delegate = self
        search.sendsSearchStringImmediately = true
        search.target = self
        search.action = #selector(searchChanged)
        empty.textColor = .secondaryLabelColor
        empty.alignment = .center
        empty.isHidden = true

        let container = NSView()
        for view in [search, scroll, empty] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor, constant: 2),
            search.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            search.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            empty.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 24),
            empty.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            empty.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
        ])
        view = container
        table.reloadData()
        subscription = navigation.$pane.sink { [weak self] pane in self?.select(pane) }
    }

    private func select(_ pane: SettingsPane) {
        guard let row = panes.firstIndex(of: pane), table.selectedRow != row else { return }
        table.selectRowIndexes([row], byExtendingSelection: false)
    }

    @objc private func searchChanged() {
        let query = search.stringValue.trimmingCharacters(in: .whitespaces)
        panes = query.isEmpty ? SettingsPane.allCases : SettingsPane.allCases.filter { $0.matches(query) }
        table.reloadData()
        empty.isHidden = !panes.isEmpty
        if panes.contains(navigation.pane) {
            select(navigation.pane)
        } else if let first = panes.first {
            navigation.pane = first
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.moveDown(_:)):
            guard !panes.isEmpty else { return false }
            view.window?.makeFirstResponder(table)
            return true
        default:
            return false
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { panes.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("PaneCell")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? makeCell(id)
        cell.imageView?.image = panes[row].icon
        cell.textField?.stringValue = panes[row].title
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard table.selectedRow >= 0, table.selectedRow < panes.count else { return }
        navigation.pane = panes[table.selectedRow]
    }

    func focusSearch() { view.window?.makeFirstResponder(search) }
    private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let image = NSImageView()
        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingTail
        for view in [image, text] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(view)
        }
        cell.imageView = image
        cell.textField = text
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 24),
            image.heightAnchor.constraint(equalToConstant: 24),
            text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 6),
            text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -4),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }
}

private struct SettingsDetail: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var agents: AgentsModel
    @ObservedObject var templates: TemplateStore
    @ObservedObject var navigation: SettingsNavigation
    let show: ShowNotice

    var body: some View {
        Group {
            switch navigation.pane {
            case .general: GeneralPane(settings: settings)
            case .notifications: NotificationsPane(settings: settings, templates: templates, show: show)
            case .templates: TemplatesPane(store: templates, show: show)
            case .quietApps: QuietAppsPane(settings: settings)
            case .agents: AgentsPane(model: agents, show: show)
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            agents.refresh()
        }
    }
}
