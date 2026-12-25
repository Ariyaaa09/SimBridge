import Foundation

// The iPhone app's audio-route policy. It is SPI (`@_spi(TetherApp) import TetherCore`), not part of the SDK's
// stable API: it may change in any release.

/// Call-audio routes, decided without AVFoundation so the rules can be tested: the app maps
/// `AVAudioSession.Port` raw values and port UIDs onto these and applies the resulting plan.
@_spi(TetherApp) public enum RouteKind: String, Sendable, Equatable, CaseIterable {
    case receiver, speaker, bluetooth, car, wired, usb, airPlay, other

    /// Classifies an `AVAudioSession.Port` raw value (input or output).
    public init(port: String) {
        switch port {
        case "Receiver", "MicrophoneBuiltIn": self = .receiver
        case "Speaker": self = .speaker
        case "BluetoothHFP", "BluetoothA2DPOutput", "BluetoothLE": self = .bluetooth
        case "CarAudio": self = .car
        case "Headphones", "HeadsetMicrophone", "LineIn", "LineOut": self = .wired
        case "USBAudio": self = .usb
        case "AirPlay": self = .airPlay
        default: self = .other
        }
    }

    /// Audio leaves the iPhone itself (receiver or loudspeaker).
    public var isBuiltIn: Bool { self == .receiver || self == .speaker }
}

/// One entry of the call screen's audio menu.
@_spi(TetherApp) public struct RouteOption: Sendable, Equatable, Identifiable {
    /// "iphone", "speaker", or the input port's UID for an accessory.
    public let id: String
    public let kind: RouteKind
    /// Shown on screen only (a device's own name); never logged.
    public let name: String
    public init(id: String, kind: RouteKind, name: String) { self.id = id; self.kind = kind; self.name = name }

    public static let iPhoneID = "iphone"
    public static let speakerID = "speaker"
}

/// An input the session offers (`availableInputs`), as port type + UID + name.
@_spi(TetherApp) public struct RoutePort: Sendable, Equatable {
    public let type: String, uid: String, name: String
    public init(type: String, uid: String, name: String) { self.type = type; self.uid = uid; self.name = name }
}

/// What to do with the session for a choice: which input to prefer (nil: none / leave it to the system) and
/// whether to override the output to the loudspeaker.
@_spi(TetherApp) public struct RoutePlan: Sendable, Equatable {
    public let preferredInputUID: String?
    public let speakerOverride: Bool
    public init(preferredInputUID: String?, speakerOverride: Bool) {
        self.preferredInputUID = preferredInputUID; self.speakerOverride = speakerOverride
    }
}

@_spi(TetherApp) public enum AudioRoutes {
    /// The options for the menu: iPhone and Speaker always, then each accessory input (Bluetooth hands-free,
    /// car, wired headset, USB) once, in the session's order.
    public static func options(inputs: [RoutePort], hasReceiver: Bool = true) -> [RouteOption] {
        var out: [RouteOption] = []
        if hasReceiver { out.append(RouteOption(id: RouteOption.iPhoneID, kind: .receiver, name: "iPhone")) }
        out.append(RouteOption(id: RouteOption.speakerID, kind: .speaker, name: "Speaker"))
        var seen = Set<String>()
        for p in inputs {
            let k = RouteKind(port: p.type)
            guard !k.isBuiltIn, seen.insert(p.uid).inserted else { continue }
            out.append(RouteOption(id: p.uid, kind: k, name: p.name))
        }
        return out
    }

    /// The route in use from the current outputs (an accessory wins over the built-in ports).
    public static func current(outputs: [String]) -> RouteKind {
        let kinds = outputs.map(RouteKind.init(port:))
        if let accessory = kinds.first(where: { !$0.isBuiltIn }) { return accessory }
        if kinds.contains(.speaker) { return .speaker }
        return .receiver
    }

    /// The selected option for the current route: the accessory whose UID is in use (input or output), else the
    /// built-in one.
    public static func selected(outputs: [RoutePort], inputs: [RoutePort], options: [RouteOption]) -> String {
        let used = Set((outputs + inputs).map(\.uid))
        let ids = Set(options.map(\.id))
        let playsHere = !outputs.isEmpty && current(outputs: outputs.map(\.type)).isBuiltIn
        // A hands-free device's input and output ports share their UID prefix (the Bluetooth address).
        // SimBridge: only while it plays the call. With the sound on the loudspeaker a headset may still be the microphone.
        for o in options where !playsHere && o.id != RouteOption.iPhoneID && o.id != RouteOption.speakerID {
            if used.contains(o.id) || used.contains(where: { sameDevice($0, o.id) }) { return o.id }
        }
        let kind = current(outputs: outputs.map(\.type))
        if kind == .speaker { return RouteOption.speakerID }
        if kind.isBuiltIn || !ids.contains(RouteOption.iPhoneID) { return ids.contains(RouteOption.iPhoneID) ? RouteOption.iPhoneID : RouteOption.speakerID }
        return kind.rawValue   // an output-only accessory (AirPlay…) not in the menu
    }

