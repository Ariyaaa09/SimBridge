import SwiftUI
import TetherCore

/// The materials of the iPhone's own Phone and Messages: Liquid Glass on iOS 26, a plain fill before it.
/// SimBridge: never the interactive glass. It moves and grows under the finger on its own, so what is drawn with it (a
/// rim, a pressed key's light, a menu's label) came apart from it and the button was seen twice.
extension View {
    @ViewBuilder func glass<S: Shape>(in shape: S, tint: Color? = nil, fallback: Color = Color(.systemGray5)) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint), in: shape)
        } else {
            background(tint ?? fallback, in: shape)
        }
        #else
        background(tint ?? fallback, in: shape)
        #endif
    }

    /// A round button on a picture or a colour: clear glass, lighter than what is behind it, with light along its rim;
    /// solid white while it is on. One drawn layer (see above).
    func clearGlass(on: Bool = false, light: Double = 1) -> some View {
        background(RoundFace(on: on, light: light)).contentShape(Circle())
    }

    /// List rows without the system's chevron (Messages draws its own next to the time).
    @ViewBuilder func ownChevron() -> some View {
        if #available(iOS 17, *) { navigationLinkIndicatorVisibility(.hidden) } else { self }
    }

    /// A search field that is there only once asked for (Search in the list's menu); Cancel puts it away.
    func searchOnDemand(_ text: Binding<String>, shown: Binding<Bool>, prompt: LocalizedStringKey) -> some View {
        modifier(SearchOnDemand(text: text, shown: shown, prompt: prompt))
    }

    /// The spacing of a contact card: 7 pt between the boxes, the picture 20 pt under the bar.
    @ViewBuilder func cardSpacing(_ size: CardSize) -> some View {
        if #available(iOS 17, *) { listSectionSpacing(size.spacing).contentMargins(.top, size.top, for: .scrollContent) } else { self }
    }

    /// The dark card a contact is shown on.
    func cardLook(_ picture: PersonPicture? = nil, size: CardSize = .contacts, dim: Bool = false) -> some View {
        scrollContentBackground(.hidden)
            .background(PersonBackdrop(picture: picture, place: dim ? .list : .card).ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(.white)
            .cardSpacing(size)
    }
}

/// The measures of a contact's card: in Contacts, and the roomier one Phone opens from Calls.
struct CardSize {
    var side: CGFloat, letters: CGFloat, name: CGFloat, actions: CGFloat, foot: CGFloat, action: CGFloat, gap: CGFloat, spacing: CGFloat, top: CGFloat
    static let contacts = CardSize(side: 225, letters: 106, name: 21, actions: 14.5, foot: 13, action: 62, gap: 7, spacing: 7, top: 20)
    static let calls = CardSize(side: 250, letters: 118, name: 27, actions: 24, foot: 8, action: 67, gap: 11.5, spacing: 12, top: 22)
}

extension Color {
    /// 0…255 in Display P3, the space the iPhone's own screens are measured in.
    static func p3(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(.displayP3, red: r / 255, green: g / 255, blue: b / 255) }

    /// The violet glass of the boxes on a contact card.
    static let cardBox = p3(150, 125, 235).opacity(0.165)
    /// The boxes over the violet backdrop, or over a picture of one's own.
    static func box(on picture: PersonPicture?) -> Color { picture == nil ? cardBox : .white.opacity(picture?.photo == nil ? 0.13 : 0.1) }
    /// The small print of a card over the violet backdrop.
    static let cardNote = p3(238, 228, 255)
    /// The call button of the keypad.
    static let dialGreen = p3(59, 124, 58)
    /// The End button of a call.
    static let endRed = p3(208, 33, 35)
}

