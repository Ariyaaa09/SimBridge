import SwiftUI
import TetherCore

/// The pictures of the poster that is being changed: drawn off the main thread, the newest wish only.
@MainActor
final class PosterStage: ObservableObject {
    struct Drawn { let all: UIImage; let front: UIImage?; let design: PosterDesign }

    @Published private(set) var drawn: [PosterDesign.Style: Drawn] = [:]
    @Published private(set) var canvas = PosterCanvas(extra: 0)
    /// The last one that was drawn: it stays until the next style is ready.
    private(set) var last: Drawn?
    private var layers: PosterLayers?
    /// What the layers were made of; what is being made.
    private var made: Key?, making: Key?
    private var wishes: [PosterDesign.Style: PosterDesign] = [:]
    private var drawing = false
    /// The one on the screen: drawn before its neighbours.
    private var first: PosterDesign.Style?
    private let q = DispatchQueue(label: "tether.poster", qos: .userInitiated)

    private struct Key: Equatable { let photo: ObjectIdentifier; let tone: String; let extend: Bool; let person: Bool }

    /// Wide enough for the screen of the largest iPhone at its usual zoom.
    private static let width: CGFloat = 1100

    /// The styles this photo can have.
    func styles(_ shot: PhotoShot) -> [PosterDesign.Style] { PosterDesign.Style.allCases.filter { shot.cut != nil || !$0.needsPerson } }

    /// Draws this design and its neighbours (a swipe shows them at once).
    func show(_ shot: PhotoShot, designs: [PosterDesign]) {
        for d in designs { wishes[d.style] = d }
        first = designs.first?.style
        let key = Key(photo: ObjectIdentifier(shot.original), tone: shot.photo.tone, extend: shot.canvas.extra > 0, person: shot.cut != nil)
        if key == made { next(); return }
        guard key != making, let cg = shot.toned.cgImage else { return }
        making = key
        let cut = shot.cut
        q.async {
            let l = PosterLayers(cg, cut: cut, extend: key.extend, width: Self.width)
            DispatchQueue.main.async { MainActor.assumeIsolatedCompat { self.took(l, key) } }
        }
    }

    private func took(_ l: PosterLayers?, _ key: Key) {
        guard key == making else { return }   // another photo meanwhile
        making = nil; made = key; layers = l
        drawn = [:]; last = nil
        if let l { canvas = l.canvas }
        next()
    }

    private func next() {
        let open = wishes.values.filter { drawn[$0.style]?.design.picture != $0.picture }
        guard !drawing, let layers, let d = open.first(where: { $0.style == first }) ?? open.first else { return }
        drawing = true
        q.async {
            let r = layers.draw(d)
            DispatchQueue.main.async {
                MainActor.assumeIsolatedCompat {
                    self.drawing = false
                    if layers === self.layers, let r {
                        let new = Drawn(all: UIImage(cgImage: r.all), front: r.front.map { UIImage(cgImage: $0) }, design: d)
                        if d.style == self.first || self.last == nil { self.last = new }
                        self.drawn[d.style] = new
                    } else if r == nil { self.wishes[d.style] = nil }
                    self.next()
                }
            }
        }
    }
}

private extension PosterDesign {
    /// What the drawn picture depends on (the name is laid over it).
    var picture: PosterDesign { var d = self; d.name = Name(); d.depth = true; d.extend = true; return d }
}

/// The name as the poster has it, in its place on a view of the poster's size.
struct PosterName: View {
    let name: String
    let style: PosterDesign.Name

    var body: some View {
        GeometryReader { g in
            let box = PosterPlace.box, size = PosterPlace.nameSize * g.size.width / 440
            letters(size).lineLimit(1).minimumScaleFactor(0.25)
                .padding(.horizontal, 12)
                .frame(width: g.size.width * box.width, height: g.size.height * box.height)
                .position(x: g.size.width * box.midX, y: g.size.height * box.midY)
        }
        .environment(\.legibilityWeight, .regular)   // its weight is the one chosen, with Bold Text too
        .allowsHitTesting(false)
    }

