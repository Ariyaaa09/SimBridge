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

    @ViewBuilder func tightSections() -> some View {
        if #available(iOS 17, *) { listSectionSpacing(8) } else { self }
    }

    /// The dark card a contact is shown on.
    func cardLook() -> some View {
        scrollContentBackground(.hidden)
            .background(Backdrop().ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(.white)
            .tightSections()
    }
}

/// Slate to violet to near black, behind contact cards and calls.
struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: Color(red: 0.42, green: 0.45, blue: 0.54), location: 0),
                                   .init(color: Color(red: 0.31, green: 0.27, blue: 0.44), location: 0.38),
                                   .init(color: Color(red: 0.20, green: 0.17, blue: 0.33), location: 0.65),
                                   .init(color: Color(red: 0.08, green: 0.06, blue: 0.16), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 0.35, green: 0.22, blue: 0.50).opacity(0.7), .clear],
                           center: .init(x: 0, y: 0.45), startRadius: 0, endRadius: 320)
        }
    }
}

/// The large round picture (or initials on glass) at the top of a card.
struct CardAvatar: View {
    let name: String
    var photo: String?

    var body: some View {
        if photo != nil {
            Avatar(name: name, photo: photo, size: 200)
        } else {
            Group {
                if let t = AvatarImage.initials(name) {
                    Text(verbatim: t).font(.system(size: 92, weight: .light, design: .rounded))
                } else {
                    Image(systemName: "person.fill").font(.system(size: 88))
                }
            }
            .foregroundStyle(.white.opacity(0.92))
            .frame(width: 200, height: 200)
            .glass(in: Circle(), fallback: .white.opacity(0.08))
        }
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
