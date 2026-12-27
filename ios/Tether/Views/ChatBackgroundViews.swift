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
    var letters: Color { self == .bright ? .black.opacity(0.62) : .white.opacity(0.9) }
}

extension View {
    /// Grey on the plain page, readable on a background.
    func chatNote(_ tone: ChatTone?) -> some View {
        foregroundStyle(tone?.letters ?? Color.secondary)
            .shadow(color: tone == .dark ? .black.opacity(0.5) : .clear, radius: 2.5)
    }
}

/// A conversation's background, filling its place.
struct ChatBackdrop: View {
    let look: ChatBackground
    var moving = true

    var body: some View {
        if let scene = look.scene {
            ZStack {
                // What is there before the first picture is drawn, and where there is no Metal.
                LinearGradient(colors: scene.colors.prefix(scene.drawing == .silk ? 3 : scene.drawing == .aurora ? 2 : 6).map { Color(.displayP3, red: Double($0.x), green: Double($0.y), blue: Double($0.z)) },
                               startPoint: .top, endPoint: .bottom)
                if ChatScenes.shared != nil { MovingScene(scene: scene, moving: moving) }
            }
        } else if let i = ChatBackgrounds.shared.photo(look) {
            Color.black.overlay { Image(uiImage: i).resizable().scaledToFill() }.clipped()
        } else {
            Color(.systemBackground)
        }
    }
}

/// Behind a conversation's name, as in Messages: the person with a call button, then Info or Backgrounds.
struct ConversationPage: View {
    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss
    let address: String
    let thread: Int64
    enum Part: CaseIterable { case info, backgrounds }
    @State private var part = Part.info
    @State private var adding = false
    @State private var editing = false
    @State private var confirmBlock = false
    @Namespace private var chosen

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let key = PhoneNumber.matchKey(address)
        let contact = key.isEmpty ? nil : model.data.contacts.first { $0.phones.contains { PhoneNumber.matchKey($0.n) == key } }
        ScrollView {
            VStack(spacing: 0) {
                header(contact)
                parts.padding(.top, 20)
                switch part {
                case .info: info(contact).padding(.top, 28)
                case .backgrounds: BackgroundsPart(address: address) { dismiss() }.padding(.top, 24)
                }
            }
            .padding(.top, -42)   // the picture stands between the bar's buttons
            .padding(.bottom, 30)
        }
        .background(Color(.systemBackground))
        .accessibilityIdentifier("conversation.info")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
            ToolbarItem(placement: .navigationBarTrailing) {
                if contact != nil && part == .info { Button { editing = true } label: { Text("Edit").fontWeight(.medium) }.tint(.primary) }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $adding) { AddContactView(phone: address).environment(\.appModel, AppModel.shared).environment(\.router, Router.shared) }
        .fullScreenCover(isPresented: $editing) {
            if let contact { EditContactView(contact: contact).environment(\.appModel, AppModel.shared).environment(\.router, Router.shared) }
        }
        .confirmationDialog(model.displayName(address), isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block Contact", role: .destructive) { model.setBlocked(address, true) }
        } message: {
            Text("You will not receive phone calls or messages from people on the block list.")
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.arguments.contains("-TetherDemoBackgrounds") { part = .backgrounds } }
        #endif
    }

    private func header(_ contact: Contact?) -> some View {
        VStack(spacing: 0) {
            Avatar(name: model.name(for: address) ?? "", photo: model.photo(for: address), size: 80)
            Text(model.displayName(address)).font(.v(.title2).weight(.bold)).multilineTextAlignment(.center).lineLimit(2)
                .padding(.top, 10).padding(.horizontal, 30)
            HStack(spacing: 20) {
                round("phone.fill", "Call", on: !PhoneNumber.matchKey(address).isEmpty && model.linkState.isConnected) { model.call(address, rememberedFor: address) }
                    .accessibilityIdentifier("conversation.call")
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
    }

    private func round(_ icon: String, _ title: LocalizedStringKey, on: Bool, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 21)).foregroundStyle(on ? Color.primary : Color.secondary.opacity(0.6))
                .frame(width: 51, height: 51).background(Color(.secondarySystemBackground), in: Circle())
        }
        .buttonStyle(.plain).disabled(!on).accessibilityLabel(Text(title))
    }

    /// Info | Backgrounds: the chosen one on glass.
    private var parts: some View {
        HStack(spacing: 0) {
            ForEach(Part.allCases, id: \.self) { p in
                let on = p == part
                Button { withAnimation(.easeInOut(duration: 0.2)) { part = p } } label: {
                    Text(p == .info ? "Info" : "Backgrounds").font(.system(size: 16.5, weight: on ? .bold : .medium))
                        .foregroundStyle(on ? Color.primary : Color.secondary)
                        .padding(.horizontal, 13).frame(height: 36)
                        .background { if on { Capsule().fill(Color(.secondarySystemBackground)).overlay { Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1) }.matchedGeometryEffect(id: "chosen", in: chosen) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(p == .info ? "conversation.part.info" : "conversation.part.backgrounds")
            }
        }
    }

    // MARK: Info

    private func box<V: View>(@ViewBuilder _ rows: () -> V) -> some View {
        VStack(spacing: 0, content: rows).padding(.horizontal, 20)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 20)
    }

    private func row(_ title: LocalizedStringKey, color: Color = .accentColor, act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(title).foregroundStyle(color).frame(maxWidth: .infinity, minHeight: 53, alignment: .leading).contentShape(Rectangle()) }
            .buttonStyle(.plain)
    }

    @ViewBuilder private func info(_ contact: Contact?) -> some View {
        let key = PhoneNumber.matchKey(address)
        VStack(spacing: 20) {
            if !key.isEmpty {
                let phones = contact?.phones ?? [Phone(n: address)]
                box {
                    ForEach(Array(phones.enumerated()), id: \.offset) { i, p in
                        if i > 0 { Divider() }
                        Button { model.call(p.n, rememberedFor: p.n) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text("phone").font(.v(.subheadline)).foregroundStyle(.secondary)
                                        if phones.count > 1 && PhoneNumber.matchKey(p.n) == key {
                                            Text("RECENT").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color(.systemBackground))
                                                .padding(.horizontal, 4).padding(.vertical, 1.5).background(Color.secondary, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                        }
                                    }
                                    Text(model.formatted(p.n)).environment(\.layoutDirection, .leftToRight)
                                }
                                Spacer()
                                Image(systemName: "phone.fill").font(.system(size: 17)).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 72).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(!model.linkState.isConnected)
                    }
                }
            }
            if contact != nil {
                box {
                    NavigationLink { CallerCard(number: address, leave: { dismiss() }) } label: {
                        HStack {
                            Text("Contact Card")
                            Spacer()
                            Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 53).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("conversation.card")
                }
            } else if !key.isEmpty {
                box { row("Create New Contact") { adding = true }.disabled(!model.linkState.isConnected) }
            }
            box {
                Toggle("Hide Alerts", isOn: Binding(get: { model.isMuted(thread) }, set: { model.setMuted(thread, $0) })).frame(minHeight: 53)
                Divider()
                Toggle("Pin Conversation", isOn: Binding(get: { model.isPinned(address) }, set: { model.setPinned(address, $0) })).frame(minHeight: 53)
            }
            box {
                if model.isBlocked(address) {
                    row("Unblock Contact") { model.setBlocked(address, false) }
                } else {
                    row("Block Contact", color: .red) { confirmBlock = true }
                }
            }
            .disabled(!model.linkState.isConnected)
        }
        .font(.v(.body))
    }
}

