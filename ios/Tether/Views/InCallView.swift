import Perception
import SwiftUI
@_spi(TetherApp) import TetherCore

/// Full-screen call UI in the style of the iOS Phone app: caller and status on top, a 3×2 grid of
/// round controls, the red end button centred below. Actions go through CallKit so the system
/// call state (lock screen, Dynamic Island, AirPods buttons) stays in sync.
struct InCallView: View {
    @Environment(\.appModel) private var model
    #if DEBUG
    @State private var keypad = ProcessInfo.processInfo.arguments.contains("-TetherDemoKeypad")
    #else
    @State private var keypad = false
    #endif
    @State private var typed = ""
    @ObservedObject private var recordings = CallRecordings.shared
    @State private var askRecord = false
    @AppStorage("register.record.told") private var recordTold = false

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        if let call = model.callScreen {
            ZStack {
                background(call)
                VStack(spacing: 0) {
                    header(call)
                        .padding(.top, 60)
                    Spacer()
                    if keypad {
                        KeypadPad(typed: $typed) { d in model.calls.dtmf(call.uuid, d) }
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else if call.state == "ringing" {
                        incomingControls(call)
                    } else {
                        controls(call)
                    }
                    if keypad || call.state == "ringing" { Spacer() }
                    bottomRow(call)
                        .padding(.bottom, 48)
                }
                .padding(.horizontal, 32)
            }
            .foregroundStyle(.white)
            .preferredColorScheme(.dark)
            .animation(.easeInOut(duration: 0.2), value: keypad)
            .onChangeCompat(of: call.uuid) { _ in keypad = false; typed = "" }
            .alert("Record this call?", isPresented: $askRecord) {
                Button("Record") { recordTold = true; model.startRecording() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Tell the other person first. In many places it is against the law to record someone who does not know. The recording stays on this iPhone.")
            }
        }
    }

    private func background(_ call: CallScreen) -> some View {
        ZStack {
            Color.black
            if let picture = model.picture(for: call.number) {
                PersonBackdrop(picture: picture, place: .call, name: posterName(call))
            } else if let img = photo(call) {
                // Like a contact poster: the caller's photo fills the screen, softened so the controls stay readable.
                GeometryReader { geo in
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                        .blur(radius: 28, opaque: true)
                }
                LinearGradient(colors: [.black.opacity(0.25), .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
            } else {
                CallWallpaper()
            }
        }
        .ignoresSafeArea()
    }

    /// The name is part of the poster: large, where Customize showed it. Not over the keypad.
    private func posterName(_ call: CallScreen) -> String? {
        guard !keypad, model.picture(for: call.number)?.photo?.design != nil else { return nil }
        return call.name ?? model.formatted(call.number)
    }

    private func photo(_ call: CallScreen) -> UIImage? {
        guard let b64 = model.photo(for: call.number), let data = Data(base64Encoded: b64) else { return nil }
        return UIImage(data: data)
    }

    private func header(_ call: CallScreen) -> some View {
        VStack(spacing: 8) {
            HStack {
                Button { model.showCallScreen = false; model.callScreenDismissed = true } label: {
                    Image(systemName: "chevron.down").font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36).background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(Text("Hide call screen"))
                .accessibilityIdentifier("incall.hide")
                Spacer()
                if let sim = model.simName(call.sub) {
                    Label(sim, systemImage: "simcard").font(.v(.footnote).weight(.medium)).opacity(0.7)
                }
            }
            // The time over the name, as on the iPhone's call screen.
            CallStatusText(call: call)
                .font(.system(size: 20))
                .opacity(0.7)
                .accessibilityIdentifier("incall.status")
            if keypad && !typed.isEmpty {
                Text(typed).font(.system(size: 36, weight: .regular)).lineLimit(1).minimumScaleFactor(0.5).truncationMode(.head)
                    .environment(\.layoutDirection, .leftToRight)
            } else if posterName(call) != nil {
                // Its place under the time; it is drawn with the poster.
                Color.clear.frame(height: max(60, UIScreen.main.bounds.height * PosterPlace.box.maxY - 198)).accessibilityHidden(true)
            } else {
                Text(call.name ?? model.formatted(call.number))
                    .font(.system(size: 34, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.5)
            }
            RecordingBadge(call: call.uuid)
            if CallAudioNotice.forCall(state: call.state, helper: model.status?.helper) == .needsWifi {
                // The Android phone's audio helper is down and cannot start without Wi-Fi: the call has no audio at all.
                Label("No call audio: turn on Wi-Fi on the Android phone for a moment.", systemImage: "speaker.slash.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(.yellow)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    .accessibilityIdentifier("incall.noAudio")
            }
            if let w = model.micWarning, call.state != "ended" {
                // The other side cannot hear this iPhone (#14): say it where the call is, not only in the Link tab.
                Label(Microphone.text(w), systemImage: "mic.slash.fill")
                    .font(.v(.footnote).weight(.medium)).foregroundStyle(.yellow)
                    .multilineTextAlignment(.center).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func controls(_ call: CallScreen) -> some View {
        let enabled = call.state != "ended"
        return Grid(horizontalSpacing: CallFace.gap, verticalSpacing: 27) {
            GridRow {
                if call.routes.contains(where: { !$0.kind.isBuiltIn }) {
                    AudioRouteMenu(call: call) { model.calls.selectRoute($0) }
                } else {
                    RoundControl(icon: "speaker.wave.3.fill", label: "Speaker", on: call.speaker) {
                        model.calls.setSpeaker(!call.speaker)
                    }
                    .accessibilityIdentifier("incall.speaker")
                }
                RoundControl(icon: "pause.fill", label: "Hold", on: call.held) {
                    model.calls.setHeld(call.uuid, !call.held)
                }
                .disabled(call.state != "active" && call.state != "holding")
                .accessibilityIdentifier("incall.hold")
                RoundControl(icon: "mic.slash.fill", label: "Mute", on: call.muted) {
                    model.calls.setMuted(call.uuid, !call.muted)
                }
                .accessibilityIdentifier("incall.mute")
            }
            .disabled(!enabled)
            GridRow {
                RoundMenu(icon: "ellipsis", label: "More", on: false, id: "incall.more") {
                    Button {
                        model.showCallScreen = false; model.callScreenDismissed = true; Router.shared.tab = .contacts
                    } label: { Label("Contacts", systemImage: "person.crop.circle") }
                        .accessibilityIdentifier("incall.contacts")
                    Button {
                        model.showCallScreen = false; model.callScreenDismissed = true; Router.shared.write(to: call.number)
                    } label: { Label("Message", systemImage: "message") }
                    if recordings.current?.call == call.uuid {
                        Button { model.stopRecording() } label: { Label("Stop Recording", systemImage: "stop.circle") }
                            .accessibilityIdentifier("incall.record")
                    } else {
                        Button { if recordTold { model.startRecording() } else { askRecord = true } } label: { Label("Record Call", systemImage: "record.circle") }
                            .disabled(!model.canRecord)
                            .accessibilityIdentifier("incall.record")
                    }
                }
                .disabled(!enabled)
                VStack(spacing: 8) {
                    endButton(call)
                    Text("End").font(.system(size: CallFace.label))
                }
                RoundControl(icon: "circle.grid.3x3.fill", label: "Keypad", on: false) { keypad = true }
                    .disabled(!enabled)
                    .accessibilityIdentifier("incall.keypad")
            }
        }
        .padding(.bottom, 24)
    }

    /// During a busy / failure tone End stays: it stops the tone at once.
    private func endButton(_ call: CallScreen) -> some View {
        CallButton(color: .endRed, icon: "phone.down.fill") { model.calls.end(call.uuid) }
            .accessibilityIdentifier("incall.end")
            .disabled(call.state == "ended" && call.endTone == nil)
            .opacity(call.state == "ended" && call.endTone == nil ? 0.5 : 1)
    }

    private func incomingControls(_ call: CallScreen) -> some View {
        HStack {
            VStack(spacing: 10) {
                CallButton(color: .endRed, icon: "phone.down.fill") { model.calls.end(call.uuid) }
                    .accessibilityIdentifier("incall.decline")
                Text("Decline").font(.v(.footnote))
            }
            Spacer()
            VStack(spacing: 10) {
                CallButton(color: .green, icon: "phone.fill") { model.calls.answer(call.uuid) }
                    .accessibilityIdentifier("incall.accept")
                Text("Accept").font(.v(.footnote))
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder private func bottomRow(_ call: CallScreen) -> some View {
        if keypad && call.state != "ringing" {
            ZStack {
                endButton(call)
                HStack {
                    Spacer()
                    Button("Hide") { keypad = false }.font(.system(size: 17)).padding(.trailing, 8)
                        .accessibilityIdentifier("incall.keypad.hide")
                }
            }
        }
    }
}

/// "calling…", "00:42", "on hold", "Call ended" – ticking once a second.
struct CallStatusText: View {
    let call: CallScreen

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            Text(status(at: ctx.date)).monospacedDigit()
        }
    }

    private func status(at now: Date) -> String {
        switch call.state {
        case "dialing", "connecting": String(localized: "calling…")
        case "ringing": String(localized: "Incoming call")
        case "holding": String(localized: "On hold")
        case "ended":
            switch call.endTone {
            case .busy: String(localized: "Busy")
            case .congestion: String(localized: "Call failed")
            case nil: String(localized: "Call ended")
            }
        default:
            if let t = call.connectedAt {
                Fa.duration(Int(now.timeIntervalSince(t)))
            } else { "" }
        }
    }
}

/// The call's audio menu once a headset, car or other accessory is available (like the Phone app's "Audio"):
/// iPhone, Speaker and each accessory, with the current one checked. It follows routes chosen elsewhere.
struct AudioRouteMenu: View {
    let call: CallScreen
    let select: (String) -> Void

    static func icon(_ k: RouteKind) -> String {
        switch k {
        case .receiver: "iphone"
        case .speaker: "speaker.wave.3.fill"
        case .bluetooth: "headphones"
        case .car: "car.fill"
        case .wired: "headphones"
        case .usb: "cable.connector"
        case .airPlay: "airplayaudio"
        case .other: "speaker.wave.2.fill"
        }
    }

    var body: some View {
        let onAccessory = !call.route.isBuiltIn
        RoundMenu(icon: Self.icon(call.route == .receiver ? .speaker : call.route), label: "Audio", on: onAccessory || call.speaker,
                  id: "incall.audio") {
            ForEach(call.routes) { r in
                Button { select(r.id) } label: {
                    if r.id == call.selectedRoute { Label(r.id == RouteOption.speakerID ? String(localized: "Speaker") : r.name, systemImage: "checkmark") }
                    else { Label(r.id == RouteOption.speakerID ? String(localized: "Speaker") : r.name, systemImage: Self.icon(r.kind)) }
                }
            }
        }
    }
}

/// A round control that opens a menu. Only the symbol is the menu's label: iOS lifts a menu's label off the screen and
/// puts it back, and with the button's face in it the face was left beside its place.
struct RoundMenu<Items: View>: View {
    let icon: String
    let label: LocalizedStringKey
    let on: Bool
    let id: String
    @ViewBuilder let items: () -> Items
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        VStack(spacing: CallFace.under) {
            Menu(content: items) { ControlIcon(icon: icon, on: on).contentShape(Circle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier(id)
                .clearGlass(on: on)
            ControlName(label: label).accessibilityHidden(true)
        }
        .opacity(enabled ? 1 : 0.45)
    }
}

struct RoundControl: View {
    let icon: String
    let label: LocalizedStringKey
    let on: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            ControlFace(icon: icon, label: label, on: on)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The measures of the call's round buttons, as shares of the iPhone's width: Apple's call screen.
@MainActor enum CallFace {
    static let width = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height, 440)
    static let side = (width * 0.1985).rounded()
    static let gap = (width * 0.1005).rounded()
    static let label: CGFloat = 15
    static let under: CGFloat = 8
}

struct ControlIcon: View {
    let icon: String
    let on: Bool

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: CallFace.side * 0.31, weight: .regular))
            .frame(width: CallFace.side, height: CallFace.side)
            .foregroundStyle(on ? Color.black : Color.white)
    }
}

struct ControlName: View {
    let label: LocalizedStringKey
    var body: some View { Text(label).font(.system(size: CallFace.label)).foregroundStyle(.white).fixedSize() }
}

/// A round control's look: clear glass, or white while it is on, with its name below.
struct ControlFace: View {
    let icon: String
    let label: LocalizedStringKey
    let on: Bool

    var body: some View {
        VStack(spacing: CallFace.under) {
            ControlIcon(icon: icon, on: on).clearGlass(on: on)
            ControlName(label: label)
        }
    }
}

struct CallButton: View {
    let color: Color
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: CallFace.side * 0.31, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: CallFace.side, height: CallFace.side)
                .background(color, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(icon.contains("down") ? "End" : icon.contains("xmark") ? "Decline" : "Answer"))
    }
}

/// DTMF keypad shown inside the call screen.
struct KeypadPad: View {
    @Binding var typed: String
    let send: (String) -> Void
    private let keys: [[(String, String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")],
    ]

    var body: some View {
        VStack(spacing: 16) {
            ForEach(keys.indices, id: \.self) { r in
                HStack(spacing: CallFace.gap * 0.6) {
                    ForEach(keys[r], id: \.0) { k in
                        Button {
                            typed.append(k.0)
                            send(k.0)
                        } label: {
                            VStack(spacing: 0) {
                                Text(k.0).font(.system(size: 34, weight: .regular))
                                if !k.1.isEmpty { Text(k.1).font(.system(size: 10, weight: .semibold)).opacity(0.7) }
                            }
                            .frame(width: CallFace.side, height: CallFace.side)
                            .clearGlass()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("dtmf.\(k.0)")
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Green strip on top of the app while a call runs with the call screen hidden.
struct ReturnToCallBanner: View {
    @Environment(\.appModel) private var model

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        if let call = model.callScreen, !model.showCallScreen, call.state != "ended" {
            Button {
                model.callScreenDismissed = false
                model.showCallScreen = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                    Text("Touch to return to call").font(.v(.footnote).weight(.semibold))
                    Spacer()
                    CallStatusText(call: call).font(.v(.footnote))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Color.green)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("call.return")
        }
    }
}
