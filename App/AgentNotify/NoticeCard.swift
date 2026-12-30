import AgentNotifyKit
import SwiftUI

extension NoticeRequest {
    var title: String {
        if let message { return message }
        let name = agent.flatMap(Agent.named)?.name
        switch (event, name) {
        case (.finished, let name?): return String(localized: "\(name) finished its task")
        case (.finished, nil): return String(localized: "Task finished")
        case (.permission, let name?): return String(localized: "\(name) needs your permission")
        case (.permission, nil): return String(localized: "Permission needed")
        }
    }
}

struct NoticeView: View {
    let template: NoticeTemplate
    let notices: [NoticeRequest]
    var scale: CGFloat = 1
    var screenWidth: CGFloat = 1440
    var preview = false

    var body: some View {
        Group {
            switch template.layout {
            case .card: card
            case .banner: banner
            case .cinematic: cinematic
            case .island: island
            case .terminal: terminal
            }
        }
        .fontDesign(template.font.design)
        .environment(\.colorScheme, .dark)
    }

    private var s: CGFloat { scale }
    private var text: CGFloat { scale * template.textScale }
    private var latest: NoticeRequest? { notices.last }
    private var ink: Color {
        if case .color(let palette) = template.background { return palette.ink }
        return .white
    }

    private static let glassOutset = CGSize(width: 300, height: 220)