/// Backgrounds: None, Photo, Color, Sky, Water and Aurora as circles, the one in use in a blue ring, and suggestions below.
struct BackgroundsPart: View {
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
    private static let suggestions = [ChatBackground(kind: .aurora, style: 1), ChatBackground(kind: .color, style: 1), ChatBackground(kind: .sky, style: 2), ChatBackground(kind: .water, style: 0),
                                      ChatBackground(kind: .color, style: 2), ChatBackground(kind: .sky, style: 1), ChatBackground(kind: .water, style: 3), ChatBackground(kind: .sky, style: 0),
                                      ChatBackground(kind: .aurora, style: 2), ChatBackground(kind: .color, style: 3)]

    var body: some View {
        let wide = UIScreen.main.bounds.width, step = min(105.7, (wide - 18) / 4)
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 18) {
                HStack(spacing: 0) { none(step); photo(step); kind(.color, step); kind(.sky, step) }
                HStack(spacing: 0) { kind(.water, step); kind(.aurora, step) }
            }
            .frame(maxWidth: .infinity)
            Text("Suggestions").font(.v(.title2).weight(.bold)).padding(.horizontal, 18).padding(.top, 34).padding(.bottom, 10)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                ForEach(Array(Self.suggestions.enumerated()), id: \.offset) { i, look in
                    Button { trying = Trying(look: look, photo: nil) } label: {
                        Color.clear.aspectRatio(0.75, contentMode: .fit).overlay { SceneThumb(look: look, width: 480, height: 640) }
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey(ChatBackground.styles(look.kind)[look.style]))).accessibilityIdentifier("background.suggestion.\(i)")
                }
            }
            .padding(.horizontal, 17)
            JustifiedText("Only you see the background: text messages do not carry one.")
                .font(.v(.footnote)).foregroundStyle(.secondary).padding(20)
        }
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
            BackgroundPreview(address: address, look: t.look, photo: t.photo) { look, picture in
                store.set(look, picture: picture, for: address)
                trying = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { done() }
            } cancel: { trying = nil }
            .environment(\.appModel, AppModel.shared)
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
        switch k {
        case .photo: "Photo"
        case .color: "Color"
        case .sky: "Sky"
        case .water: "Water"
        case .aurora: "Aurora"
        }
    }

    private func none(_ step: CGFloat) -> some View {
        circle("None", id: "none", on: now == nil, step) { Color(.secondarySystemBackground) } act: { store.set(nil, for: address); done() }
    }

    private func photo(_ step: CGFloat) -> some View {
        circle("Photo", id: "photo", on: now?.kind == .photo, step) {
            if let now, now.kind == .photo { ChatBackdrop(look: now) } else {
                ZStack {
                    Color(.secondarySystemBackground)
                    if opening { ProgressView() } else { Image(systemName: "photo.on.rectangle").font(.system(size: 29)).foregroundStyle(.secondary) }
                }
            }
        } act: { picking = true }
    }

    private func kind(_ k: ChatBackground.Kind, _ step: CGFloat) -> some View {
        let look = now?.kind == k ? now! : ChatBackground(kind: k)
        return circle(Self.title(k), id: k.rawValue, on: now?.kind == k, step) { SceneThumb(look: look, width: 300, height: 300) } act: { trying = Trying(look: look, photo: nil) }
    }

    private func circle<V: View>(_ title: LocalizedStringKey, id: String, on: Bool, _ step: CGFloat, @ViewBuilder _ picture: () -> V, act: @escaping () -> Void) -> some View {
        let size = step * 0.842
        return Button(action: act) {
            VStack(spacing: 11) {
                picture().frame(width: size, height: size).clipShape(Circle())
                    .overlay { if on { Circle().strokeBorder(Color.blue, lineWidth: 3).padding(-4.5) } }
                    .overlay(alignment: .bottomTrailing) {
                        if on {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(.systemBackground))
                                .frame(width: 24, height: 24).background(Color.blue, in: Circle())
                                .overlay { Circle().strokeBorder(Color(.systemBackground), lineWidth: 3).padding(-3) }
                        }
                    }
                Text(title).font(.v(.footnote)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(width: step)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title)).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("background.\(id)")
    }
}

