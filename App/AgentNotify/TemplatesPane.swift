import AgentNotifyKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

typealias ShowNotice = (NoticeRequest, NoticeTemplate?) -> Void

struct TemplatesPane: View {
    @ObservedObject var store: TemplateStore
    let show: ShowNotice
    @AppStorage("selectedTemplate") private var selectedID = ""
    @State private var error: String?

    private var selected: NoticeTemplate? {
        store.templates.first { $0.id.uuidString == selectedID } ?? store.templates.first
    }

    var body: some View {
        Form {
            if let template = selected {
                Section {
                    ScreenPreview(template: template, event: event(for: template))
                        .padding(.vertical, 4)
                    gallery(selected: template.id)
                    HStack {
                        Text(template.name).foregroundStyle(.secondary)
                        Spacer()
                        Button("Preview on Screen", systemImage: "play.fill") { show(sample(for: template), template) }
                    }
                }
                Section {
                    Toggle("Use when an agent finishes", isOn: use(template, for: .finished))
                    Toggle("Use when an agent needs permission", isOn: use(template, for: .permission))
                }
                TemplateEditor(template: binding(for: template), store: store, error: $error)
                Section {
                    HStack {
                        Spacer()
                        Button("Duplicate") { selectedID = store.duplicate(template).id.uuidString }
                        if store.isBuiltIn(template) {
                            Button("Restore Default Design") { store.restore(template) }
                                .disabled(!store.isChanged(template))
                        } else {
                            Button("Delete", role: .destructive) { delete(template) }
                        }
                    }
                } footer: {
                    if store.isBuiltIn(template) {
                        Text("Styles included with Agent Notify can be changed but not deleted. Restore Default Design undoes the changes to this style only.")
                    }
                }
            }
        }
        .alert("The file could not be added", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private func gallery(selected: UUID) -> some View {
        ScrollViewReader { scroller in
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(store.templates) { template in
                    Button { selectedID = template.id.uuidString } label: {
                        Thumbnail(template: template, event: event(for: template), usage: usage(of: template),
                                  isSelected: template.id == selected)
                    }
                    .buttonStyle(.plain)
                    .id(template.id)
                    .contextMenu {
                        Button("Preview on Screen") { show(sample(for: template), template) }
                        Divider()
                        Toggle("Use when an agent finishes", isOn: use(template, for: .finished))
                        Toggle("Use when an agent needs permission", isOn: use(template, for: .permission))
                        Divider()
                        Button("Duplicate") { selectedID = store.duplicate(template).id.uuidString }
                        if store.isBuiltIn(template) {
                            Button("Restore Default Design") { store.restore(template) }
                                .disabled(!store.isChanged(template))
                        } else {
                            Button("Delete", role: .destructive) { delete(template) }
                        }
                    }
                }
                Button { selectedID = store.add().id.uuidString } label: {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(width: Thumbnail.width, height: Thumbnail.height)
                        .overlay { Image(systemName: "plus").font(.title2).foregroundStyle(.secondary) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("New Style")
                .accessibilityLabel("Add Style")
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.never)
        .onAppear { scroller.scrollTo(selected, anchor: .center) }
        .onChange(of: selected) { _, id in withAnimation { scroller.scrollTo(id, anchor: .center) } }
        }
    }

    private func binding(for template: NoticeTemplate) -> Binding<NoticeTemplate> {
        Binding {
            store.templates.first { $0.id == template.id } ?? template
        } set: { new in
            guard let index = store.templates.firstIndex(where: { $0.id == new.id }) else { return }
            store.templates[index] = new
        }
    }

    private func use(_ template: NoticeTemplate, for event: AgentEvent) -> Binding<Bool> {
        Binding {
            (event == .permission ? store.permissionID : store.finishedID) == template.id
        } set: { on in
            guard on else { return }
            if event == .permission { store.permissionID = template.id } else { store.finishedID = template.id }
        }
    }

    private func delete(_ template: NoticeTemplate) {
        let index = store.templates.firstIndex { $0.id == template.id } ?? 0
        store.delete(template)
        selectedID = store.templates[min(index, store.templates.count - 1)].id.uuidString
    }

    private func event(for template: NoticeTemplate) -> AgentEvent {
        store.permissionID == template.id && store.finishedID != template.id ? .permission : .finished
    }

    private func usage(of template: NoticeTemplate) -> String? {
        switch (store.finishedID == template.id, store.permissionID == template.id) {
        case (true, true): return String(localized: "All notices")
        case (true, false): return String(localized: "Finished")
        case (false, true): return String(localized: "Needs permission")
        case (false, false): return nil
        }
    }

    private func sample(for template: NoticeTemplate) -> NoticeRequest {
        NoticeRequest(agent: "claude", event: event(for: template), project: "agent-notify")
    }
}

private struct TemplateEditor: View {
    @Binding var template: NoticeTemplate
    let store: TemplateStore
    @Binding var error: String?

    private enum BackgroundKind: Hashable { case glass, liquidGlass, color, image, none }
    private enum PictureKind: Hashable { case logo, image, none }

    var body: some View {
        Section("Look") {
            TextField("Name", text: $template.name)
            Picker("Layout", selection: $template.layout) {
                Text("Card").tag(NoticeTemplate.Layout.card)
                Text("Banner").tag(NoticeTemplate.Layout.banner)
                Text("Cinematic").tag(NoticeTemplate.Layout.cinematic)
                Text("Island").tag(NoticeTemplate.Layout.island)
                Text("Terminal").tag(NoticeTemplate.Layout.terminal)
            }
            .pickerStyle(.segmented)
            Picker("Background", selection: backgroundKind) {
                Text("Frosted Glass").tag(BackgroundKind.glass)
                Text("Liquid Glass").tag(BackgroundKind.liquidGlass)
                Text("Color").tag(BackgroundKind.color)
                Text("Image").tag(BackgroundKind.image)
                Divider()
                Text("None").tag(BackgroundKind.none)
            }
            switch template.background {
            case .color(let current):
                LabeledContent(template.layout == .cinematic ? "Text Color" : "Color") {
                    HStack(spacing: 8) {
                        ForEach(Palette.allCases) { palette in
                            Button { template.background = .color(palette) } label: { Swatch(palette: palette, isSelected: palette == current) }
                                .buttonStyle(.plain)
                                .help(palette.name)
                                .accessibilityLabel(palette.name)
                        }
                    }
                }
            case .image(let file):
                FileRow(label: "Image", file: file, isImage: true) { pick(.image) { template.background = .image($0) } }
            default: EmptyView()
            }
        }

        Section {
            Picker("Picture", selection: pictureKind) {
                Text("Agent Logo").tag(PictureKind.logo)
                Text("Image").tag(PictureKind.image)
                Divider()
                Text("None").tag(PictureKind.none)
            }
            if case .image(let file) = template.picture {
                FileRow(label: "Picture File", file: file, isImage: true) { pick(.image) { template.picture = .image($0) } }
            }
            if template.picture == .agentLogo {
                Toggle("Logos in color", isOn: $template.colorLogo)
            }
            if template.picture != .none {
                Slider(value: $template.pictureScale, in: 0.5...3) { Text("Picture Size") }
            }
            TextField("Title", text: $template.title, prompt: Text(verbatim: NoticeRequest(agent: "claude").title))
            Picker("Font", selection: $template.font) {
                Text("Standard").tag(NoticeTemplate.FontStyle.standard)
                Text("Rounded").tag(NoticeTemplate.FontStyle.rounded)
                Text("Serif").tag(NoticeTemplate.FontStyle.serif)
                Text("Monospaced").tag(NoticeTemplate.FontStyle.monospaced)
            }
            Toggle("Show project name", isOn: $template.showsProject)
            Slider(value: $template.textScale, in: 0.6...1.6) { Text("Text Size") }
        } header: {
            Text("Content")
        } footer: {
            Text("Leave the title empty for the standard text. {agent} and {project} are replaced with the agent's and project's names.")
        }

        Section("Sound") {
            Picker("Sound", selection: soundTag) {
                Text("None").tag("none")
                Divider()
                ForEach(AppSettings.availableSounds, id: \.self) { Text($0).tag("system:" + $0) }
                if case .file = template.sound {
                    Divider()
                    Text("Custom Sound").tag(soundTag.wrappedValue)
                }
                Divider()
                Text("Choose File…").tag("choose")
            }
        }
    }

    private var backgroundKind: Binding<BackgroundKind> {
        Binding {
            switch template.background {
            case .glass: .glass
            case .liquidGlass: .liquidGlass
            case .color: .color
            case .image: .image
            case .none: .none
            }
        } set: { kind in
            switch kind {
            case .glass: template.background = .glass
            case .liquidGlass: template.background = .liquidGlass
            case .color: template.background = .color(.aurora)
            case .image: pick(.image) { template.background = .image($0) }
            case .none: template.background = .none
            }
        }
    }

    private var pictureKind: Binding<PictureKind> {
        Binding {
            switch template.picture {
            case .agentLogo: .logo
            case .image: .image
            case .none: .none
            }
        } set: { kind in
            switch kind {
            case .logo: template.picture = .agentLogo
            case .image: pick(.image) { template.picture = .image($0) }
            case .none: template.picture = .none
            }
        }
    }

    private var soundTag: Binding<String> {
        Binding {
            switch template.sound {
            case .none: "none"
            case .system(let name): "system:" + name
            case .file(let file): "file:" + file
            }
        } set: { tag in
            if tag == "choose" {
                pick(.audio) { template.sound = .file($0) }
            } else if tag == "none" {
                template.sound = .none
            } else if tag.hasPrefix("system:") {
                template.sound = .system(String(tag.dropFirst(7)))
            }
            _ = template.play()
        }
    }

    private func pick(_ type: UTType, apply: (String) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type]
        panel.message = type == .audio ? String(localized: "Choose a sound") : String(localized: "Choose an image")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            apply(try store.importFile(url))
            store.removeUnusedFiles()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct FileRow: View {
    let label: LocalizedStringKey
    let file: String
    let isImage: Bool
    let choose: () -> Void

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 10) {
                if isImage, let image = ImageCache.shared.image(file) {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 40, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.separator))
                }
                Button("Choose…", action: choose)
            }
        }
    }
}