    @ViewBuilder private var card: some View {
        let content = VStack(spacing: 14 * s) {
            if notices.count > 1 { list } else if let latest { single(latest) }
            Text("Click or press Esc to close")
                .font(.system(size: 12 * s))
                .foregroundStyle(ink.opacity(0.6))
        }
        switch template.background {
        case .liquidGlass:
            if #available(macOS 26, *) {
                glassPieces.padding(60 * s)
            } else {
                content
                    .frame(width: 520 * s)
                    .padding(.horizontal, 40 * s)
                    .padding(.vertical, 34 * s)
                    .background(EffectBackdrop(shape: .rounded(34 * s), withinWindow: preview))
                    .padding(60 * s)
            }
        case .glass:
            content
                .frame(width: 600 * s)
                .shadow(color: .black.opacity(0.45), radius: 6 * s, y: 2 * s)
                .padding(.horizontal, Self.glassOutset.width * s)
                .padding(.vertical, Self.glassOutset.height * s)
                .background(EffectBackdrop(shape: .feather(Self.glassOutset * s * 0.55, blur: 70 * s), withinWindow: preview))
        case .none:
            content
                .frame(width: 600 * s)
                .shadow(color: .black.opacity(0.7), radius: 8 * s, y: 2 * s)
                .padding(40 * s)
        case .color, .image:
            content
                .frame(width: 520 * s)
                .shadow(color: .black.opacity(0.25), radius: 4 * s, y: 1 * s)
                .padding(.horizontal, 40 * s)
                .padding(.vertical, 34 * s)
                .background { fill(RoundedRectangle(cornerRadius: 34 * s, style: .continuous)) }
                .shadow(color: .black.opacity(0.35), radius: 30 * s, y: 14 * s)
                .padding(60 * s)
        }
    }

    private func single(_ notice: NoticeRequest) -> some View {
        VStack(spacing: 10 * s) {
            picture(notice, logo: 56, image: 140, maxWidth: 560).padding(.bottom, 10 * s)
            Text(template.title(for: notice))
                .font(.system(size: 34 * text, weight: template.font == .serif ? .regular : .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            if template.showsProject, let project = notice.project {
                Text(project).font(.system(size: 17 * text, weight: .medium)).opacity(0.75).lineLimit(1)
            }
        }
        .foregroundStyle(ink)
    }

    private var list: some View {
        let visible = 6
        return VStack(spacing: 0) {
            ForEach(Array(notices.suffix(visible).enumerated()), id: \.offset) { index, notice in
                if index > 0 { Rectangle().fill(.white.opacity(0.15)).frame(height: 1).padding(.leading, 58 * s) }
                HStack(spacing: 18 * s) {
                    AgentIcon(agent: notice.agent, path: notice.iconPath, size: 26 * s, colored: template.colorLogo).frame(width: 40 * s)
                    VStack(alignment: .leading, spacing: 2 * s) {
                        Text(template.title(for: notice)).font(.system(size: 20 * text, weight: .medium)).lineLimit(2)
                        if template.showsProject, let project = notice.project {
                            Text(project).font(.system(size: 13 * text)).opacity(0.7).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 64 * s)
            }
            more(visible, size: 13)
        }
        .foregroundStyle(ink)
    }

    private var banner: some View {
        let visible = 4
        return VStack(spacing: 0) {
            ForEach(Array(notices.suffix(visible).enumerated()), id: \.offset) { index, notice in
                if index > 0 { Rectangle().fill(.white.opacity(0.15)).frame(height: 1) }
                HStack(spacing: 12 * s) {
                    picture(notice, logo: 26, image: 34, maxWidth: 120)
                    VStack(alignment: .leading, spacing: 1 * s) {
                        Text(template.title(for: notice)).font(.system(size: 15 * text, weight: .semibold)).lineLimit(2)
                        if template.showsProject, let project = notice.project {
                            Text(project).font(.system(size: 12 * text)).opacity(0.7).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12 * s)
            }
            more(visible, size: 11).padding(.bottom, 8 * s)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 18 * s)
        .frame(width: 400 * s)
        .background {
            switch template.background {
            case .glass: EffectBackdrop(shape: .rounded(20 * s), withinWindow: preview)
            case .none: EmptyView()
            default: fill(RoundedRectangle(cornerRadius: 20 * s, style: .continuous))
            }
        }
        .shadow(color: .black.opacity(template.background == .none ? 0.7 : 0.3), radius: 16 * s, y: 6 * s)
        .padding(24 * s)
    }

    @available(macOS 26, *)
    private var glassPieces: some View {
        GlassEffectContainer(spacing: 6 * s) {
            VStack(spacing: 14 * s) {
                if notices.count > 1 {
                    list.frame(width: 520 * s)
                        .padding(.horizontal, 24 * s).padding(.vertical, 12 * s)
                        .glassEffect(.regular, in: .rect(cornerRadius: 28 * s))
                } else if let latest {
                    switch template.picture {
                    case .agentLogo:
                        picture(latest, logo: 46, image: 46, maxWidth: 46)
                            .padding(22 * s)
                            .glassEffect(.regular, in: .circle)
                    case .image:
                        picture(latest, logo: 46, image: 140, maxWidth: 480)
                            .padding(12 * s)
                            .glassEffect(.regular, in: .rect(cornerRadius: 22 * s))
                    case .none: EmptyView()
                    }
                    VStack(spacing: 4 * s) {
                        Text(template.title(for: latest))
                            .font(.system(size: 28 * text, weight: .semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                        if template.showsProject, let project = latest.project {
                            Text(project).font(.system(size: 15 * text, weight: .medium)).opacity(0.7).lineLimit(1)
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: 560 * s)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 30 * s)
                    .padding(.vertical, 16 * s)
                    .glassEffect(.regular, in: .rect(cornerRadius: 30 * s))
                }
                Text("Click or press Esc to close")
                    .font(.system(size: 11 * s, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 12 * s)
                    .padding(.vertical, 6 * s)
                    .glassEffect(.regular, in: .capsule)
            }
        }
    }

    private var terminal: some View {
        let accent: Color = if case .color(let palette) = template.background, palette != .black, palette != .midnight {
            palette == .terminal ? palette.ink : palette.colors[0]
        } else {
            Color(red: 0.36, green: 1, blue: 0.56)
        }
        let window = RoundedRectangle(cornerRadius: 12 * s, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                HStack(spacing: 8 * s) {
                    ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18),
                             Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) { Circle().fill($0).frame(width: 12 * s) }
                    Spacer()
                }
                Text(verbatim: "\(latest?.project ?? "agent-notify") — zsh")
                    .font(.system(size: 12 * s, weight: .medium)).opacity(0.5).lineLimit(1)
            }
            .padding(.horizontal, 14 * s)
            .frame(height: 32 * s)
            .background(.white.opacity(0.05))
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            VStack(alignment: .leading, spacing: 6 * s) {
                ForEach(Array(notices.suffix(4).enumerated()), id: \.offset) { _, notice in
                    HStack(spacing: 8 * s) {
                        Text(verbatim: "~/\(notice.project ?? "")").foregroundStyle(Color(red: 0.45, green: 0.7, blue: 1))
                        Text(verbatim: "❯").foregroundStyle(accent)
                        Text(verbatim: notice.agent.flatMap(Agent.named)?.id ?? "agent").opacity(0.6)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8 * s) {
                        Text(verbatim: notice.event == .permission ? "?" : "✓")
                            .fontWeight(.bold)
                            .foregroundStyle(notice.event == .permission ? Color.yellow : accent)
                        Text(template.title(for: notice)).lineLimit(2)
                    }
                    .padding(.bottom, 8 * s)
                }
                HStack(spacing: 8 * s) {
                    Text(verbatim: "❯").foregroundStyle(accent)
                    Rectangle().fill(accent.opacity(0.85)).frame(width: 9 * text, height: 17 * text)
                    Spacer()
                    Text("Click or press Esc to close").font(.system(size: 11 * s)).opacity(0.35)
                }
            }
            .font(.system(size: 15 * text))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 20 * s)
            .padding(.vertical, 18 * s)
        }
        .frame(width: 540 * s, alignment: .leading)
        .background(window.fill(Color(red: 0.06, green: 0.07, blue: 0.08).opacity(0.97)))
        .clipShape(window)
        .overlay(window.strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.45), radius: 30 * s, y: 14 * s)
        .padding(60 * s)
    }

    private var island: some View {
        HStack(spacing: 10 * s) {
            if let latest {
                picture(latest, logo: 20, image: 24, maxWidth: 80)
                Text(template.title(for: latest)).font(.system(size: 14 * text, weight: .semibold)).lineLimit(1)
                if template.showsProject, let project = latest.project {
                    Text(project).font(.system(size: 13 * text)).opacity(0.6).lineLimit(1)
                }
            }
            if notices.count > 1 {
                Text("+\(notices.count - 1)")
                    .font(.system(size: 11 * s, weight: .bold))
                    .padding(.horizontal, 6 * s).padding(.vertical, 2 * s)
                    .background(Capsule().fill(.white.opacity(0.2)))
            }
        }
        .foregroundStyle(ink)
        .padding(.leading, 14 * s)
        .padding(.trailing, 18 * s)
        .padding(.vertical, 10 * s)
        .frame(minWidth: 240 * s)
        .background {
            switch template.background {
            case .glass: EffectBackdrop(shape: .rounded(100 * s), withinWindow: preview)
            case .none: EmptyView()
            default: fill(RoundedRectangle(cornerRadius: 100 * s, style: .continuous))
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 12 * s, y: 4 * s)
        .padding(.horizontal, 20 * s)
        .padding(.vertical, 14 * s)
    }

    private var cinematic: some View {
        VStack(spacing: 16 * s) {
            if let latest {
                picture(latest, logo: 54, image: 120, maxWidth: 600)
                Text(template.title(for: latest).uppercased())
                    .font(.system(size: 52 * text, weight: .light))
                    .tracking(9 * text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .foregroundStyle(titleStyle)
                if template.showsProject, let project = latest.project {
                    Text(project.uppercased()).font(.system(size: 15 * text, weight: .medium)).tracking(5 * text).opacity(0.7)
                }
            }
            more(1, size: 13)
            Text("Click or press Esc to close").font(.system(size: 11 * s)).opacity(0.5)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 8 * s, y: 2 * s)
        .padding(.horizontal, 80 * s)
        .padding(.vertical, 90 * s)
        .frame(width: screenWidth)
        .background { band }
    }

    private var titleStyle: AnyShapeStyle {
        if case .color(let palette) = template.background {
            return AnyShapeStyle(LinearGradient(colors: palette.colors, startPoint: .leading, endPoint: .trailing))
        }
        return AnyShapeStyle(.white)
    }

    @ViewBuilder private var band: some View {
        let fade = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3),
                                          .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                                  startPoint: .top, endPoint: .bottom)
        switch template.background {
        case .glass, .liquidGlass: EffectBackdrop(shape: .band, withinWindow: preview)
        case .color: Rectangle().fill(.black.opacity(0.82)).mask(fade)
        case .image(let file):
            if let image = ImageCache.shared.image(file) {
                Image(nsImage: image).resizable().scaledToFill()
                    .overlay(.black.opacity(0.35)).clipped().mask(fade)
            }
        case .none: EmptyView()
        }
    }

    @ViewBuilder
    private func picture(_ notice: NoticeRequest, logo: CGFloat, image: CGFloat, maxWidth: CGFloat) -> some View {
        switch template.picture {
        case .agentLogo:
            AgentIcon(agent: notice.agent, path: notice.iconPath, size: logo * s * template.pictureScale,
                      colored: template.colorLogo)
        case .image(let file):
            if let picture = ImageCache.shared.image(file) {
                Image(nsImage: picture).resizable().scaledToFit()
                    .frame(maxWidth: maxWidth * s, maxHeight: image * s * template.pictureScale)
                    .clipShape(RoundedRectangle(cornerRadius: 8 * s, style: .continuous))
            }
        case .none: EmptyView()
        }
    }

    @ViewBuilder
    private func fill(_ shape: RoundedRectangle) -> some View {
        switch template.background {
        case .liquidGlass:
            if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                EffectBackdrop(shape: .rounded(shape.cornerSize.width), withinWindow: preview)
            }
        case .color(let palette): shape.fill(palette.gradient)
        case .image(let file):
            if let image = ImageCache.shared.image(file) {
                Image(nsImage: image).resizable().scaledToFill().overlay(.black.opacity(0.3)).clipShape(shape)
            } else {
                shape.fill(.gray)
            }
        default: EmptyView()
        }
    }

    @ViewBuilder private func more(_ visible: Int, size: CGFloat) -> some View {
        if notices.count > visible {
            Text("+\(notices.count - visible) more").font(.system(size: size * s)).opacity(0.7).padding(.top, 6 * s)
        }
    }
}

private func * (size: CGSize, factor: CGFloat) -> CGSize {
    CGSize(width: size.width * factor, height: size.height * factor)
}

struct EffectBackdrop: NSViewRepresentable {
    enum Shape: Equatable {
        case feather(CGSize, blur: CGFloat)
        case rounded(CGFloat)
        case band
    }

    let shape: Shape
    let withinWindow: Bool

    func makeNSView(context: Context) -> ShapedEffectView {
        let view = ShapedEffectView()
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: ShapedEffectView, context: Context) {
        view.blendingMode = withinWindow ? .withinWindow : .behindWindow
        view.material = if case .feather = shape { .underWindowBackground } else { .hudWindow }
        view.shape = shape
    }
}

final class ShapedEffectView: NSVisualEffectView {
    var shape: EffectBackdrop.Shape = .band {
        didSet { if shape != oldValue { maskSize = .zero; needsLayout = true } }
    }
    private var maskSize = NSSize.zero

    override func layout() {
        super.layout()
        guard bounds.size != maskSize, bounds.width > 0, bounds.height > 0 else { return }
        maskSize = bounds.size
        maskImage = Self.mask(shape, size: bounds.size)
    }

    private static func mask(_ shape: EffectBackdrop.Shape, size: NSSize) -> NSImage {
        switch shape {
        case .rounded(let radius):
            return NSImage(size: size, flipped: false) { rect in
                let radius = min(radius, rect.height / 2, rect.width / 2)
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
                return true
            }
        case .band:
            return NSImage(size: size, flipped: false) { rect in
                let clear = NSColor.black.withAlphaComponent(0)
                NSGradient(colorsAndLocations: (clear, 0), (.black, 0.3), (.black, 0.7), (clear, 1))?.draw(in: rect, angle: 90)
                return true
            }
        case .feather(let inset, let blur):
            return feather(size: size, core: NSRect(origin: .zero, size: size).insetBy(dx: inset.width, dy: inset.height),
                           blur: blur)
        }
    }

    private static func feather(size: NSSize, core: NSRect, blur: CGFloat) -> NSImage {
        let image = NSImage(size: size)
        let scale: CGFloat = 2
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        context.scaleBy(x: scale, y: scale)
        let radius = max(0, min(core.height, core.width) / 2)
        context.setFillColor(NSColor.white.withAlphaComponent(0.8).cgColor)
        context.addPath(CGPath(roundedRect: core, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
        guard let base = context.makeImage() else { return image }
        let extent = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        let blurred = CIImage(cgImage: base).clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blur * scale])
            .cropped(to: extent)
        guard let output = CIContext().createCGImage(blurred, from: extent) else { return image }
        return NSImage(cgImage: output, size: size)
    }
}

struct AgentIcon: View {
    let agent: String?
    var path: String?
    let size: CGFloat
    var colored = false

    var body: some View {
        if let image = userImage {
            Image(nsImage: image).resizable().scaledToFit().frame(width: size, height: size)
        } else if colored, let id = agent.flatMap(Agent.named)?.id, let image = NSImage(named: "brand-\(id)") {
            Image(nsImage: image).resizable().scaledToFit().frame(width: size, height: size)
        } else if let id = agent.flatMap(Agent.named)?.id {
            Image("agent-\(id)").resizable().renderingMode(.template).scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "bell.fill").font(.system(size: size * 0.8)).frame(width: size, height: size)
        }
    }

    private var userImage: NSImage? {
        if let path, let image = NSImage(contentsOfFile: path) { return image }
        return agent.flatMap(Agent.named).flatMap { Self.customImage(for: $0.id) }
    }

    static func customImage(for agent: String) -> NSImage? {
        NSImage(contentsOf: Paths.icons.appendingPathComponent("\(agent).png"))
    }
}
