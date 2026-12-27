import PhotosUI
import SwiftUI
import TetherCore

/// The owner's wallpaper, blurred, or the violet while none was chosen.
struct CallWallpaper: View {
    @ObservedObject private var background = CallBackground.shared

    var body: some View {
        look.onAppear { background.load() }
    }

    @ViewBuilder private var look: some View {
        if let picture = background.shown {
            GeometryReader { g in
                Image(uiImage: picture).resizable().interpolation(.high).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped()
            }
            .accessibilityHidden(true)
        } else {
            Backdrop()
        }
    }
}

/// Settings › Call Background: a small call screen to see it on, and the photo to choose.
struct CallBackgroundSection: View {
    @ObservedObject private var background = CallBackground.shared
    @State private var picking = false
    @State private var item: PhotosPickerItem?
    @State private var working = false
    @State private var failed = false

    var body: some View {
        Section {
            HStack(spacing: 18) {
                sample
                VStack(alignment: .leading, spacing: 12) {
                    Text(background.picture == nil ? "Choose the photo of your wallpaper. It is blurred like behind the iPhone's own calls." : "This is how a call looks.")
                        .font(.v(.subheadline)).foregroundStyle(.secondary)
                    Button { picking = true } label: {
                        HStack(spacing: 8) {
                            if working { ProgressView() } else { Image(systemName: "photo") }
                            Text(background.picture == nil ? "Choose Wallpaper" : "Change Wallpaper")
                        }
                        .fontWeight(.medium)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).disabled(working)
                    .accessibilityIdentifier("callBackground.choose")
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            if background.picture != nil {
                Toggle("Use My Wallpaper", isOn: $background.on).accessibilityIdentifier("callBackground.on")
            }
        } header: {
            Text("Call Background")
        } footer: {
            JustifiedText("iOS does not let apps read the wallpaper: when you change it, choose it here again. People with a poster keep their poster.")
        }
        .photosPicker(isPresented: $picking, selection: $item, matching: .images)
        .onChangeCompat(of: item) { chosen in
            guard let chosen else { return }
            item = nil; working = true
            Task {
                let data = try? await chosen.loadTransferable(type: Data.self)
                var fine = false
                if let data { fine = await background.choose(data) }
                working = false; failed = !fine
            }
        }
        .alert("This photo could not be opened", isPresented: $failed) { Button("OK") {} }
    }

    /// A call screen in small.
    private var sample: some View {
        ZStack {
            CallWallpaper()
            VStack(spacing: 3) {
                Text(verbatim: "0:46").font(.system(size: 7)).opacity(0.7)
                Text("Name").font(.system(size: 13, weight: .semibold))
                Spacer()
                ForEach(0..<2, id: \.self) { r in
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { c in Circle().fill(r == 1 && c == 1 ? Color.endRed : .white.opacity(0.2)).frame(width: 19, height: 19) }
                    }
                    .padding(.top, 5)
                }
            }
            .padding(.top, 24).padding(.bottom, 20)
        }
        .foregroundStyle(.white)
        .frame(width: 92, height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Call Background")).accessibilityIdentifier("callBackground.sample")
    }
}