private struct Swatch: View {
    let palette: Palette
    let isSelected: Bool

    var body: some View {
        Circle()
            .fill(palette.gradient)
            .frame(width: 20, height: 20)
            .overlay(Circle().strokeBorder(.black.opacity(0.12)))
            .overlay { if isSelected { Circle().fill(.white).frame(width: 7, height: 7) } }
            .padding(2)
            .contentShape(Circle())
    }
}

private struct Thumbnail: View {
    static let width: CGFloat = 128
    static let height: CGFloat = 80
    let template: NoticeTemplate
    let event: AgentEvent
    let usage: String?
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            ScreenPreview(template: template, event: event, cornerRadius: 6)
                .frame(width: Self.width, height: Self.height)
                .padding(3)
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
                }
            Text(template.name.isEmpty ? String(localized: "Untitled") : template.name)
                .font(.callout)
                .lineLimit(1)
            Text(usage ?? " ").font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: Self.width + 6)
        .contentShape(Rectangle())
    }
}

struct ScreenPreview: View {
    let template: NoticeTemplate
    let event: AgentEvent
    var cornerRadius: CGFloat = 10
    @ObservedObject private var wallpaper = Wallpaper.shared
    private var atTop: Bool { template.layout == .banner || template.layout == .island }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let scale = width / (atTop ? 1000 : 1440)
            ZStack {
                if let image = wallpaper.image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [Color(red: 0.16, green: 0.32, blue: 0.62), Color(red: 0.42, green: 0.22, blue: 0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                VStack(spacing: 0) {
                    Rectangle().fill(.black.opacity(0.18)).frame(height: max(3, 24 * scale))
                    Spacer(minLength: 0)
                }
                NoticeView(template: template, notices: [NoticeRequest(agent: "claude", event: event, project: "agent-notify")],
                           scale: scale, screenWidth: width, preview: true)
                    .fixedSize()
                    .padding(.top, atTop ? 24 * scale : 0)
                    .frame(width: width, height: geometry.size.height, alignment: atTop ? .top : .center)
            }
            .frame(width: width, height: geometry.size.height)
            .clipped()
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.black.opacity(0.1)))
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(Text(template.name))
    }
}

@MainActor
final class Wallpaper: ObservableObject {
    static let shared = Wallpaper()
    @Published private(set) var image: NSImage?

    private init() {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return }
        Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: 1200,
                  ] as CFDictionary) else { return }
            let image = NSImage(cgImage: thumbnail, size: .zero)
            await MainActor.run { Wallpaper.shared.image = image }
        }
    }
}
