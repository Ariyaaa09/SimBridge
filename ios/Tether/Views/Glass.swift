import SwiftUI

/// The materials of the iPhone's own Phone and Messages: Liquid Glass on iOS 26, a plain fill before it.
extension View {
    @ViewBuilder func glass<S: Shape>(in shape: S, tint: Color? = nil, fallback: Color = Color(.systemGray5)) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            background(tint ?? fallback, in: shape)
        }
        #else
        background(tint ?? fallback, in: shape)
        #endif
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
    @ViewBuilder func cardSpacing() -> some View {
        if #available(iOS 17, *) { listSectionSpacing(7).contentMargins(.top, 20, for: .scrollContent) } else { self }
    }

    /// The dark card a contact is shown on.
    func cardLook() -> some View {
        scrollContentBackground(.hidden)
            .background(Backdrop().ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(.white)
            .cardSpacing()
    }
}

extension Color {
    /// 0…255 in Display P3, the space the iPhone's own screens are measured in.
    static func p3(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(.displayP3, red: r / 255, green: g / 255, blue: b / 255) }

    /// The violet glass of the boxes on a contact card.
    static let cardBox = p3(150, 125, 235).opacity(0.165)
    /// The call button of the keypad.
    static let dialGreen = p3(59, 124, 58)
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
    private let side: CGFloat = 225

    var body: some View {
        if photo != nil {
            Avatar(name: name, photo: photo, size: side)
        } else {
            Group {
                if let t = AvatarImage.initials(name) {
                    Text(verbatim: t).font(.system(size: 106, weight: .regular, design: .rounded))
                        .environment(\.legibilityWeight, .regular)   // the same strokes with Bold Text on, as in Contacts
                } else {
                    Image(systemName: "person.fill").font(.system(size: 100))
                }
            }
            .foregroundStyle(.white.opacity(0.9))
            .frame(width: side, height: side)
            .background(Lens())
        }
    }
}

/// Picture, name and round buttons at the top of a card.
struct CardHeader<Actions: View>: View {
    let name: String
    var avatarName: String?
    var photo: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            CardAvatar(name: avatarName ?? name, photo: photo)
            Text(name).font(.v(.title2).weight(.bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6).lineLimit(2)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .padding(.top, 21)
            HStack(spacing: 7) { actions }.padding(.top, 14.5).padding(.bottom, 13)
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
