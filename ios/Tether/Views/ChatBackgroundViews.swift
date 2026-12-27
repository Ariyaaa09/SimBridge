import Perception
import PhotosUI
import SwiftUI
import TetherCore

/// What lies behind the bubbles; nil on the plain page.
enum ChatTone { case bright, dark }

private struct ChatToneKey: EnvironmentKey { static let defaultValue: ChatTone? = nil }

extension EnvironmentValues {
    var chatTone: ChatTone? {
        get { self[ChatToneKey.self] }
        set { self[ChatToneKey.self] = newValue }
    }
}

extension ChatTone {
    init(_ b: ChatBackground) { self = b.isBright ? .bright : .dark }
    /// The small letters between the bubbles.
    var letters: Color { self == .bright ? .black.opacity(0.62) : .white.opacity(0.86) }
}

extension View {
    /// Grey on the plain page, readable on a background.
    func chatNote(_ tone: ChatTone?) -> some View {
        foregroundStyle(tone?.letters ?? Color.secondary)
            .shadow(color: tone == .dark ? .black.opacity(0.35) : .clear, radius: 3)
    }
}

/// A conversation's background, filling its place.
struct ChatBackdrop: View {
    let look: ChatBackground
    var moving = true
    /// The photo while it is being chosen.
    var picture: UIImage?

    var body: some View {
        switch look.kind {
        case .photo:
            if let i = picture ?? ChatBackgrounds.shared.photo(look) {
                Color.black.overlay { Image(uiImage: i).resizable().scaledToFill() }.clipped()
            } else { Color(.systemBackground) }
        case .color:
            let p = look.pair
            LinearGradient(colors: [.p3(p[0][0], p[0][1], p[0][2]), .p3(p[1][0], p[1][1], p[1][2])], startPoint: .top, endPoint: .bottom)
        case .sky, .water, .aurora:
            if let scene = look.scene {
                ZStack {
                    LinearGradient(colors: scene.colors.prefix(scene.kind == .aurora ? 2 : 4).map(Color.hex), startPoint: .top, endPoint: .bottom)
                    if ChatScenes.shared != nil { MovingScene(scene: scene, moving: moving) }
                }
            }
        }
    }
}

private extension Color {
    static func hex(_ v: Int) -> Color { .p3(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255)) }
}

/// Behind a conversation's name: the person's card, and the backgrounds.
struct ConversationSheet: View {
    @Environment(\.dismiss) private var dismiss
    let address: String
    enum Page { case info, backgrounds }
    @State private var page = Page.info

    var body: some View {
        NavigationStack {
            Group {
                switch page {
                case .info: CallerCard(number: address, leave: { dismiss() })
                case .backgrounds: BackgroundsPage(address: address) { dismiss() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Done").fontWeight(.medium).foregroundStyle(page == .info ? Color.white : Color.primary) }
                }
                ToolbarItem(placement: .principal) {
                    Picker("", selection: $page) {
                        Text("Info").tag(Page.info)
                        Text("Backgrounds").tag(Page.backgrounds)
                    }
                    .pickerStyle(.segmented).frame(width: 210)
                    .accessibilityIdentifier("conversation.page")
                }
            }
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.arguments.contains("-TetherDemoBackgrounds") { page = .backgrounds } }
        #endif
    }
}

/// Backgrounds: None, Photo, Color, Sky, Water and Aurora as small pages; the one in use has a tick.
struct BackgroundsPage: View {
    @ObservedObject private var store = ChatBackgrounds.shared
    let address: String
    /// Back to the conversation, to see it.
    let done: () -> Void

    private struct Trying: Identifiable { let look: ChatBackground; let photo: UIImage?; let id = UUID() }
    @State private var trying: Trying?
    @State private var picking = false
    @State private var item: PhotosPickerItem?
    @State private var opening = false
    @State private var failed = false

