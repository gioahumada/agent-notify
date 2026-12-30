import AgentNotifyKit
import AppKit
import SwiftUI

struct NoticeTemplate: Codable, Identifiable, Hashable {
    enum Layout: String, Codable, CaseIterable {
        case card
        case banner
        case cinematic
        case island
        case terminal
    }

    enum FontStyle: String, Codable, CaseIterable {
        case standard, rounded, serif, monospaced

        var design: Font.Design {
            switch self {
            case .standard: .default
            case .rounded: .rounded
            case .serif: .serif
            case .monospaced: .monospaced
            }
        }
    }

    enum Background: Codable, Hashable {
        case glass
        case liquidGlass
        case color(Palette)
        case image(String)
        case none
    }

    enum Picture: Codable, Hashable {
        case agentLogo
        case image(String)
        case none
    }

    enum Sound: Codable, Hashable {
        case none
        case system(String)
        case file(String)
    }

    var id = UUID()
    var name: String
    var layout = Layout.card
    var background = Background.glass
    var picture = Picture.agentLogo
    var pictureScale = 1.0
    var colorLogo = false
    var title = ""
    var showsProject = true
    var textScale = 1.0
    var font = FontStyle.standard
    var sound = Sound.system("Glass")

    init(id: UUID = UUID(), name: String, layout: Layout = .card, background: Background = .glass,
         picture: Picture = .agentLogo, pictureScale: Double = 1, colorLogo: Bool = false, title: String = "", showsProject: Bool = true,
         textScale: Double = 1, font: FontStyle = .standard, sound: Sound = .system("Glass")) {
        self.id = id
        self.name = name
        self.layout = layout
        self.background = background
        self.picture = picture
        self.pictureScale = pictureScale
        self.colorLogo = colorLogo
        self.title = title
        self.showsProject = showsProject
        self.textScale = textScale
        self.font = font
        self.sound = sound
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = NoticeTemplate(name: "")
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        layout = (try? c.decodeIfPresent(Layout.self, forKey: .layout)) ?? fallback.layout
        background = (try? c.decodeIfPresent(Background.self, forKey: .background)) ?? fallback.background
        picture = (try? c.decodeIfPresent(Picture.self, forKey: .picture)) ?? fallback.picture
        pictureScale = try c.decodeIfPresent(Double.self, forKey: .pictureScale) ?? 1
        colorLogo = try c.decodeIfPresent(Bool.self, forKey: .colorLogo) ?? false
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        showsProject = try c.decodeIfPresent(Bool.self, forKey: .showsProject) ?? true
        textScale = try c.decodeIfPresent(Double.self, forKey: .textScale) ?? 1
        font = (try? c.decodeIfPresent(FontStyle.self, forKey: .font)) ?? .standard
        sound = (try? c.decodeIfPresent(Sound.self, forKey: .sound)) ?? fallback.sound
    }

    func title(for notice: NoticeRequest) -> String {
        if notice.message != nil || title.trimmingCharacters(in: .whitespaces).isEmpty { return notice.title }
        let agent = notice.agent.flatMap(Agent.named)?.name ?? String(localized: "Your agent")
        return title.replacingOccurrences(of: "{agent}", with: agent)
            .replacingOccurrences(of: "{project}", with: notice.project ?? "")
            .trimmingCharacters(in: .whitespaces)
    }

    var files: [String] {
        var files: [String] = []
        if case .image(let file) = background { files.append(file) }
        if case .image(let file) = picture { files.append(file) }
        if case .file(let file) = sound { files.append(file) }
        return files
    }

    func play() -> NSSound? {
        let sound: NSSound? = switch self.sound {
        case .none: nil
        case .system(let name): NSSound(named: name)
        case .file(let file): NSSound(contentsOf: TemplateStore.url(for: file), byReference: true)
        }
        sound?.play()
        return sound
    }
}

enum Palette: String, Codable, CaseIterable, Identifiable {
    case midnight, black, terminal, aurora, sunset, ocean, forest, rose, graphite

    var id: Self { self }

