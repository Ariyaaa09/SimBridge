import Perception
import PhotosUI
import SwiftUI
import TetherCore

/// The picture on a contact's edit page with Add Photo under it.
struct PictureField: View {
    @Environment(\.appModel) private var model
    let name: String
    /// What the contact has now: a picture given here, else the Android phone's photo.
    var current: PersonPicture?
    var android: String?
    @Binding var change: PictureChange?
    @State private var editing = false

    private var removed: Bool { if case .remove? = change { true } else { false } }
    private var draft: PictureDraft? { if case .set(let d)? = change { d } else { nil } }
    private var picture: PersonPicture? { draft?.picture ?? (removed ? nil : current) }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        VStack(spacing: 12.5) {
            Button { editing = true } label: {
                Group {
                    if let image = draft?.avatar ?? (removed ? nil : current.flatMap { model.photos.avatar($0.id) }) {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 175, height: 175).clipShape(Circle())
                    } else {
                        Avatar(name: name, photo: android, size: 175)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Photo"))
            Button { editing = true } label: {
                Text(picture == nil && android == nil ? "Add Photo" : "Edit").fontWeight(.bold).foregroundStyle(.primary)
                    .padding(.horizontal, 24.5).frame(height: 48)
                    .background(Color(.systemGray4), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("contact.photo")
            if picture != nil {
                Button("Remove Photo", role: .destructive) { change = current == nil ? nil : .remove }
                    .buttonStyle(.borderless).foregroundStyle(.red).padding(.top, 2)
                    .accessibilityIdentifier("contact.photo.remove")
            }
        }
        .frame(maxWidth: .infinity)
        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        .fullScreenCover(isPresented: $editing) {
            PictureEditor(name: name, picture: picture, original: draft?.original ?? current.flatMap { model.photos.original($0.id) }) { change = .set($0) }
                .environment(\.locale, Fa.locale)
        }
        #if DEBUG
        .onAppear {   // screenshots
            if ProcessInfo.processInfo.arguments.contains("-TetherDemoPicture") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { editing = true } }
        }
        #endif
    }
}

/// Choosing somebody's picture as Contacts does: a photo from the library, moved and scaled in the circle, with a tone,
/// then as avatar and as poster; or letters or an emoji on a colour.
struct PictureEditor: View {
    private enum Page: String { case choose, crop, review, poster, monogram, emoji }

    let name: String
    let picture: PersonPicture?
    let original: UIImage?
    let done: (PictureDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.choose
    @State private var shot: PhotoShot?
    /// The shot as it was before the page that changes it was opened (Cancel).
    @State private var before: PhotoShot?
    @State private var poster = false
    @State private var look = PersonPicture.Look.suggestions[0]
    @State private var picking = false
    @State private var item: PhotosPickerItem?
    @State private var loading = false
    @State private var failed = false
    @StateObject private var stage = PosterStage()
    /// The person is being looked for in a photo opened again.
    @State private var looking: Task<Void, Never>?

    private static let night = Color.p3(2, 8, 23)

    var body: some View {
        ZStack {
            switch page {
            case .choose: choose
            case .crop: crop
            case .review: review
            case .poster: posterPage
            case .monogram, .emoji: lookPage
            }
            if loading {
                ProgressView().controlSize(.large).padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .photosPicker(isPresented: $picking, selection: $item, matching: .images)
        .onChangeCompat(of: item) { chosen in if let chosen { load(chosen) } }
        .alert("This photo could not be opened", isPresented: $failed) { Button("OK") {} }
        .onAppear(perform: start)
        .onChangeCompat(of: shot?.photo.design) { _ in drawPoster() }
        .onChangeCompat(of: shot?.photo.tone) { _ in drawPoster() }
    }

    /// The poster under Poster, before Customize was opened.
    private func drawPoster() { if page != .poster, let shot, let d = shot.photo.design { stage.show(shot, designs: [d]) } }

    private func start() {
        if let photo = picture?.photo, let original {
            let again = PhotoShot(original, photo)
            shot = again; page = .review
            looking = Task {
                let seen = await Task.detached(priority: .userInitiated) { again.looked() }.value
                shot?.face = seen.face; shot?.cut = seen.cut
                drawPoster()
            }
        } else if let look = picture?.look { self.look = look }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments   // screenshots: -TetherDemoPicture <page>
        if let i = args.firstIndex(of: "-TetherDemoPicture"), i + 1 < args.count, let p = Page(rawValue: args[i + 1]) {
            shot = PhotoShot.demo
            before = shot
            if p == .emoji { look.emoji = "🌻" }
            poster = args.contains("-TetherDemoPoster"); page = p
        }
        #endif
    }

    private func load(_ chosen: PhotosPickerItem) {
        item = nil; loading = true
        Task {
            let data = try? await chosen.loadTransferable(type: Data.self)
            let opened = await Task.detached(priority: .userInitiated) { data.flatMap(PhotoShot.open) }.value
            loading = false
            guard let opened else { failed = true; return }
            before = shot
            shot = opened; page = .crop
        }
    }

    /// The photo as it is framed and designed now.
    private func finishPhoto() {
        loading = true
        Task {
            await looking?.value
            guard let shot else { loading = false; return }
            let n = name
            finish { shot.draft(name: n) }
        }
    }

    private func customize() {
        guard poster else { before = shot; page = .crop; return }
        loading = true
        Task {
            await looking?.value
            loading = false
            before = shot
            shot?.design()   // a picture from before posters had a design
            page = .poster
        }
    }

    private func finish(_ make: @escaping () -> PictureDraft) {
        loading = true
        Task {
            let draft = await Task.detached(priority: .userInitiated) { make() }.value
            done(draft); dismiss()
        }
    }

    // MARK: Choose an Avatar

    private var choose: some View {
        VStack(spacing: 0) {
            bar(leading: { round("xmark", "Cancel", ink: .black) { dismiss() } }, middle: { EmptyView() }, trailing: { EmptyView() })
            ScrollView {
                VStack(spacing: 0) {
                Text("Choose an Avatar").font(.v(.headline)).foregroundStyle(.black).padding(.top, 26)
                HStack(alignment: .top, spacing: 26) {
                    source("Photos", "photo.on.rectangle.angled", [183, 208, 234], [125, 173, 228]) { picking = true }
                    source("Monogram", "textformat", [177, 215, 141], [142, 176, 110]) { look.emoji = nil; page = .monogram }
                    source("Emoji", "face.smiling", [224, 181, 72], [219, 173, 64]) { if look.emoji == nil { look.emoji = Self.emojis[0] }; page = .emoji }
                }
                .padding(.top, 25)
                circles(PersonPicture.Look.suggestions, id: \.self) { l in
                    Button { look = l; page = .monogram } label: { Image(uiImage: l.image(name: name, side: 375)).resizable().clipShape(Circle()) }
                        .accessibilityLabel(Text("Monogram"))
                }
                .padding(.top, 34)
                }
            }
        }
        .background(Color(white: 0.58).ignoresSafeArea())
        .environment(\.colorScheme, .light)
    }

    private func source(_ title: LocalizedStringKey, _ icon: String, _ top: [Double], _ bottom: [Double], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 25, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 65, height: 65)
                    .background(LinearGradient(colors: [.p3(top[0], top[1], top[2]), .p3(bottom[0], bottom[1], bottom[2])], startPoint: .top, endPoint: .bottom), in: Circle())
                Text(title).font(.v(.subheadline)).foregroundStyle(.black.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 88)
        }
        .buttonStyle(.plain)
    }

    private func circles<T, ID: Hashable, V: View>(_ all: [T], id: KeyPath<T, ID>, columns: Int = 3, spacing: CGFloat = 17,
                                                   @ViewBuilder cell: @escaping (T) -> V) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns), spacing: spacing) {
            ForEach(all, id: id) { cell($0).aspectRatio(1, contentMode: .fit).buttonStyle(.plain) }
        }
        .padding(.horizontal, 16).padding(.bottom, 30)
    }