    @ViewBuilder private func letters(_ size: CGFloat) -> some View {
        let t = Text(verbatim: name).font(Font(style.font(size) as CTFont))
        if let c = style.shown {
            let light = c.map { $0 + (255 - $0) * 0.35 }
            t.foregroundStyle(LinearGradient(colors: [.p3(c[0], c[1], c[2]), .p3(light[0], light[1], light[2])], startPoint: .leading, endPoint: .trailing))
        } else {
            t.foregroundStyle(.white).shadow(color: .black.opacity(0.18), radius: 5)
        }
    }
}

/// Customize › Poster, as on the iPhone: two fingers move and scale the photo, one finger swipes to the next style, a tap
/// on the name opens its font and colour.
struct PosterEditor: View {
    @Binding var shot: PhotoShot
    let name: String
    @ObservedObject var stage: PosterStage
    let cancel: () -> Void
    let done: () -> Void
    let pick: () -> Void

    private enum Panel { case name, color }
    @State private var panel: Panel?
    /// A swipe on its way: how far (points), and what it leads to.
    @State private var swipe: CGFloat = 0
    @State private var settling = false
    /// Every style keeps its own colour while the page is open.
    @State private var kept: [PosterDesign.Style: PosterDesign] = [:]
    @State private var said = false
    @State private var saidTask: Task<Void, Never>?

    private var design: PosterDesign { shot.photo.design ?? PosterDesign() }
    private var styles: [PosterDesign.Style] { stage.styles(shot) }
    private var index: Int { styles.firstIndex(of: design.style) ?? 0 }
    private var behind: Bool { shot.depth(name: name) }
    private var now: PosterStage.Drawn? { stage.drawn[design.style] ?? stage.last }

    private func design(of s: PosterDesign.Style) -> PosterDesign {
        var d = kept[s] ?? PosterDesign(style: s)
        let now = design
        d.style = s; d.name = now.name; d.depth = now.depth; d.extend = now.extend
        return s == now.style ? now : d
    }

    private func change(_ f: (inout PosterDesign) -> Void) {
        var d = design
        f(&d)
        shot.photo.design = d
        kept[d.style] = d
    }

    private func draw() {
        let i = index
        stage.show(shot, designs: [i, i - 1, i + 1].filter(styles.indices.contains).map { design(of: styles[$0]) })
    }

    private var frame: Binding<CGRect> {
        Binding(get: { stage.canvas.whole(shot.photo.poster) }, set: { f in
            let above = shot.photo.poster.minY < 0
            shot.photo.poster = stage.canvas.photo(f)
            if shot.photo.poster.minY < -0.002 && !above { sayExtended() }
        })
    }

