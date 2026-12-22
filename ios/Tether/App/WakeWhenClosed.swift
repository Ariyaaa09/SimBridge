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
    private var background = UIBackgroundTaskIdentifier.invalid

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
        guard enabled, let manager else { status = .off; watch(nil); return }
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
        watch(allowed ? peerKey.map { WakeBeacon.uuid(peripheralKey: $0) } : nil)
    }

    private var peerKey: Data? {
        #if DEBUG
        if Self.demo { return Data(repeating: 4, count: 65) }
        #endif
        return AppModel.shared.identity.peerKey
    }

    private func watch(_ uuid: UUID?) {
        if let manager {
            let known = manager.monitoredRegions.compactMap { $0 as? CLBeaconRegion }
            for r in known where r.uuid != uuid { manager.stopMonitoring(for: r) }
            if let uuid {
                for slot in 0..<WakeBeacon.slots where !known.contains(where: { $0.uuid == uuid && $0.minor?.intValue == slot }) {
                    let r = CLBeaconRegion(uuid: uuid, major: WakeBeacon.major, minor: UInt16(slot), identifier: "wake\(slot)")
                    r.notifyEntryStateOnDisplay = true   // also when the screen lights up beside the beacon
                    manager.startMonitoring(for: r)
                }
            }
        }
        if #available(iOS 18, *) { BeaconConditions.shared.watch(uuid) }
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
        stayUntilLinked()
        // A fresh start is connecting already; an app that was only suspended begins again.
        if age > 5 { model.link.wokenByBeacon() }
    }

    /// iOS gives a region event about 10 s; the link may need a little more.
    private func stayUntilLinked() {
        guard background == .invalid else { return }
        background = UIApplication.shared.beginBackgroundTask(withName: "wake") {
            MainActor.assumeIsolatedCompat { WakeWhenClosed.shared.endStay() }
        }
        Task { @MainActor in
            for _ in 0..<50 where !AppModel.shared.linkState.isConnected { try? await Task.sleep(for: .milliseconds(500)) }
            try? await Task.sleep(for: .seconds(2))
            WakeWhenClosed.shared.endStay()
        }
    }

    private func endStay() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }

    #if DEBUG
    /// -TetherDemoWake: switched on, with a made-up phone's beacon (the Simulator).
    static let demo = ProcessInfo.processInfo.arguments.contains("-TetherDemoWake")
    #endif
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
    private var monitor: CLMonitor?
    private var listening: Task<Void, Never>?
    private var queue: Task<Void, Never>?

    func watch(_ uuid: UUID?) {
        if uuid == nil, UserDefaults.standard.string(forKey: Self.key) == nil { return }   // never used
        let before = queue
        queue = Task { @MainActor in
            await before?.value
            await self.apply(uuid)
        }
    }

    private func apply(_ uuid: UUID?) async {
        let m: CLMonitor
        if let monitor { m = monitor } else { m = await CLMonitor("SimBridgeWake"); monitor = m }
        // The conditions outlive the app: add them again only for another phone.
        if UserDefaults.standard.string(forKey: Self.key) != uuid?.uuidString {
            for slot in 0..<WakeBeacon.slots {
                await m.remove("wake\(slot)")
                if let uuid {
                    await m.add(CLMonitor.BeaconIdentityCondition(uuid: uuid, major: WakeBeacon.major, minor: UInt16(slot)),
                                identifier: "wake\(slot)", assuming: .unsatisfied)
                }
            }
            UserDefaults.standard.set(uuid?.uuidString, forKey: Self.key)
        }
        guard uuid != nil else { listening?.cancel(); listening = nil; return }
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