    var name: String {
        switch self {
        case .midnight: return String(localized: "Midnight")
        case .black: return String(localized: "Black")
        case .terminal: return String(localized: "Terminal")
        case .aurora: return String(localized: "Aurora")
        case .sunset: return String(localized: "Sunset")
        case .ocean: return String(localized: "Ocean")
        case .forest: return String(localized: "Forest")
        case .rose: return String(localized: "Rose")
        case .graphite: return String(localized: "Graphite")
        }
    }

    var colors: [Color] {
        let hex: [UInt32] = switch self {
        case .midnight: [0x27345C, 0x141B33, 0x0A0E1C]
        case .black: [0x1C1C1E, 0x050505]
        case .terminal: [0x18201B, 0x0A0F0C]
        case .aurora: [0x7B5CFF, 0x3E8BFF, 0x1FC8C0]
        case .sunset: [0xFFA43D, 0xFF5470, 0xA23DDB]
        case .ocean: [0x2BC4FF, 0x1A6DFF, 0x1C2C91]
        case .forest: [0x9EDC5C, 0x2FBF71, 0x0E6B5A]
        case .rose: [0xFF9CC2, 0xFF5C97, 0xC72A66]
        case .graphite: [0x6A6E76, 0x34363B, 0x16171A]
        }
        return hex.map { Color(red: Double($0 >> 16 & 0xFF) / 255, green: Double($0 >> 8 & 0xFF) / 255,
                               blue: Double($0 & 0xFF) / 255) }
    }