    private func sayExtended() {
        withAnimation { said = true }
        saidTask?.cancel()
        saidTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { withAnimation { said = false } }
        }
    }

    var body: some View {
        GeometryReader { whole in
            let size = CGSize(width: whole.size.width + whole.safeAreaInsets.leading + whole.safeAreaInsets.trailing,
                              height: whole.size.height + whole.safeAreaInsets.top + whole.safeAreaInsets.bottom)
            ZStack {
                picture(size)
                if panel == nil { controls(size) }
                if let panel {
                    Color.black.opacity(0.001).onTapGesture { withAnimation(.easeOut(duration: 0.25)) { self.panel = nil } }
                        .accessibilityIdentifier("poster.closePanel")
                    VStack { Spacer(); panelView(panel) }.padding(6).transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear {
            if design.style.needsPerson && shot.cut == nil { change { $0.style = .natural } }
            kept[design.style] = design
            draw()
            #if DEBUG
            demo()
            #endif
        }
        .onChangeCompat(of: shot.photo.design) { _ in draw() }
        .onChangeCompat(of: shot.cut != nil) { _ in draw() }
    }

    // MARK: The poster

    private func picture(_ size: CGSize) -> some View {
        ZStack {
            // The photo itself for the moment until its parts are ready.
            if now == nil {
                Image(uiImage: shot.toned).resizable().scaledToFill().frame(width: size.width, height: size.height).blur(radius: 50, opaque: true).clipped()
                Framed(image: shot.toned, frame: shot.photo.poster)
            }
            // There from the start for the first swipe, with nothing to see until the poster is drawn.
            PhotoFramer(image: now?.all ?? shot.toned, frame: frame, poster: true, unseen: now == nil) { x, state, speed in swiped(x, state, speed, size) }
                .accessibilityIdentifier("picture.framer")
            over(now)
            // The next style is drawn over this one from the side it comes from, in the same place.
            if swipe != 0, let n = neighbour, let d = stage.drawn[n] {
                ZStack { Framed(image: d.all, frame: frame.wrappedValue); over(d) }
                    .mask(alignment: swipe < 0 ? .trailing : .leading) { Rectangle().frame(width: min(abs(swipe), size.width)) }
                    .allowsHitTesting(false)
            }
            Color.clear.contentShape(Rectangle())
                .frame(width: size.width * PosterPlace.box.width, height: size.height * PosterPlace.box.height)
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.22)], startPoint: .top, endPoint: .bottom), lineWidth: 2)
                }
                .onTapGesture { withAnimation(.easeOut(duration: 0.25)) { panel = panel == nil ? .name : nil } }
                .accessibilityElement().accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text("Font & Color")).accessibilityIdentifier("poster.name")
                .position(x: size.width * PosterPlace.box.midX, y: size.height * PosterPlace.box.midY)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The name, and before it the person.
    @ViewBuilder private func over(_ d: PosterStage.Drawn?) -> some View {
        PosterName(name: name, style: design.name)
        if behind, let front = d?.front { Framed(image: front, frame: frame.wrappedValue).allowsHitTesting(false) }
    }

    private var neighbour: PosterDesign.Style? {
        let i = index + (swipe < 0 ? 1 : -1)
        return styles.indices.contains(i) ? styles[i] : nil
    }

    private func swiped(_ x: CGFloat, _ state: UIGestureRecognizer.State, _ speed: CGFloat, _ size: CGSize) {
        guard !settling, panel == nil else { return }
        switch state {
        case .began, .changed:
            swipe = x
        case .ended, .cancelled, .failed:
            let go = state == .ended && (abs(x) > size.width * 0.3 || (abs(speed) > 350 && speed * x > 0))
            guard let to = neighbour, stage.drawn[to] != nil else {
                // Not drawn yet: it comes as soon as it is.
                if go, let to = neighbour { let d = design(of: to); shot.photo.design = d; kept[to] = d }
                swipe = 0
                return
            }
            settle(to: go ? to : nil, side: x < 0 ? -1 : 1, size)
        default: break
        }
    }

    private func settle(to s: PosterDesign.Style?, side: CGFloat, _ size: CGSize) {
        settling = true
        withAnimation(.easeOut(duration: 0.25)) { swipe = s == nil ? side * 0.01 : side * size.width }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.27) {
            if let s { let d = design(of: s); shot.photo.design = d; kept[s] = d }
            swipe = 0; settling = false
        }
    }

    // MARK: The controls

    private func controls(_ size: CGSize) -> some View {
        ZStack {
            HStack {
                small("Cancel", action: cancel)
                Spacer()
                small("Done", action: done)
            }
            .padding(.horizontal, 44).position(x: size.width / 2, y: 33)
            if said {
                Label("Poster Extended", systemImage: "rectangle.tophalf.inset.filled").font(.system(size: 15, weight: .semibold))
                    .shadow(color: .black.opacity(0.4), radius: 3).position(x: size.width / 2, y: size.height * 0.84)
                    .accessibilityIdentifier("poster.extended")
            }
            VStack(spacing: 14) {
                ZStack {
                    Text(Self.title(design.style)).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.35), radius: 3).padding(.horizontal, design.style == .seamlessMono ? 58 : 88)
                        .offset(x: design.style == .seamlessMono ? -20 : 0)   // the longest one: between the photo and the colour
                        .accessibilityIdentifier("poster.style")
                    HStack(spacing: 18) {
                        Button(action: pick) {
                            Framed(image: shot.toned, frame: shot.photo.avatar).frame(width: 50, height: 50).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1.5) }
                        }
                        .accessibilityLabel(Text("Choose a Photo")).accessibilityIdentifier("poster.photo")
                        Spacer()
                        if design.style != .natural { colorButton }
                        more
                    }
                    .buttonStyle(.plain)
                }
                dots
            }
            .padding(.leading, 44).padding(.trailing, 48)
            .position(x: size.width / 2, y: size.height * 0.91)
        }
    }

    @ViewBuilder private var colorButton: some View {
        let d = design
        if d.style.hasSides {
            Button { change { $0.light.toggle() } } label: {
                Image(systemName: "circle.righthalf.filled").font(.system(size: 28)).rotationEffect(.degrees(d.light ? 180 : 0)).frame(width: 34, height: 44)
            }
            .accessibilityLabel(Text("Dark or Light")).accessibilityIdentifier("poster.color")
        } else {
            let c = PosterDesign.shaded(d.color ?? PosterLayers.own(d.style), d.shade, dim: 0.55)
            Button { withAnimation(.easeOut(duration: 0.25)) { panel = .color } } label: {
                Circle().fill(Color.p3(c[0], c[1], c[2])).overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }.frame(width: 30, height: 30).frame(width: 34, height: 44)
            }
            .accessibilityLabel(Text("Color")).accessibilityIdentifier("poster.color")
        }
    }

    private var more: some View {
        Menu {
            Toggle(isOn: Binding(get: { design.extend && canExtend }, set: { on in
                change { $0.extend = on }
                shot.photo.poster = on ? shot.photo.poster : PosterCanvas(extra: 0).fit(shot.photo.poster)
                if on, shot.depthFits(name: name) == false { shot.photo.poster = shot.canvas.first(size: shot.original.size, face: shot.face, head: shot.cut?.head) }
            })) { Label("Extend Poster", systemImage: "arrow.up.and.down.square") }
                .disabled(!canExtend).accessibilityIdentifier("poster.extend")
            let fits = shot.depthFits(name: name)
            Toggle(isOn: Binding(get: { design.depth && fits }, set: { on in change { $0.depth = on } })) { Label("Depth Effect", systemImage: "square.2.layers.3d") }
                .disabled(!fits).accessibilityIdentifier("poster.depth")
            if design.style.hasSolid && shot.cut != nil {
                Toggle(isOn: Binding(get: { design.solid }, set: { on in change { $0.solid = on } })) { Label("Solid Background", systemImage: "person.and.background.dotted") }
                    .accessibilityIdentifier("poster.solid")
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 14, weight: .black)).foregroundStyle(.black).frame(width: 28, height: 28).background(.white, in: Circle())
                .frame(width: 34, height: 44).contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .tint(.white)
        .buttonStyle(.plain)
        .accessibilityLabel(Text("More")).accessibilityIdentifier("poster.more")
    }

    /// The photo can be continued above: there is a person, and their head is all on it.
    private var canExtend: Bool { shot.cut.map { !$0.grid.touchesTop } ?? false }

    /// At most six, smaller towards an end that goes on.
    private var dots: some View {
        let n = styles.count, i = index, from = min(max(0, i - 3), max(0, n - 6)), to = min(n, from + 6)
        return HStack(spacing: 10) {
            ForEach(from..<max(to, from), id: \.self) { k in
                let edge = (k == from && from > 0) || (k == to - 1 && to < n)
                Circle().fill(.white.opacity(k == i ? 1 : 0.45)).frame(width: edge ? 4 : 8, height: edge ? 4 : 8)
            }
        }
        .frame(height: 9)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func small(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 15, weight: .bold)).padding(.horizontal, 10).frame(height: 28)
                .glass(in: Capsule(), fallback: .white.opacity(0.18)).frame(minWidth: 68, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    static func title(_ s: PosterDesign.Style) -> LocalizedStringKey {
        switch s {
        case .natural: "Natural"
        case .gradient: "Gradient Backdrop"
        case .seamless: "Seamless Background"
        case .seamlessMono: "Seamless Background Mono"
        case .overprint: "Overprint"
        case .studio: "Studio"
        case .blackWhite: "Black & White"
        case .duotone: "Duotone"
        case .wash: "Color Wash"
        }
    }

    // MARK: Font & Color

    private static let nameColors: [[Double]] = [[255, 255, 255], [130, 222, 250], [165, 200, 255], [209, 190, 252], [216, 135, 247], [235, 150, 190], [240, 180, 175],
                                                 [247, 200, 170], [248, 208, 160], [249, 226, 160], [247, 246, 195], [232, 243, 178], [200, 232, 178]]
    private static let styleColors: [[Double]] = [[84, 85, 92], [58, 177, 239], [215, 107, 141], [240, 158, 122], [240, 200, 80], [122, 190, 96], [62, 160, 150],
                                                  [92, 104, 220], [150, 92, 212], [204, 62, 62], [150, 120, 92], [236, 236, 238], [28, 28, 30]]

    @ViewBuilder private func panelView(_ p: Panel) -> some View {
        VStack(spacing: 0) {
            Text(p == .name ? "Font & Color" : "Color").font(.system(size: 15, weight: .semibold)).padding(.top, 24).padding(.bottom, 20)
            if p == .name {
                HStack {
                    ForEach(PosterDesign.Name.Face.allCases, id: \.self) { f in
                        let on = design.name.face == f
                        Button { change { $0.name.face = f } } label: {
                            Text(verbatim: "Aa").font(Font(PosterDesign.Name(face: f).font(36) as CTFont)).frame(width: 74, height: 60)
                                .overlay { if on { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 2) } }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).frame(maxWidth: .infinity)
                        .accessibilityLabel(Text(verbatim: f.rawValue.capitalized)).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("poster.font.\(f.rawValue)")
                    }
                }
                .environment(\.legibilityWeight, .regular)
                PosterSlider(value: Binding(get: { design.name.weight }, set: { v in change { $0.name.weight = v } }), knob: .init(width: 34, height: 23), color: .white) {
                    Taper().fill(.white.opacity(0.28)).frame(height: 11)
                }
                .accessibilityLabel(Text("Weight")).accessibilityIdentifier("poster.weight")
                .padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 22)
                Divider().overlay(.white.opacity(0.15)).padding(.horizontal, 26)
            }
            swatches(p).padding(.top, p == .name ? 18 : 0)
            tint(p)
            Spacer().frame(height: 30)
        }
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 44, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 44, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1) }
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(RoundedRectangle(cornerRadius: 44)).onTapGesture {}
    }

    private func current(_ p: Panel) -> [Double]? { p == .name ? design.name.color : design.color }
    private func choose(_ p: Panel, _ c: [Double]?) { change { if p == .name { $0.name.color = c; $0.name.shade = 0.5 } else { $0.color = c; $0.shade = 0.5 } } }

    private func swatches(_ p: Panel) -> some View {
        let all = p == .name ? Self.nameColors : Self.styleColors, now = current(p)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 19) {
                swatch(on: now == nil, id: "auto") { choose(p, nil) } fill: {
                    if p == .name { Circle().fill(LinearGradient(colors: [.p3(74, 118, 140), .p3(128, 170, 120)], startPoint: .topLeading, endPoint: .bottomTrailing)) }
                    else { let c = PosterLayers.own(design.style); Circle().fill(Color.p3(c[0], c[1], c[2])).overlay { Image(systemName: "sparkles").font(.system(size: 15, weight: .semibold)) } }
                }
                ForEach(all.indices, id: \.self) { i in
                    swatch(on: now == all[i], id: "\(i)") { choose(p, all[i]) } fill: { Circle().fill(Color.p3(all[i][0], all[i][1], all[i][2])) }
                }
                // Any colour.
                ColorPicker(selection: Binding(get: { now.map { Color.p3($0[0], $0[1], $0[2]) } ?? .white }, set: { choose(p, $0.numbers) }), supportsOpacity: false) { Text("Color") }
                    .labelsHidden().scaleEffect(1.18).frame(width: 38, height: 38).accessibilityIdentifier("poster.swatch.any")
            }
            .padding(.horizontal, 26).frame(height: 46)
        }
    }

    private func swatch<F: View>(on: Bool, id: String, action: @escaping () -> Void, @ViewBuilder fill: () -> F) -> some View {
        Button(action: action) {
            fill().frame(width: 33, height: 33).overlay { if on { Circle().stroke(.white, lineWidth: 2.5).frame(width: 40, height: 40) } }.frame(width: 38, height: 42).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(Text("Color")).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("poster.swatch.\(id)")
    }

    /// From pale to strong; white has no such thing.
    @ViewBuilder private func tint(_ p: Panel) -> some View {
        let base = current(p) ?? (p == .color ? PosterLayers.own(design.style) : nil), dim = p == .name ? 0.08 : 0.55
        if let base, base != [255, 255, 255] {
            let ends = [0, 0.5, 1].map { PosterDesign.shaded(base, $0, dim: dim) }, at = p == .name ? design.name.shade : design.shade, c = PosterDesign.shaded(base, at, dim: dim)
            PosterSlider(value: Binding(get: { at }, set: { v in change { if p == .name { $0.name.shade = v } else { $0.shade = v } } }), knob: .init(width: 33, height: 33), color: .p3(c[0], c[1], c[2]), rim: true) {
                Capsule().fill(LinearGradient(colors: ends.map { .p3($0[0], $0[1], $0[2]) }, startPoint: .leading, endPoint: .trailing)).frame(height: 14)
            }
            .accessibilityLabel(Text("Shade")).accessibilityIdentifier("poster.shade")
            .padding(.horizontal, 26).padding(.top, 14)
        }
    }

    #if DEBUG
    /// Screenshots: -TetherDemoStyle <style>, -TetherDemoSolid, -TetherDemoPanel.
    private func demo() {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-TetherDemoStyle"), i + 1 < args.count, let s = PosterDesign.Style(rawValue: args[i + 1]) {
            change { $0.style = s; $0.solid = args.contains("-TetherDemoSolid") }
        }
        if args.contains("-TetherDemoPanel") { panel = .name }
    }
    #endif
}

