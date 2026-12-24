import CoreLocation
import SwiftUI
import TetherCore
import UIKit
import UserNotifications

/// SimBridge: the app keeps working after its owner swiped it away. iOS does not relaunch such an app for a Bluetooth
/// connection, but it does for a beacon region: the Android phone sends an iBeacon while it has no session with this
/// iPhone (TetherCore/WakeBeacon.swift), iOS starts the app in the background, and the link comes back.
/// Beacon regions need Location set to Always, with Precise Location. The app never asks for a position.
@MainActor
final class WakeWhenClosed: NSObject, ObservableObject {
    static let shared = WakeWhenClosed()
    private static let key = "simbridge.wake", lastKey = "simbridge.wake.last"
    /// The "Calls paused" notification of a closed app: taken back when the app is running again.
    static let closedNote = "app-closed"

    enum Status: Equatable { case off, asking, denied, needsAlways, needsPrecise, needsRefresh, on }

    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: WakeWhenClosed.key)
    @Published private(set) var status = Status.off
    /// When iOS last started the closed app for the beacon.
    @Published private(set) var lastWake = UserDefaults.standard.object(forKey: WakeWhenClosed.lastKey) as? Date

    private var manager: CLLocationManager?
    /// The switch was just turned on: go on to the second permission question.
    private var asking = false
    private var launchedAt = Date()
    private var launchedInBackground = false

    /// At every launch, early: iOS delivers the region event that started the app once a manager with a delegate exists.
    func start(inBackground: Bool) {
        launchedAt = Date()
        launchedInBackground = inBackground
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.closedNote])
        center.removeDeliveredNotifications(withIdentifiers: [Self.closedNote])
        #if DEBUG
        if Self.demo { enabled = true }
        #endif
        if enabled { makeManager() }
        refresh()
    }

    func set(_ on: Bool) {
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.key)
        if on {
            asking = true
            makeManager()
            ask()
        }
        refresh()
    }

    private func makeManager() {
        guard manager == nil else { return }
        let m = CLLocationManager()
        m.delegate = self
        manager = m
    }

    /// iOS asks in two steps: While Using first, then Always.
    private func ask() {
        guard asking, let manager else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: asking = false; manager.requestAlwaysAuthorization()
        default: asking = false
        }
    }

    /// Reads the permissions again and watches for the paired phone's beacon (or stops).
    func refresh() {
        guard enabled, let manager else { status = .off; watch([]); return }
        switch manager.authorizationStatus {
        case .notDetermined: status = .asking
        case .authorizedWhenInUse: status = .needsAlways
        case .authorizedAlways:
            if manager.accuracyAuthorization == .reducedAccuracy { status = .needsPrecise }
            else if UIApplication.shared.backgroundRefreshStatus != .available { status = .needsRefresh }
            else { status = .on }
        default: status = .denied
        }
        let allowed = status == .on || status == .needsRefresh
        watch(allowed ? peerKey.map(Self.uuids) ?? [] : [])
    }

    private var peerKey: Data? {
        #if DEBUG
        if Self.demo { return Data(repeating: 4, count: 65) }
        #endif
        return AppModel.shared.identity.peerKey
    }

    /// The beacon has another UUID every week: this week's and next week's are watched, so an app that is not opened
    /// for a week still starts. Every session with the Android phone and every start of the app reads the week again.
    private static func uuids(_ key: Data) -> [UUID] {
        let w = WakeBeacon.week(Date())
        return [w, w + 1].map { WakeBeacon.uuid(peripheralKey: key, week: $0) }
    }

    /// iOS allows an app 20 regions: 2 weeks × 4 slots here, and the same as conditions (BeaconConditions).
    static func name(_ uuid: UUID, _ slot: Int) -> String { "wake-\(uuid.uuidString.prefix(8))-\(slot)" }

    private func watch(_ uuids: [UUID]) {
        if let manager {
            let known = manager.monitoredRegions.compactMap { $0 as? CLBeaconRegion }
            for r in known where !uuids.contains(r.uuid) { manager.stopMonitoring(for: r) }
            for uuid in uuids {
                for slot in 0..<WakeBeacon.slots where !known.contains(where: { $0.uuid == uuid && $0.minor?.intValue == slot }) {
                    let r = CLBeaconRegion(uuid: uuid, major: WakeBeacon.major, minor: UInt16(slot), identifier: Self.name(uuid, slot))
                    r.notifyEntryStateOnDisplay = true   // also when the screen lights up beside the beacon
                    manager.startMonitoring(for: r)
                }
            }
        }
        if #available(iOS 18, *) { BeaconConditions.shared.watch(uuids) }
    }

    /// iOS reported the beacon (or a change of its regions), perhaps by starting this app for it.
    func noticed(_ what: String) {
        let model = AppModel.shared
        let age = Date().timeIntervalSince(launchedAt)
        LinkJournal.shared.add("wake beacon: \(what)\(launchedInBackground && age < 15 ? " (iOS started the app)" : "")")
        if launchedInBackground, age < 15 {
            launchedInBackground = false
            lastWake = Date()
            UserDefaults.standard.set(lastWake, forKey: Self.lastKey)
        }
        guard model.isPaired, !model.linkState.isConnected else { return }
        BackgroundStay.shared.extend()
        // A fresh start is connecting already; an app that was only suspended begins again.
        if age > 5 { model.link.wokenByBeacon() }
    }

    #if DEBUG
    /// -TetherDemoWake: switched on, with a made-up phone's beacon (the Simulator).
    static let demo = ProcessInfo.processInfo.arguments.contains("-TetherDemoWake")
    #endif
}