    private var now: ChatBackground? { store.of(address) }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 20) {
                tile("None", id: "none", on: now == nil) {
                    ZStack {
                        Color(.secondarySystemBackground)
                        Image(systemName: "nosign").font(.system(size: 30, weight: .regular)).foregroundStyle(.secondary)
                    }
                } act: { store.set(nil, for: address); done() }
                tile("Photo", id: "photo", on: now?.kind == .photo) {
                    if let now, now.kind == .photo { ChatBackdrop(look: now) } else {
                        ZStack {
                            LinearGradient(colors: [Color(.systemGray4), Color(.systemGray5)], startPoint: .top, endPoint: .bottom)
                            if opening { ProgressView() } else { Image(systemName: "photo.on.rectangle.angled").font(.system(size: 30)).foregroundStyle(.secondary) }
                        }
                    }
                } act: { picking = true }
                ForEach([ChatBackground.Kind.color, .sky, .water, .aurora]) { k in
                    let look = now?.kind == k ? now! : ChatBackground(kind: k)
                    tile(Self.title(k), id: k.rawValue, on: now?.kind == k) { SceneThumb(look: look) } act: { trying = Trying(look: look, photo: nil) }
                }
            }
            .padding(.horizontal, 20).padding(.top, 18)
            JustifiedText("Only you see the background: text messages do not carry one.")
                .font(.v(.footnote)).foregroundStyle(.secondary).padding(20)
        }
        .background(Color(.systemBackground))
        .accessibilityIdentifier("backgrounds.page")
        .photosPicker(isPresented: $picking, selection: $item, matching: .images)
        .onChangeCompat(of: item) { chosen in
            guard let chosen else { return }
            item = nil; opening = true
            Task {
                let data = try? await chosen.loadTransferable(type: Data.self)
                let photo = await Task.detached(priority: .userInitiated) { data.flatMap(ChatPhoto.open) }.value
                opening = false
                if let photo { trying = Trying(look: ChatBackground(kind: .photo), photo: photo) } else { failed = true }
            }
        }
        .alert("This photo could not be opened", isPresented: $failed) { Button("OK") {} }
        .fullScreenCover(item: $trying) { t in
            BackgroundPreview(look: t.look, photo: t.photo) { look, picture in
                store.set(look, picture: picture, for: address)
                trying = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { done() }
            } cancel: { trying = nil }
        }
        #if DEBUG
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-TetherDemoTry"), i + 1 < args.count, let k = ChatBackground.Kind(rawValue: args[i + 1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { trying = Trying(look: ChatBackground(kind: k), photo: k == .photo ? PhotoShot.demo.original : nil) }
            }
        }
        #endif
    }

    static func title(_ k: ChatBackground.Kind) -> LocalizedStringKey {
        switch k { case .photo: "Photo"; case .color: "Color"; case .sky: "Sky"; case .water: "Water"; case .aurora: "Aurora" }
    }

    private func tile<V: View>(_ title: LocalizedStringKey, id: String, on: Bool, @ViewBuilder _ picture: () -> V, act: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button(action: act) {
            VStack(spacing: 8) {
                Color.clear.aspectRatio(0.62, contentMode: .fit).overlay { picture() }.clipShape(shape)
                    .overlay { shape.strokeBorder(on ? Color.blue : Color.primary.opacity(0.1), lineWidth: on ? 3 : 1) }
                    .overlay(alignment: .bottomTrailing) {
                        if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(.white, Color.blue).padding(9) }
                    }
                Text(title).font(.v(.subheadline)).foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title)).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("background.\(id)")
    }
}

/// A scene as one picture: the page has several of them.
private struct SceneThumb: View {
    let look: ChatBackground
    @State private var picture: UIImage?

    var body: some View {
        ZStack {
            if let picture { Image(uiImage: picture).resizable().scaledToFill() } else { ChatBackdrop(look: look, moving: false) }
        }
        .task(id: look) {
            guard let scene = look.scene else { picture = nil; return }
            picture = await Task.detached(priority: .userInitiated) { ChatScenes.shared?.still(scene, width: 330, height: 532) }.value
        }
    }
}