private extension Color {
    /// 0…255 in Display P3.
    var numbers: [Double] {
        guard let c = UIColor(self).cgColor.converted(to: PosterLayers.p3, intent: .defaultIntent, options: nil)?.components, c.count >= 3 else { return [255, 255, 255] }
        return c.prefix(3).map { min(max(Double($0), 0), 1) * 255 }
    }
}

/// Thin on the left, thick on the right.
private struct Taper: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY - 1))
        p.addLine(to: CGPoint(x: r.maxX - r.height / 2, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - r.height / 2, y: r.midY), radius: r.height / 2, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.midY + 1))
        p.closeSubpath()
        return p
    }
}

/// A slider with a track of its own.
private struct PosterSlider<Track: View>: View {
    @Binding var value: Double
    let knob: CGSize
    let color: Color
    var rim = false
    @ViewBuilder let track: Track

    var body: some View {
        GeometryReader { g in
            let room = max(1, g.size.width - knob.width)
            ZStack(alignment: .leading) {
                track
                Capsule().fill(color).overlay { if rim { Capsule().strokeBorder(.white, lineWidth: 2.5) } }
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .frame(width: knob.width, height: knob.height).offset(x: room * value)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value = min(max(($0.location.x - knob.width / 2) / room, 0), 1) })
        }
        .frame(height: 40)
        .accessibilityElement()
        .accessibilityValue(Text(verbatim: "\(Int((value * 100).rounded()))%"))
        .accessibilityAdjustableAction { d in value = min(max(value + (d == .increment ? 0.1 : -0.1), 0), 1) }
    }
}