/// iOS lets an app it woke in the background run about 10 s. A new session, its first sync and the notifications in it
/// can need more (the Android phone sleeps too): while there is something to do the app asks for up to half a minute.
@MainActor
final class BackgroundStay {
    static let shared = BackgroundStay()
    private var task = UIBackgroundTaskIdentifier.invalid
    private var began = Date()
    /// Stays at least until then, even with a session: what the wake was for is still on its way.
    private var until = Date()

    func extend() {
        guard UIApplication.shared.applicationState != .active, AppModel.shared.isPaired else { return }
        until = Date().addingTimeInterval(8)
        guard task == .invalid else { return }
        began = Date()
        task = UIApplication.shared.beginBackgroundTask(withName: "link") {
            MainActor.assumeIsolatedCompat { BackgroundStay.shared.end() }
        }
        guard task != .invalid else { return }
        Task { @MainActor in
            while Date().timeIntervalSince(began) < 26 {
                try? await Task.sleep(for: .milliseconds(500))
                if AppModel.shared.linkState.isConnected, !AppModel.shared.syncing, Date() > until { break }
            }
            end()
        }
    }

    private func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

extension WakeWhenClosed: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolatedCompat { Self.shared.ask(); Self.shared.refresh() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        MainActor.assumeIsolatedCompat { Self.shared.noticed("\(id) entered") }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier
        MainActor.assumeIsolatedCompat { Self.shared.noticed("\(id) left") }
    }

    /// Also sent when the screen lights up inside a region (notifyEntryStateOnDisplay).
    nonisolated func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard state == .inside else { return }
        let id = region.identifier
        MainActor.assumeIsolatedCompat { Self.shared.noticed("\(id) is here") }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        LinkJournal.shared.add("wake beacon: \(region?.identifier ?? "-") not monitored: \(error.localizedDescription)")
    }
}

/// The same beacons through CLMonitor, Core Location's newer interface: whichever of the two iOS honours for a closed
/// app starts it. The system allows one monitor per name at a time, so every change goes through one queue of tasks.
@available(iOS 18, *)
@MainActor
final class BeaconConditions {
    static let shared = BeaconConditions()
    private static let key = "simbridge.wake.conditions"
    private static let legacyNames = (0..<4).map { "wake\($0)" }   // up to 2.2: one UUID for good
    private var monitor: CLMonitor?
    private var listening: Task<Void, Never>?
    private var queue: Task<Void, Never>?

    func watch(_ uuids: [UUID]) {
        if uuids.isEmpty, UserDefaults.standard.string(forKey: Self.key) == nil { return }   // never used
        let before = queue
        queue = Task { @MainActor in
            await before?.value
            await self.apply(uuids)
        }
    }