    // MARK: A photo

    private var frame: Binding<CGRect> { Binding(get: { shot?.photo.avatar ?? .zero }, set: { shot?.photo.avatar = $0 }) }

    private var crop: some View {
        VStack(spacing: 0) {
            bar(leading: { pill("Cancel") { shot = before; page = before == nil ? .choose : .review } }, middle: { EmptyView() },
                trailing: { pill("Choose") { page = .review } })
            if let shot {
                PhotoFramer(image: shot.toned, frame: frame).frame(width: 290, height: 290).clipShape(Circle()).padding(.top, 35)
                    .accessibilityIdentifier("picture.framer")
                Label("Move and Scale", systemImage: "crop").font(.v(.subheadline).weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                    .frame(height: 44).padding(.top, 12)
                ScrollView {
                    VStack(spacing: 0) {
                    Text("Suggestions").font(.v(.title3).weight(.bold)).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 6)
                    circles(shot.previews, id: \.tone) { p in
                        Button { self.shot?.use(p.tone) } label: {
                            Framed(image: p.image, frame: shot.photo.avatar).clipShape(Circle())
                                .overlay { if p.tone == shot.tone { Circle().stroke(.white, lineWidth: 3) } }
                        }
                        .accessibilityLabel(Text(verbatim: p.tone.rawValue.capitalized))
                    }
                    }
                }
            } else { Spacer() }
        }
        .foregroundStyle(.white)
        .background(Self.night.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    private var review: some View {
        VStack(spacing: 0) {
            bar(leading: { round("xmark", "Cancel") { dismiss() } }, middle: {
                HStack(spacing: 0) { segment("Avatar", !poster) { poster = false }; segment("Poster", poster) { poster = true } }
                    .padding(4).frame(height: 49).glass(in: Capsule(), fallback: .white.opacity(0.14))
            }, trailing: { round("checkmark", "Done") { finishPhoto() } })
            ScrollView {
                VStack(spacing: 0) {
                if let shot {
                    Group {
                        if poster {
                            Group {
                                if let d = shot.photo.design {
                                    if let p = stage.drawn[d.style] { Framed(image: p.all, frame: stage.canvas.whole(shot.photo.poster)) } else { Color.white.opacity(0.08) }
                                } else { Framed(image: shot.toned, frame: shot.photo.poster) }
                            }
                            .frame(width: 290 * PhotoFrame.poster, height: 290)
                                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                        } else {
                            Framed(image: shot.toned, frame: shot.photo.avatar).frame(width: 290, height: 290).clipShape(Circle())
                        }
                    }
                    .padding(.top, 35)
                    pill("Customize") { customize() }.accessibilityIdentifier("picture.customize").padding(.top, 20)
                }
                heading("Photos")
                Button { picking = true } label: {
                    HStack(spacing: 18) {
                        Image(systemName: "photo.on.rectangle.angled").font(.system(size: 25, weight: .semibold))
                            .frame(width: 94, height: 94).background(.black, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Choose a Photo").fontWeight(.bold)
                            Text("Pick another one from your library.").font(.v(.subheadline))
                        }
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain).padding(.horizontal, 16)
                heading("Monogram")
                circles(Array(PersonPicture.Look.suggestions.prefix(4)), id: \.self, columns: 4, spacing: 10) { l in
                    Button { look = l; page = .monogram } label: { Image(uiImage: l.image(name: name, side: 300)).resizable().clipShape(Circle()) }
                        .accessibilityLabel(Text("Monogram"))
                }
                }
            }
        }
        .foregroundStyle(.white)
        .background(Self.night.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    private func heading(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.v(.title3).weight(.bold)).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 32).padding(.bottom, 10)
    }

    /// The poster on the whole screen, with the name where a call shows it.
    @ViewBuilder private var posterPage: some View {
        if let now = shot {
            PosterEditor(shot: Binding(get: { shot ?? now }, set: { shot = $0 }), name: name, stage: stage,
                         cancel: { shot = before; page = .review }, done: { page = .review; drawPoster() }, pick: { picking = true })
        }
    }

    // MARK: Letters or an emoji

    private static let emojis = ["😀", "😂", "😍", "😎", "🥰", "😇", "🤓", "🥳", "😴", "🤠", "🤖", "👻", "👶", "👩", "👨", "👵", "👴", "👑",
                                 "🐱", "🐶", "🦁", "🐼", "🦊", "🐻", "🐰", "🐥", "🦋", "🌻", "🌹", "🌙", "⭐️", "🔥", "❤️", "💙", "⚽️", "🎧",
                                 "🎨", "🎂", "☕️", "🍕", "🚗", "✈️", "🏠", "🏢", "🏦", "🏥", "🛒", "💼"]

    private var lookPage: some View {
        VStack(spacing: 0) {
            bar(leading: { round("chevron.backward", "Back") { page = shot == nil ? .choose : .review } }, middle: { EmptyView() },
                trailing: { round("checkmark", "Done") { let l = look, n = name; finish { PictureDraft(picture: PersonPicture(look: l), avatar: l.image(name: n)) } } })
            Image(uiImage: look.image(name: name)).resizable().frame(width: 220, height: 220).clipShape(Circle()).padding(.top, 24)
            ScrollView {
                VStack(spacing: 0) {
                if page == .emoji {
                    circles(Self.emojis, id: \.self, columns: 6, spacing: 10) { e in
                        Button { look.emoji = e } label: {
                            Color.white.opacity(look.emoji == e ? 0.28 : 0.08).clipShape(Circle()).overlay { Text(verbatim: e).font(.system(size: 30)) }
                        }
                    }
                    .padding(.top, 26)
                } else {
                    circles(PersonPicture.Look.Face.allCases, id: \.self, columns: 5, spacing: 12) { f in
                        Button { look.face = f.rawValue } label: {
                            Color.white.opacity(look.face == f.rawValue ? 0.28 : 0.08).clipShape(Circle())
                                .overlay { Text(verbatim: "Aa").font(Font(PersonPicture.Look(top: [], bottom: [], face: f.rawValue).font(24) as CTFont)) }
                        }
                        .accessibilityLabel(Text(verbatim: f.rawValue.capitalized))
                    }
                    .padding(.top, 26)
                }
                circles(Array(PersonPicture.Look.colors.enumerated()), id: \.offset, columns: 6, spacing: 12) { c in
                    Button { look.top = c.element.0; look.bottom = c.element.1 } label: {
                        LinearGradient(colors: [look.color(c.element.0), look.color(c.element.1)], startPoint: .top, endPoint: .bottom).clipShape(Circle())
                            .overlay { if look.top == c.element.0 { Circle().stroke(.white, lineWidth: 3) } }
                    }
                    .accessibilityLabel(Text("Color \(c.offset + 1)"))
                }
                }
            }
        }
        .foregroundStyle(.white)
        .background(Self.night.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    // MARK: Buttons

    private func bar<L: View, M: View, T: View>(@ViewBuilder leading: () -> L, @ViewBuilder middle: () -> M, @ViewBuilder trailing: () -> T) -> some View {
        ZStack {
            HStack { leading(); Spacer(); trailing() }
            middle()
        }
        .padding(.horizontal, 20).frame(height: 49)
    }

    private func round(_ icon: String, _ label: LocalizedStringKey, ink: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(ink).frame(width: 44.5, height: 44.5)
                .contentShape(Circle()).glass(in: Circle(), fallback: ink == .black ? .white.opacity(0.5) : .white.opacity(0.14))
        }
        .buttonStyle(.plain).accessibilityLabel(Text(label))
    }

    private func pill(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).fontWeight(.bold).foregroundStyle(.white).padding(.horizontal, 17).frame(height: 44)
                .contentShape(Capsule()).glass(in: Capsule(), fallback: .white.opacity(0.14))
        }
        .buttonStyle(.plain)
    }

    private func segment(_ title: LocalizedStringKey, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.v(.subheadline).weight(.semibold)).foregroundStyle(.white).frame(width: 78, height: 41)
                .background(on ? Color.black.opacity(0.45) : .clear, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The part of a picture inside `frame` (0…1 of its width and height) fills the view.
struct Framed: View {
    let image: UIImage
    let frame: CGRect

    var body: some View {
        GeometryReader { g in
            let w = g.size.width / max(frame.width, 0.01), h = w * image.size.height / max(image.size.width, 1)
            Image(uiImage: image).resizable().frame(width: w, height: h).offset(x: -frame.minX * w, y: -frame.minY * h)
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading).clipped()
        }
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
    }
}

/// A picture to drag and pinch under a window of the view's own size; `frame` follows the part inside it.
struct PhotoFramer: UIViewRepresentable {
    let image: UIImage
    @Binding var frame: CGRect
    /// On a poster two fingers move it and one swipes: how far, the gesture's state, points a second.
    var poster = false
    /// It takes the fingers but shows nothing yet, and does not move the picture.
    var unseen = false
    var swiped: ((CGFloat, UIGestureRecognizer.State, CGFloat) -> Void)?

    func makeUIView(context: Context) -> FramerView { FramerView(poster: poster) }
    func updateUIView(_ v: FramerView, context: Context) {
        v.moved = { frame = $0 }
        v.swiped = swiped
        v.unseen = unseen
        v.show(image, frame)
    }
}

final class FramerView: UIScrollView, UIScrollViewDelegate {
    var moved: ((CGRect) -> Void)?
    var swiped: ((CGFloat, UIGestureRecognizer.State, CGFloat) -> Void)?
    private let picture = UIImageView()
    var unseen = false { didSet { picture.isHidden = unseen } }
    private var shown = CGRect.null
    private var laid = CGSize.zero
    private var placing = false

    init(poster: Bool = false) {
        super.init(frame: .zero)
        if poster {
            // The name's person moves with it and knows no bounce.
            bounces = false; bouncesZoom = false
            panGestureRecognizer.minimumNumberOfTouches = 2
            let one = UIPanGestureRecognizer(target: self, action: #selector(swipe))
            one.maximumNumberOfTouches = 1
            addGestureRecognizer(one)
        }
        delegate = self
        showsVerticalScrollIndicator = false; showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        semanticContentAttribute = .forceLeftToRight
        decelerationRate = .fast
        minimumZoomScale = 1; maximumZoomScale = 8
        backgroundColor = .clear
        addSubview(picture)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a nib") }

    @objc private func swipe(_ g: UIPanGestureRecognizer) { swiped?(g.translation(in: self.window).x, g.state, g.velocity(in: self.window).x) }

    func show(_ image: UIImage, _ frame: CGRect) {
        let other = picture.image?.size != image.size
        picture.image = image
        // Its own moves come back as `frame`: only another picture or another frame is placed.
        let near = [frame.minX - shown.minX, frame.minY - shown.minY, frame.width - shown.width, frame.height - shown.height].allSatisfy { abs($0) < 0.0005 }
        guard other || (!near && !isTracking && !isDecelerating && !isZooming) else { return }
        shown = frame; laid = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != laid, let size = picture.image?.size, size.width > 0, size.height > 0 else { return }
        laid = bounds.size
        placing = true
        // At zoom 1 the picture just covers the window.
        let k = max(bounds.width / size.width, bounds.height / size.height)
        let base = CGSize(width: size.width * k, height: size.height * k)
        zoomScale = 1
        picture.frame = CGRect(origin: .zero, size: base)
        contentSize = base
        zoomScale = min(max(bounds.width / (max(shown.width, 0.01) * base.width), 1), maximumZoomScale)
        let x = shown.minX * contentSize.width, y = shown.minY * contentSize.height
        contentOffset = CGPoint(x: min(max(x, 0), max(contentSize.width - bounds.width, 0)), y: min(max(y, 0), max(contentSize.height - bounds.height, 0)))
        placing = false
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { report() }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { report() }

    private func report() {
        guard !placing, !unseen, laid != .zero, contentSize.width > 0, contentSize.height > 0 else { return }
        let w = min(bounds.width / contentSize.width, 1), h = min(bounds.height / contentSize.height, 1)
        // While it bounces past an edge the frame stays inside the picture.
        let f = CGRect(x: min(max(contentOffset.x / contentSize.width, 0), 1 - w), y: min(max(contentOffset.y / contentSize.height, 0), 1 - h), width: w, height: h)
        guard f != shown else { return }
        shown = f
        moved?(f)
    }
}

#if DEBUG
extension PhotoShot {
    /// A made-up portrait for the Simulator's pictures: nobody's photo.
    static let demo: PhotoShot = {
        let size = CGSize(width: 1500, height: 2000)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            func fill(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) { UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1).setFill() }
            fill(120, 178, 196); c.fill(CGRect(origin: .zero, size: size))
            fill(250, 214, 140); c.fillEllipse(in: CGRect(x: 1010, y: 170, width: 300, height: 300))
            fill(84, 140, 120); c.fillEllipse(in: CGRect(x: -500, y: 1050, width: 1700, height: 1500))
            fill(64, 116, 104); c.fillEllipse(in: CGRect(x: 600, y: 1200, width: 1700, height: 1500))
            fill(196, 84, 72); c.fillEllipse(in: CGRect(x: 280, y: 1330, width: 940, height: 1300))
            fill(222, 170, 136); UIBezierPath(roundedRect: CGRect(x: 650, y: 1130, width: 200, height: 330), cornerRadius: 90).fill()
            fill(60, 42, 38); c.fillEllipse(in: CGRect(x: 480, y: 560, width: 540, height: 620))
            fill(236, 188, 154); c.fillEllipse(in: CGRect(x: 530, y: 680, width: 440, height: 560))
            fill(60, 42, 38); c.fillEllipse(in: CGRect(x: 630, y: 900, width: 46, height: 46)); c.fillEllipse(in: CGRect(x: 824, y: 900, width: 46, height: 46))
            UIColor(red: 0.6, green: 0.25, blue: 0.22, alpha: 1).setStroke()
            let smile = UIBezierPath(arcCenter: CGPoint(x: 750, y: 1020), radius: 90, startAngle: .pi * 0.2, endAngle: .pi * 0.8, clockwise: true)
            smile.lineWidth = 16; smile.lineCapStyle = .round; smile.stroke()
        }
        let face = CGRect(x: 0.353, y: 0.35, width: 0.293, height: 0.24)   // of the size (CGRect also takes Ints: 530 / 1500 would be 0)
        // Vision does not find a drawing: its outline is drawn too.
        let mask = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor.black.setFill(); c.fill(CGRect(origin: .zero, size: size)); UIColor.white.setFill()
            c.fillEllipse(in: CGRect(x: 280, y: 1330, width: 940, height: 1300))
            UIBezierPath(roundedRect: CGRect(x: 650, y: 1130, width: 200, height: 330), cornerRadius: 90).fill()
            c.fillEllipse(in: CGRect(x: 480, y: 560, width: 540, height: 620)); c.fillEllipse(in: CGRect(x: 530, y: 680, width: 440, height: 560))
        }
        var shot = PhotoShot(image, .init(avatar: PhotoFrame.first(size: size, aspect: 1, face: face, share: 0.42, height: 0.5),
                                          poster: PhotoFrame.first(size: size, aspect: PhotoFrame.poster, face: face, share: 0.39, height: 0.42),
                                          tone: PhotoTone.natural.rawValue))
        shot.face = face
        shot.cut = mask.cgImage.flatMap { PersonCut(mask: $0, face: face) }
        shot.design()
        return shot
    }()
}
#endif