/// A background on the whole screen before it is set: a swipe goes through its styles, the tick takes it.
struct BackgroundPreview: View {
    @State var look: ChatBackground
    /// Photo: the one that was chosen.
    let photo: UIImage?
    let take: (ChatBackground, UIImage?) -> Void
    let cancel: () -> Void

    /// Photo: the part of it on the screen, its styles as they get ready, the colour of the two coloured ones.
    @State private var frame = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var styled: UIImage?
    @State private var tint = Color.p3(96, 158, 246)
    @State private var taking = false
    @Environment(\.colorScheme) private var scheme

    private var styles: [String] {
        switch look.kind {
        case .photo: ChatPhoto.styles
        case .color: ChatBackground.pairs.map(\.name)
        default: ChatBackground.scenes[look.kind]?.map(\.name) ?? []
        }
    }
    private var tone: ChatTone { look.kind == .photo ? (look.bright == true ? .bright : .dark) : ChatTone(look) }

    var body: some View {
        GeometryReader { g in
            let size = CGSize(width: g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom)
            ZStack {
                Group {
                    if let photo {
                        PhotoFramer(image: styled ?? photo, frame: $frame).accessibilityIdentifier("background.framer")
                    } else {
                        TabView(selection: $look.style) {
                            ForEach(styles.indices, id: \.self) { i in
                                ChatBackdrop(look: at(i), moving: i == look.style).frame(width: size.width, height: size.height).ignoresSafeArea().tag(i)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .accessibilityIdentifier("background.pages")
                    }
                }
                .frame(width: size.width, height: size.height)
                .ignoresSafeArea()
                sample.padding(.horizontal, 18).frame(maxHeight: .infinity, alignment: .center).allowsHitTesting(false)
            }
            .frame(width: size.width, height: size.height).ignoresSafeArea()
            .overlay(alignment: .top) { bar.padding(.top, g.safeAreaInsets.top + 6).ignoresSafeArea() }
            .overlay(alignment: .bottom) { bottom.padding(.bottom, max(g.safeAreaInsets.bottom, 16) + 8).ignoresSafeArea() }
            .onAppear { if let photo { frame = ChatPhoto.middle(photo.size, aspect: size.width / size.height) } }
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, .leftToRight)
        .task(id: PhotoWish(style: look.style, tint: tint.p3Numbers)) { await restyle() }
        .onChangeCompat(of: look.style) { _ in if look.kind == .color { look.colors = nil } }
    }

    private struct PhotoWish: Hashable { let style: Int; let tint: [Double] }

    /// The same look in another style; Color's own colours belong to the style they were chosen on.
    private func at(_ i: Int) -> ChatBackground {
        var l = look
        l.style = i
        if i != look.style { l.colors = nil }
        return l
    }

    private func restyle() async {
        guard let photo else { return }
        let style = look.style, color = tint.p3Numbers
        let made = await Task.detached(priority: .userInitiated) { () -> (UIImage, Bool) in
            let i = ChatPhoto.styled(photo, style, color)
            return (i, ChatPhoto.isBright(i))
        }.value
        guard !Task.isCancelled else { return }
        styled = made.0; look.bright = made.1
    }

    private var bar: some View {
        HStack {
            Button(action: cancel) { round("xmark") }.accessibilityLabel(Text("Cancel")).accessibilityIdentifier("background.cancel")
            Spacer()
            Button(action: accept) { round("checkmark") }.disabled(taking).accessibilityLabel(Text("Done")).accessibilityIdentifier("background.set")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
    }

    private func round(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.primary).frame(width: 46, height: 46).glass(in: Circle()).contentShape(Circle())
    }

    private func accept() {
        guard let photo else { take(look, nil); return }
        taking = true
        let shown = styled ?? photo, part = frame
        Task {
            let cut = await Task.detached(priority: .userInitiated) { () -> (UIImage, Bool) in
                let i = shown.part(part, aspect: (part.width * shown.size.width) / max(part.height * shown.size.height, 1), width: 1320)
                return (i, ChatPhoto.isBright(i))
            }.value
            look.bright = cut.1
            take(look, cut.0)
        }
    }

    /// Two bubbles, to see how they read.
    private var sample: some View {
        VStack(spacing: 8) {
            Text("Today").font(.v(.caption2).weight(.medium)).chatNote(tone)
            HStack {
                Text(look.kind == .photo ? "Move and pinch the photo to fit it." : "Swipe left or right for other styles.")
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .background(Bubble.incoming(tone, scheme), in: BubbleShape(mine: false, tail: true)).foregroundStyle(.primary)
                Spacer(minLength: 60)
            }
            HStack {
                Spacer(minLength: 60)
                Text("Looks good!").padding(.horizontal, 13).padding(.vertical, 8).foregroundStyle(.white)
                    .background(Color.green, in: BubbleShape(mine: true, tail: true))
            }
        }
    }

    private var bottom: some View {
        VStack(spacing: 14) {
            if look.kind == .color {
                HStack(spacing: 26) {
                    ColorPicker("", selection: half(0), supportsOpacity: false).labelsHidden().accessibilityLabel(Text("Top color")).accessibilityIdentifier("background.top")
                    ColorPicker("", selection: half(1), supportsOpacity: false).labelsHidden().accessibilityLabel(Text("Bottom color")).accessibilityIdentifier("background.bottom")
                }
                .padding(.horizontal, 16).padding(.vertical, 8).glass(in: Capsule())
            } else if look.kind == .photo && look.style >= 2 {
                ColorPicker("", selection: $tint, supportsOpacity: false).labelsHidden().padding(8).glass(in: Circle())
                    .accessibilityLabel(Text("Color")).accessibilityIdentifier("background.tint")
            }
            HStack(spacing: 14) {
                step(-1, "chevron.left")
                Text(LocalizedStringKey(styles.indices.contains(look.style) ? styles[look.style] : "")).font(.v(.headline)).lineLimit(1).frame(minWidth: 120)
                    .accessibilityIdentifier("background.style")
                step(1, "chevron.right")
            }
            .padding(.horizontal, 6).frame(height: 46).glass(in: Capsule())
            HStack(spacing: 8) {
                ForEach(styles.indices, id: \.self) { i in Circle().fill(tone.letters.opacity(i == look.style ? 1 : 0.4)).frame(width: 7, height: 7) }
            }
            .accessibilityHidden(true)
        }
        .foregroundStyle(.primary)
    }

    private func step(_ by: Int, _ icon: String) -> some View {
        let to = look.style + by, there = styles.indices.contains(to)
        return Button { withAnimation { look.style = to } } label: {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 38, height: 38).contentShape(Circle())
        }
        .buttonStyle(.plain).disabled(!there).opacity(there ? 1 : 0.3)
        .accessibilityLabel(Text(by < 0 ? "Previous" : "Next")).accessibilityIdentifier(by < 0 ? "background.previous" : "background.next")
    }

    /// One of Color's two colours.
    private func half(_ i: Int) -> Binding<Color> {
        Binding(get: { let c = look.pair[i]; return .p3(c[0], c[1], c[2]) }, set: { new in
            var p = look.pair
            p[i] = new.p3Numbers
            look.colors = p
        })
    }
}

private extension Color {
    /// 0…255 in Display P3.
    var p3Numbers: [Double] {
        guard let c = UIColor(self).cgColor.converted(to: PosterLayers.p3, intent: .defaultIntent, options: nil)?.components, c.count >= 3 else { return [96, 158, 246] }
        return c.prefix(3).map { (min(max(Double($0), 0), 1) * 255).rounded() }
    }
}