    private func apply(_ uuids: [UUID]) async {
        let m: CLMonitor
        if let monitor { m = monitor } else { m = await CLMonitor("SimBridgeWake"); monitor = m }
        // The conditions outlive the app: changed only for another phone or another week.
        let before = (UserDefaults.standard.string(forKey: Self.key) ?? "").split(separator: " ").compactMap { UUID(uuidString: String($0)) }
        if before != uuids {
            for n in Self.legacyNames { await m.remove(n) }
            for uuid in before where !uuids.contains(uuid) {
                for slot in 0..<WakeBeacon.slots { await m.remove(WakeWhenClosed.name(uuid, slot)) }
            }
            for uuid in uuids where !before.contains(uuid) || before.count == 1 {
                for slot in 0..<WakeBeacon.slots {
                    await m.add(CLMonitor.BeaconIdentityCondition(uuid: uuid, major: WakeBeacon.major, minor: UInt16(slot)),
                                identifier: WakeWhenClosed.name(uuid, slot), assuming: .unsatisfied)
                }
            }
            if uuids.isEmpty { UserDefaults.standard.removeObject(forKey: Self.key) }
            else { UserDefaults.standard.set(uuids.map(\.uuidString).joined(separator: " "), forKey: Self.key) }
        }
        guard !uuids.isEmpty else { listening?.cancel(); listening = nil; return }
        guard listening == nil else { return }
        listening = Task { @MainActor in
            do {
                for try await e in await m.events {
                    let id = e.identifier
                    if e.state == .satisfied { WakeWhenClosed.shared.noticed("\(id) met") }
                    else if e.state == .unsatisfied { WakeWhenClosed.shared.noticed("\(id) no longer met") }
                }
            } catch {
                LinkJournal.shared.add("wake beacon: conditions ended: \(error.localizedDescription)")
            }
        }
    }
}

/// In Settings: the switch, what is still missing, and when it last worked.
struct WakeSection: View {
    @ObservedObject private var wake = WakeWhenClosed.shared

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { wake.enabled }, set: { wake.set($0) })) {
                Label("Work when the app is closed", systemImage: "arrow.clockwise")
            }
            .accessibilityIdentifier("link.wake")
            if let missing {
                Text(missing).font(.v(.footnote)).foregroundStyle(.orange)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url).font(.v(.footnote))
                }
            }
            if wake.enabled, let d = wake.lastWake {
                LabeledContent("Last started by itself", value: d.formatted(Fa.style(date: .abbreviated, time: .shortened)))
            }
        } footer: {
            JustifiedText("After you swipe the app away, iOS starts it again in the background when the Android phone is near. iOS allows this only for apps with the Location permission; your location is never read or sent. When this is off, a swiped-away app gets no calls or messages until you open it.")
        }
    }

    private var missing: LocalizedStringKey? {
        switch wake.status {
        case .off, .asking, .on: nil
        case .denied, .needsAlways: "Not working yet: in Settings › Location choose Always."
        case .needsPrecise: "Not working yet: in Settings › Location turn on Precise Location."
        case .needsRefresh: "Background App Refresh is off for this app or for the iPhone (Low Power Mode turns it off too): turn it on in Settings."
        }
    }
}

/// Asked once after pairing: a swiped-away app hears of nothing until iOS may start it again. And said again, at most
/// every three days, while it is switched on but a permission is missing.
struct WakeQuestion: ViewModifier {
    @ObservedObject private var wake = WakeWhenClosed.shared
    @State private var asksToTurnOn = false
    @State private var asksToFix = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in look() }
            .alert("Get calls and texts when the app is closed?", isPresented: $asksToTurnOn) {
                Button("Turn On") { wake.set(true) }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("When you swipe the app away, iOS stops it, and nothing arrives until you open it. With this on, iOS starts it again when your Android phone is near. Choose Always for Location; your location is never read or sent.")
            }
            .alert("Notifications can be late", isPresented: $asksToFix) {
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("“Work when the app is closed” needs Location set to Always with Precise Location, and Background App Refresh on.")
            }
    }

    private func look() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            let model = AppModel.shared, d = UserDefaults.standard, key = "simbridge.wake.asked"
            guard !AppModel.demoMode, !AppModel.runningTests, model.isPaired, model.linkState.isConnected, model.callScreen == nil,
                  UIApplication.shared.applicationState == .active else { return }
            let last = d.double(forKey: key), now = Date().timeIntervalSince1970
            if !wake.enabled {
                if last == 0 { d.set(now, forKey: key); asksToTurnOn = true }
            } else if [.denied, .needsAlways, .needsPrecise, .needsRefresh].contains(wake.status), now - last > 3 * 86_400 {
                d.set(now, forKey: key); asksToFix = true
            }
        }
    }
}