/// A scene as one picture: the page has many of them.
private struct SceneThumb: View {
    let look: ChatBackground
    let width, height: Int
    @State private var picture: UIImage?

    var body: some View {
        ZStack {
            if let c = look.scene?.colors { LinearGradient(colors: c.prefix(2).map { Color(.displayP3, red: Double($0.x), green: Double($0.y), blue: Double($0.z)) }, startPoint: .top, endPoint: .bottom) }
            if let picture { Image(uiImage: picture).resizable().scaledToFill() }
        }
        .task(id: look) {
            guard let scene = look.scene else { picture = nil; return }
            let (w, h) = (width, height)
            picture = await Task.detached(priority: .userInitiated) { ChatScenes.shared?.thumb(scene, width: w, height: h) }.value
        }
    }
}

/// A background on the whole screen before it is set, as in Messages: a swipe goes through its styles, the blue tick takes it.
struct BackgroundPreview: View {
    @Environment(\.appModel) private var model
    let address: String
    @State var look: ChatBackground
    /// Photo: the one that was chosen.
    let photo: UIImage?
    let take: (ChatBackground, UIImage?) -> Void
    let cancel: () -> Void

    /// Photo: the part of it on the screen, the photo in its style, the colour of the two coloured styles.
    @State private var frame = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var styled: UIImage?
    @State private var tint = Color.p3(96, 158, 246)
    @State private var taking = false
    @Environment(\.colorScheme) private var scheme

    private var styles: [String] { ChatBackground.styles(look.kind) }
    private var tone: ChatTone { ChatTone(look) }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        GeometryReader { g in
            // It lies under the clock too, so it is told nothing of the safe area: the window knows it.
            let safe = Self.window, size = g.size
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
                VStack(spacing: 0) {
                    top.padding(.top, safe.top)
                    sample.padding(.top, 26).allowsHitTesting(false)
                    Spacer(minLength: 0)
                    bottom.padding(.bottom, 54)
                }
                .frame(width: size.width, height: size.height)
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .onAppear { if let photo { frame = ChatPhoto.middle(photo.size, aspect: size.width / size.height) } }
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .environment(\.layoutDirection, .leftToRight)
        .task(id: PhotoWish(style: look.style, tint: tint.p3Numbers)) { await restyle() }
    }

    private static var window: UIEdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first { $0.isKeyWindow }?.safeAreaInsets ?? scenes.first?.windows.first?.safeAreaInsets ?? .zero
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