    /// The session changes for picking `id`. iPhone and Speaker prefer the built-in microphone, which takes the
    /// call off a hands-free device (removing only the speaker override would leave it there).
    public static func plan(for id: String, builtInMicUID: String?) -> RoutePlan {
        switch id {
        case RouteOption.iPhoneID: return RoutePlan(preferredInputUID: builtInMicUID, speakerOverride: false)
        case RouteOption.speakerID: return RoutePlan(preferredInputUID: builtInMicUID, speakerOverride: true)
        default: return RoutePlan(preferredInputUID: id, speakerOverride: false)
        }
    }

    /// SimBridge: whether the call's sound is where option [id] puts it. No output at all is a route still settling.
    public static func isOn(_ id: String, outputs: [RoutePort], inputs: [RoutePort], options: [RouteOption]) -> Bool {
        guard !outputs.isEmpty else { return false }
        switch id {
        case RouteOption.iPhoneID: return current(outputs: outputs.map(\.type)) == .receiver
        case RouteOption.speakerID: return current(outputs: outputs.map(\.type)) == .speaker
        default: return selected(outputs: outputs, inputs: inputs, options: options) == id
        }
    }

    /// The speaker button shows the real route only: on when the loudspeaker plays, whatever chose it.
    public static func speakerOn(outputs: [String]) -> Bool { current(outputs: outputs) == .speaker }

    /// The speaker choice after a route notification. Before CallKit activates the call's session the route is not the
    /// call's (it may still be another app's, or the system's default): the choice made while connecting stays until
    /// it is applied. Once the session is active, the real route is the choice, whoever made it (CallKit's own button,
    /// Control Center, a headset that took the call).
    public static func speakerWanted(previous: Bool, sessionActive: Bool, outputs: [String]) -> Bool {
        sessionActive ? speakerOn(outputs: outputs) : previous
    }

    /// The speaker choice to re-apply when the session is (re)activated: only when the call is still on the
    /// built-in ports; a headset or car that took the call wins.
    public static func reapplySpeaker(wanted: Bool, outputs: [String]) -> Bool {
        wanted && current(outputs: outputs).isBuiltIn
    }

    static func sameDevice(_ a: String, _ b: String) -> Bool {
        func base(_ s: String) -> Substring { s.split(separator: "-").first ?? Substring(s) }
        return a.count >= 12 && b.count >= 12 && base(a) == base(b)
    }
}

/// SimBridge: a route picked on the call screen, looked after until iOS has moved the call there and left it there. Asking
/// once was not enough: with the headphones playing and the iPhone's own microphone already in use, preferring that
/// microphone changes nothing ("If the input port is already part of the current audio route, this will have no
/// effect", Apple QA1799), and the engine's restart on the new route can undo the loudspeaker.
@_spi(TetherApp) public struct RouteChoice: Sendable, Equatable {
    public enum Step: Sendable, Equatable {
        /// Nothing to do now, look again.
        case wait
        /// Ask for it once more.
        case again
        /// Take hands-free devices out of the call's audio category: only the iPhone's own ports are left.
        case builtInOnly
        /// It is there and stayed.
        case done
        /// iOS does not put it there: show where the call really is.
        case giveUp
    }

    /// Seconds between the looks (about 3 s in all: Bluetooth hands-free takes a moment, so does the engine).
    public static let waits: [Double] = [0.35, 0.45, 0.6, 0.8, 1.0]

    public let id: String
    private var looks = 0
    private var askedAgain = false
    private var tookOut = false

    public init(id: String) { self.id = id }

    public var isBuiltIn: Bool { id == RouteOption.iPhoneID || id == RouteOption.speakerID }

    /// One look. `there`: the call's sound is on this option; `ownMic`: the iPhone's own microphone is the input.
    public mutating func look(there: Bool, ownMic: Bool) -> Step {
        looks += 1
        let last = looks >= Self.waits.count
        if there { return last ? .done : .wait }
        if last { return .giveUp }
        let askingHelps = !(id == RouteOption.iPhoneID && ownMic)
        if !askedAgain && askingHelps { askedAgain = true; return .again }
        if isBuiltIn && !tookOut { tookOut = true; return .builtInOnly }
        return .again
    }
}