/// Slate to violet to near black, behind contact cards and calls: warmer on the left, bluer on the right.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Self.fade([(114, 121, 144), (110, 117, 143), (100, 100, 138), (86, 84, 124), (66, 59, 105), (54, 48, 95), (42, 35, 74), (32, 26, 59), (25, 20, 46)])
            Self.fade([(96, 100, 124), (102, 102, 136), (96, 90, 132), (83, 73, 120), (64, 52, 101), (50, 39, 81), (38, 30, 67), (30, 24, 55), (23, 18, 42)])
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.55)], startPoint: .leading, endPoint: .trailing))
            Self.fade([(105, 112, 135), (99, 106, 132), (87, 90, 123), (75, 74, 112), (58, 56, 99), (46, 41, 83), (33, 30, 65), (26, 21, 50), (22, 18, 45)])
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.45)], startPoint: .trailing, endPoint: .leading))
        }
    }

    private static let places: [CGFloat] = [0, 0.125, 0.25, 0.335, 0.46, 0.586, 0.71, 0.837, 1]
    private static func fade(_ colors: [(Double, Double, Double)]) -> LinearGradient {
        LinearGradient(stops: zip(colors, places).map { c, at in Gradient.Stop(color: .p3(c.0, c.1, c.2), location: at) }, startPoint: .top, endPoint: .bottom)
    }
}

/// Behind a card or a call: the person's poster, the colour of their letters, or the violet.
struct PersonBackdrop: View {
    enum Place { case card, call, list }
    let picture: PersonPicture?
    var place = Place.card
    /// In a call: the name in the poster's own letters, behind the person (posters with a design only).
    var name: String?

    var body: some View {
        if let id = picture?.id, picture?.photo != nil, let image = AppModel.shared.photos.poster(id) {
            GeometryReader { g in
                let w = g.size.width, h = w / PhotoFrame.poster
                // On a card the face moves up to make room for the boxes, and the photo runs out into the dark under them.
                let up = h * 0.149
                ZStack(alignment: .top) {
                    Color.black
                    if place == .list {   // text all over it: only the photo's colours are left
                        Image(uiImage: image).resizable().scaledToFill().frame(width: w, height: g.size.height).blur(radius: 60, opaque: true)
                        Color.black.opacity(0.5)
                    } else if place == .call {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: w, height: g.size.height).clipped()
                        LinearGradient(stops: [.init(color: .black.opacity(0.4), location: 0), .init(color: .clear, location: 0.3),
                                               .init(color: .clear, location: 0.45), .init(color: .black.opacity(0.6), location: 0.85)],
                                       startPoint: .top, endPoint: .bottom)
                        if let name, let design = picture?.photo?.design {
                            PosterName(name: name, style: design.name)
                            if let front = AppModel.shared.photos.front(id) {
                                Image(uiImage: front).resizable().scaledToFill().frame(width: w, height: g.size.height).clipped()
                            }
                        }
                    } else {
                        Image(uiImage: image).resizable().frame(width: w, height: h).offset(y: -up).blur(radius: 26)
                            .mask(Self.fade(from: 0.6, to: 0.84))
                        Image(uiImage: image).resizable().frame(width: w, height: h).offset(y: -up)
                            .mask(Self.fade(from: 0.54, to: 0.66))
                        LinearGradient(stops: [.init(color: .black.opacity(0.12), location: 0), .init(color: .clear, location: 0.14),
                                               .init(color: .clear, location: 0.4), .init(color: .black.opacity(0.45), location: 0.66)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                }
                .frame(width: w, height: g.size.height, alignment: .top).clipped()
            }
        } else if let look = picture?.look {
            ZStack {
                LinearGradient(colors: [look.color(look.top), look.color(look.bottom)], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
            }
        } else {
            Backdrop()
        }
    }

    private static func fade(from: CGFloat, to: CGFloat) -> LinearGradient {
        LinearGradient(stops: [.init(color: .black, location: from), .init(color: .clear, location: to)], startPoint: .top, endPoint: .bottom)
    }
}

extension PersonPicture.Look {
    func color(_ c: [Double]) -> Color { .p3(c[0], c[1], c[2]) }
}

/// A clear lens: light gathers at its top and bottom edge, the sides are shaded.
struct Lens: View {
    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.025))
            Circle().stroke(Self.shade, lineWidth: 5).blur(radius: 1.1)
            Circle().stroke(Self.light, lineWidth: 15).blur(radius: 5).opacity(0.36)
            Circle().stroke(Self.light, lineWidth: 7).blur(radius: 1.1).opacity(0.34)
            Circle().stroke(Self.light, lineWidth: 3.4)
        }
        .clipShape(Circle())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let light = LinearGradient(stops: [
        glint(1, 0), glint(0.72, 0.03), glint(0.42, 0.07), glint(0.12, 0.117), glint(0, 0.16),
        glint(0, 0.84), glint(0.12, 0.883), glint(0.42, 0.93), glint(0.72, 0.97), glint(1, 1),
    ], startPoint: .top, endPoint: .bottom)
    private static let shade = LinearGradient(stops: [dusk(0, 0.12), dusk(0.42, 0.24), dusk(0.42, 0.76), dusk(0, 0.88)],
                                              startPoint: .top, endPoint: .bottom)