    private func accept() {
        guard let photo else { take(look, nil); return }
        taking = true
        let shown = styled ?? photo, part = frame
        Task {
            let cut = await Task.detached(priority: .userInitiated) { () -> (UIImage, Bool) in
                let i = shown.part(part, aspect: (part.width * shown.size.width) / max(part.height * shown.size.height, 1), width: 1320)
                return (i, ChatPhoto.isBright(i))
            }.value
            var l = look
            l.bright = cut.1
            take(l, cut.0)
        }
    }

    /// The cross, the person, the blue tick.
    private var top: some View {
        ZStack(alignment: .top) {
            VStack(spacing: -5) {
                Avatar(name: model.name(for: address) ?? "", photo: model.photo(for: address), size: 60).zIndex(1)
                Text(model.displayName(address)).font(.v(.subheadline).weight(.semibold)).lineLimit(1)
                    .padding(.horizontal, 14).frame(height: 34).glass(in: Capsule())
            }
            .frame(maxWidth: 240)
            HStack {
                Button(action: cancel) { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).glass(in: Circle()).contentShape(Circle()) }
                    .accessibilityLabel(Text("Cancel")).accessibilityIdentifier("background.cancel")
                Spacer()
                Button(action: accept) {
                    Image(systemName: "checkmark").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 44, height: 44).background(Color.blue, in: Circle()).contentShape(Circle())
                }
                .disabled(taking).accessibilityLabel(Text("Done")).accessibilityIdentifier("background.set")
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 20)
    }

    /// Empty bubbles, to see how they stand on it.
    private var sample: some View {
        VStack(spacing: 3) {
            bubble(224, 65, mine: true).padding(.bottom, 24)
            bubble(84, 43, mine: false).padding(.bottom, 27)
            bubble(168, 43, mine: false, tail: false)
            bubble(252, 65, mine: false).padding(.bottom, 24)
            bubble(252, 65, mine: true)
        }
        .padding(.horizontal, 20)
        .accessibilityHidden(true)
    }

    private func bubble(_ w: CGFloat, _ h: CGFloat, mine: Bool, tail: Bool = true) -> some View {
        BubbleFace(mine: mine, onRight: mine, tail: tail, tone: tone, scheme: scheme).frame(width: w, height: h).frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    /// The style's name with a dot for each, and the two colours of Color.
    private var bottom: some View {
        VStack(spacing: 22) {
            ZStack {
                Text(LocalizedStringKey(styles.indices.contains(look.style) ? styles[look.style] : "")).font(.system(size: 20, weight: .bold)).lineLimit(1)
                    .shadow(color: .black.opacity(0.28), radius: 5)
                    .accessibilityIdentifier("background.style")
                if look.kind == .color {
                    HStack {
                        well(half(0)).accessibilityLabel(Text("First color")).accessibilityIdentifier("background.first")
                        Spacer()
                        well(half(1)).accessibilityLabel(Text("Second color")).accessibilityIdentifier("background.second")
                    }
                    .padding(.horizontal, 53)
                } else if look.kind == .photo && look.style >= 2 {
                    HStack { Spacer(); well($tint).accessibilityLabel(Text("Color")).accessibilityIdentifier("background.tint") }.padding(.horizontal, 53)
                }
            }
            HStack(spacing: 10) {
                ForEach(styles.indices, id: \.self) { i in
                    Circle().fill(.white.opacity(i == look.style ? 1 : 0.45)).frame(width: 9, height: 9).contentShape(Rectangle().inset(by: -8))
                        .onTapGesture { withAnimation { look.style = i } }
                        .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel(Text(LocalizedStringKey(styles[i]))).accessibilityIdentifier("background.dot.\(i)")
                }
            }
            .shadow(color: .black.opacity(0.25), radius: 4)
        }
        .foregroundStyle(.white)
    }

    /// A colour in a white ring; the system's own colour well lies under it and takes the tap.
    private func well(_ color: Binding<Color>) -> some View {
        ColorPicker("", selection: color, supportsOpacity: false).labelsHidden().scaleEffect(1.15).frame(width: 34, height: 34)
            .overlay { Circle().fill(color.wrappedValue).overlay { Circle().strokeBorder(.white, lineWidth: 3) }.allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.2), radius: 4)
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

/// A bubble's shape in its colour: full on the plain page; on a background the other side's is like smoked glass with a thin
/// light edge, one's own a little lighter than the page.
struct BubbleFace: View {
    let mine: Bool
    let onRight: Bool
    let tail: Bool
    let tone: ChatTone?
    let scheme: ColorScheme

    var body: some View {
        let shape = BubbleShape(mine: onRight, tail: tail)
        shape.fill(mine ? Color.green.opacity(tone == nil ? 1 : 0.93) : Bubble.incoming(tone, scheme))
            .overlay { if !mine && tone == .dark && scheme == .dark { shape.stroke(.white.opacity(0.2), lineWidth: 0.7) } }
    }
}