/// The I/O formats the engine was built with; a route change that alters them needs a new graph and converters
/// (a hands-free microphone runs at 16 or 8 kHz, the built-in one at 48 kHz). Both sides of a comparison come from the
/// engine itself (its input node's and output node's hardware formats), read the same way when it is built and at
/// every event: the session's formats can differ from what the engine uses (#15), and mixing the two sources made
/// every event look like a change (channel counts differ with voice processing, 2026-11-23).
@_spi(TetherApp) public struct EngineFormat: Sendable, Equatable {
    public let inputRate: Double, inputChannels: Int, outputRate: Double, outputChannels: Int
    public init(inputRate: Double, inputChannels: Int, outputRate: Double, outputChannels: Int) {
        self.inputRate = inputRate; self.inputChannels = inputChannels
        self.outputRate = outputRate; self.outputChannels = outputChannels
    }

    /// The same graph will do: the sample rates are unchanged (the converters and the playout rate depend on them).
    /// Channel counts are not compared: a voice-processing input reports more channels than the microphone has, and
    /// the count it reports may differ between a stopped and a running engine; an engine that cannot start again on a
    /// real channel change is rebuilt by the restart's own failure path.
    public func sameGraph(_ o: EngineFormat) -> Bool { inputRate == o.inputRate && outputRate == o.outputRate }
}

@_spi(TetherApp) public enum EngineRebuild: Sendable, Equatable {
    /// Leave the engine alone.
    case keep
    /// Tear down and build a fresh engine (new graph, new converters), keeping the call's state.
    case rebuild
    /// The engine stopped itself on a configuration change but the formats are the same: start the same engine
    /// again (a fresh voice-processing engine posts another change when it starts, which looped on a real iPhone).
    case restart
    /// No usable input yet (the route is still settling): try again shortly.
    case retryLater
}

@_spi(TetherApp) public enum EngineDecision {
    /// After `AVAudioEngineConfigurationChange` or a route change while a call's session is active.
    /// - running: the engine is running; built: the formats it was built with; now: the session's formats now.
    /// - engineRunning: the audio engine itself still runs. Starting a voice-processing engine posts a configuration
    ///   change and a route change of its own on a real iPhone; rebuilding for those started the next one, in a loop
    ///   (every ~0.4 s, no uplink, seen 2026-11-23). An engine that still runs in the same formats is left alone.
    /// - recentRebuilds: rebuilds in the last few seconds; past `maxRebuilds` only a stopped engine is rebuilt.
    public static let maxRebuilds = 4

    public static func onRouteEvent(sessionActive: Bool, running: Bool, configurationChanged: Bool,
                                    built: EngineFormat?, now: EngineFormat, engineRunning: Bool = false,
                                    recentRebuilds: Int = 0) -> EngineRebuild {
        guard sessionActive else { return .keep }
        if now.inputRate <= 0 || now.inputChannels <= 0 || now.outputRate <= 0 { return .retryLater }
        if !running { return .rebuild }
        let sameFormats = built.map { $0.sameGraph(now) } ?? false
        if engineRunning && (sameFormats || recentRebuilds >= maxRebuilds) { return .keep }
        if configurationChanged {
            // The engine stopped itself: the same one again when nothing changed, a fresh graph for new formats.
            if sameFormats || recentRebuilds >= maxRebuilds { return engineRunning ? .keep : .restart }
            return .rebuild
        }
        return sameFormats ? .keep : .rebuild
    }

    /// An audio session interruption (Siri, an alarm, another app's audio) while a call's session is active.
    /// - began: iOS stops the engine; the graph and the call's state stay (CallKit holds or ends the call itself).
    /// - ended: the same engine again if it was built and only stopped, a fresh one if it is gone, nothing if it runs.
    public static func onInterruption(began: Bool, sessionActive: Bool, running: Bool, engineRunning: Bool) -> EngineRebuild {
        guard sessionActive, !began else { return .keep }
        if !running { return .rebuild }
        return engineRunning ? .keep : .restart
    }

    /// The media services were reset (mediaserverd restarted): every engine, node and converter is invalid, so a
    /// call's audio is rebuilt from scratch (the call itself stays up). Nothing to do without an active session.
    public static func onMediaServicesReset(sessionActive: Bool) -> EngineRebuild {
        sessionActive ? .rebuild : .keep
    }
}

/// When the iPhone sends its microphone to the Android phone.
@_spi(TetherApp) public enum CallUplink {
    /// Only while a call here is connected ("active"). While an outgoing call is still dialing (30 s and more) nobody
    /// hears the uplink, and sending it anyway used airtime the downlink needed and built up a backlog on the Android
    /// phone that arrived late once the call connected (the owner's calls, 2026-11-24). Nothing is sent instead: the
    /// Android phone needs no uplink before the call is active (it starts its path then and takes the first frame as
    /// the start of the sequence).
    public static func open(callStates: [String]) -> Bool { callStates.contains("active") }
}