    private static func glint(_ opacity: Double, _ at: CGFloat) -> Gradient.Stop { .init(color: Color.white.opacity(opacity), location: at) }
    private static func dusk(_ opacity: Double, _ at: CGFloat) -> Gradient.Stop { .init(color: Color.p3(26, 24, 64).opacity(opacity), location: at) }
}

/// The large round picture (or initials behind a lens) at the top of a card.
struct CardAvatar: View {
    let name: String
    var photo: String?
    var look: PersonPicture.Look?
    var size = CardSize.contacts

    var body: some View {
        if look == nil, photo != nil {
            Avatar(name: name, photo: photo, size: size.side)
        } else {
            Group {
                if let emoji = look?.emoji {
                    Text(verbatim: emoji).font(.system(size: size.letters * 1.15))
                } else if let t = AvatarImage.initials(name) {
                    Text(verbatim: t).font(look.map { Font($0.font(size.letters) as CTFont) } ?? .system(size: size.letters, weight: .regular, design: .rounded))
                        .environment(\.legibilityWeight, .regular)   // the same strokes with Bold Text on, as in Contacts
                } else {
                    Image(systemName: "person.fill").font(.system(size: size.letters * 0.94))
                }
            }
            .foregroundStyle(.white.opacity(look?.emoji == nil ? 0.9 : 1))
            .frame(width: size.side, height: size.side)
            .background(Lens())
        }
    }
}

/// Picture, name and round buttons at the top of a card.
struct CardHeader<Actions: View>: View {
    let name: String
    var avatarName: String?
    var photo: String?
    var picture: PersonPicture?
    var size = CardSize.contacts
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            if picture?.photo != nil {
                Color.clear.frame(height: size.side + 90)   // the poster is behind the card
            } else {
                CardAvatar(name: avatarName ?? name, photo: photo, look: picture?.look, size: size)
            }
            Text(name).font(.v(.title2).weight(.bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6).lineLimit(2)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .padding(.top, size.name)
            HStack(spacing: size.gap) { actions }.padding(.top, size.actions).padding(.bottom, size.foot)
        }
        .frame(maxWidth: .infinity)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
}

private struct SearchOnDemand: ViewModifier {
    @Binding var text: String
    @Binding var shown: Bool
    let prompt: LocalizedStringKey

    func body(content: Content) -> some View {
        if #available(iOS 17, *) {
            if shown {
                content.searchable(text: $text, isPresented: $shown, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(prompt))
                    .onDisappear { text = "" }
            } else { content }
        } else {
            content.searchable(text: $text, prompt: Text(prompt))
        }
    }
}

/// The face of a round button, in the colours the system's clear glass gave it (measured on the owner's iPhone).
struct RoundFace: View {
    let on: Bool
    var light: Double = 1

    var body: some View {
        if on { Circle().fill(.white) } else {
            Circle().fill(.white.opacity(1 - 0.862 * (1 - 0.13 * light)))
                // The light gathers inside the upper and lower edge…
                .overlay {
                    Circle().strokeBorder(edge([0.16, 0.02, 0, 0.02, 0.12]), lineWidth: 5).blur(radius: 2).clipShape(Circle())
                }
                // …and on the rim.
                .overlay { Circle().strokeBorder(edge([0.95, 0.4, 0.28, 0.4, 0.9]), lineWidth: 1) }
        }
    }

    private func edge(_ whites: [Double]) -> LinearGradient {
        LinearGradient(colors: whites.map { Color.white.opacity($0) }, startPoint: .top, endPoint: .bottom)
    }
}