    var ink: Color {
        self == .terminal ? Color(red: 0.36, green: 1, blue: 0.56) : .white
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

@MainActor
final class TemplateStore: ObservableObject {
    @Published var templates: [NoticeTemplate] { didSet { save() } }
    @Published var finishedID: UUID { didSet { defaults.set(finishedID.uuidString, forKey: "finishedTemplate") } }
    @Published var permissionID: UUID { didSet { defaults.set(permissionID.uuidString, forKey: "permissionTemplate") } }
    private let defaults = UserDefaults.standard

    nonisolated static var folder: URL { Paths.support.appendingPathComponent("Templates", isDirectory: true) }
    nonisolated private static var file: URL { folder.appendingPathComponent("templates.json") }
    nonisolated static func url(for file: String) -> URL { folder.appendingPathComponent(file) }

    init() {
        let saved = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode([NoticeTemplate].self, from: $0) } ?? []
        let changed = Dictionary(saved.filter { Self.builtInIDs.contains($0.id) }.map { ($0.id, $0) }) { first, _ in first }
        let own = saved.filter { !Self.builtInIDs.contains($0.id) && !Self.retiredIDs.contains($0.id) }
        let templates = Self.builtIn.map { changed[$0.id] ?? $0 } + own
        let store = UserDefaults.standard
        func valid(_ key: String, _ fallback: UUID) -> UUID {
            let id = UUID(uuidString: store.string(forKey: key) ?? "")
            return id.flatMap { id in templates.contains { $0.id == id } ? id : nil } ?? fallback
        }
        finishedID = valid("finishedTemplate", Self.frostedID)
        permissionID = valid("permissionTemplate", Self.islandID)
        self.templates = templates
    }

    func isBuiltIn(_ template: NoticeTemplate) -> Bool { Self.builtInIDs.contains(template.id) }

    private func original(of template: NoticeTemplate) -> NoticeTemplate? {
        Self.builtIn.first { $0.id == template.id }
    }

    func isChanged(_ template: NoticeTemplate) -> Bool {
        original(of: template).map { $0 != template } ?? false
    }

    func restore(_ template: NoticeTemplate) {
        guard let original = original(of: template), let index = templates.firstIndex(where: { $0.id == template.id })
        else { return }
        templates[index] = original
        removeUnusedFiles()
    }

    func template(for event: AgentEvent) -> NoticeTemplate {
        let id = event == .permission ? permissionID : finishedID
        return templates.first { $0.id == id } ?? templates.first ?? NoticeTemplate(name: "")
    }

    @discardableResult
    func add(_ template: NoticeTemplate? = nil) -> NoticeTemplate {
        var new = template ?? NoticeTemplate(name: String(localized: "New Style"))
        new.id = UUID()
        templates.append(new)
        return new
    }

    func duplicate(_ template: NoticeTemplate) -> NoticeTemplate {
        var copy = template
        copy.name = String(localized: "\(template.name) Copy")
        if case .image(let file) = copy.background, let new = try? copyFile(file) { copy.background = .image(new) }
        if case .image(let file) = copy.picture, let new = try? copyFile(file) { copy.picture = .image(new) }
        if case .file(let file) = copy.sound, let new = try? copyFile(file) { copy.sound = .file(new) }
        return add(copy)
    }

    func delete(_ template: NoticeTemplate) {
        guard !isBuiltIn(template) else { return }
        templates.removeAll { $0.id == template.id }
        if finishedID == template.id { finishedID = Self.frostedID }
        if permissionID == template.id { permissionID = Self.islandID }
        removeUnusedFiles()
    }

    func importFile(_ url: URL) throws -> String {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + (url.pathExtension.isEmpty ? "" : "." + url.pathExtension.lowercased())
        try FileManager.default.copyItem(at: url, to: Self.url(for: name))
        return name
    }

    private func copyFile(_ file: String) throws -> String { try importFile(Self.url(for: file)) }

    func removeUnusedFiles() {
        let used = Set(templates.flatMap(\.files) + ["templates.json"])
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? []
        for file in files where !used.contains(file) && !file.hasPrefix(".") {
            try? FileManager.default.removeItem(at: Self.url(for: file))
            ImageCache.shared.forget(file)
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let kept = templates.filter { !isBuiltIn($0) || isChanged($0) }
            try encoder.encode(kept).write(to: Self.file, options: .atomic)
        } catch {
            NSLog("Agent Notify: cannot save templates: %@", error.localizedDescription)
        }
    }

    private static let frostedID = UUID(uuidString: "6B1F0C55-0001-4E57-9A3E-5A6E7D1F0001")!
    private static let islandID = UUID(uuidString: "6B1F0C55-0006-4E57-9A3E-5A6E7D1F0006")!
    private static let retiredIDs: Set<UUID> = [UUID(uuidString: "6B1F0C55-0002-4E57-9A3E-5A6E7D1F0002")!,
                                               UUID(uuidString: "6B1F0C55-0003-4E57-9A3E-5A6E7D1F0003")!]
    private static func builtInID(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "6B1F0C55-%04X-4E57-9A3E-5A6E7D1F%04X", n, n))!
    }

    private static let builtInIDs = Set(builtIn.map(\.id))

    static let builtIn: [NoticeTemplate] = [
            NoticeTemplate(id: frostedID, name: String(localized: "Frosted")),
            NoticeTemplate(id: islandID, name: String(localized: "Island"), layout: .island, background: .color(.black),
                           font: .rounded, sound: .system("Funk")),
            NoticeTemplate(id: builtInID(10), name: String(localized: "Liquid Glass"), background: .liquidGlass,
                           colorLogo: true, textScale: 0.9, font: .rounded, sound: .system("Glass")),
            NoticeTemplate(id: builtInID(11), name: String(localized: "Glass Island"), layout: .island,
                           background: .liquidGlass, colorLogo: true, font: .rounded, sound: .system("Pop")),
            NoticeTemplate(id: builtInID(7), name: String(localized: "Midnight"), background: .color(.midnight),
                           pictureScale: 0.85, textScale: 0.85, font: .rounded, sound: .system("Hero")),
            NoticeTemplate(id: builtInID(8), name: String(localized: "Terminal"), layout: .terminal, background: .color(.terminal),
                           font: .monospaced, sound: .system("Tink")),
            NoticeTemplate(id: builtInID(9), name: String(localized: "Editorial"), background: .none,
                           pictureScale: 0.8, textScale: 1.25, font: .serif, sound: .system("Glass")),
            NoticeTemplate(id: builtInID(4), name: String(localized: "Banner"), layout: .banner, sound: .system("Tink")),
            NoticeTemplate(id: builtInID(5), name: String(localized: "Cinematic"), layout: .cinematic,
                           background: .color(.aurora), picture: .none, sound: .system("Submarine")),
    ]
}

@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private var images: [String: NSImage] = [:]

    func image(_ file: String) -> NSImage? {
        if let image = images[file] { return image }
        let image = NSImage(contentsOf: TemplateStore.url(for: file))
        images[file] = image
        return image
    }

    func forget(_ file: String) { images[file] = nil }
}
