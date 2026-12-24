import LocalAuthentication
import SwiftUI
import UIKit

/// SimBridge: the app asks for Face ID (or the passcode) when it is opened, if its owner switched that on. Calls ring and
/// are answered without it: the call screen shows over the lock, and the lock is back when it goes. A window above
/// everything covers sheets and the picture in the app switcher too.
@MainActor
final class AppLock: ObservableObject {
    static let shared = AppLock()
    private static let key = "simbridge.lock"

    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: AppLock.key)
    /// Nothing is shown until the owner proved who they are.
    @Published private(set) var locked = UserDefaults.standard.bool(forKey: AppLock.key)
    @Published var problem: String?
    private var window: UIWindow?
    private var asking = false
    /// Face ID was already shown for this opening: after a cancel only the button asks again.
    private var asked = false
    private var active = true

    /// On and off both need the owner.
    func set(_ on: Bool) {
        Task {
            guard await prove(on ? String(localized: "Turn on Face ID for this app") : String(localized: "Turn off Face ID for this app")) else { objectWillChange.send(); return }
            enabled = on; locked = false; problem = nil
            UserDefaults.standard.set(on, forKey: Self.key)
        }
    }

    func phase(_ p: ScenePhase) {
        guard enabled || window != nil else { return }
        switch p {
        case .background: if enabled { locked = true; asked = false }; active = false
        case .inactive: active = false
        default: active = true
        }
        update()
        if active, locked, !asked { unlock() }
    }

    /// Shows or takes away the cover.
    func update() {
        let model = AppModel.shared
        let call = model.showCallScreen && model.callScreen != nil
        // Inactive for a moment (the app switcher, Control Center): covered, but no Face ID on coming back.
        let covered = enabled && !call && (locked || (!active && !asking))
        if covered, window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            let w = UIWindow(windowScene: scene)
            w.windowLevel = .alert + 1
            w.rootViewController = UIHostingController(rootView: LockView().environment(\.locale, Fa.locale))
            w.isHidden = false
            window = w
        } else if !covered, let w = window {
            w.isHidden = true
            window = nil
        }
        if covered, active, locked, !asked { unlock() }   // a call ended over the lock
    }

    func unlock() {
        guard locked, !asking else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-TetherDemoLock") { return }   // screenshots
        #endif
        asked = true
        Task {
            if await prove(String(localized: "Unlock your calls and messages")) { locked = false }
            update()
        }
    }

    /// Face ID, Touch ID or the iPhone's passcode.
    private func prove(_ why: String) async -> Bool {
        asking = true
        defer { asking = false }
        do { return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: why) } catch {
            // Without a passcode nothing can be asked, and locking the owner out for good would help nobody.
            if (error as? LAError)?.code == .passcodeNotSet {
                problem = String(localized: "Set a passcode on this iPhone first.")
                return locked
            }
            return false
        }
    }

    #if DEBUG
    func demo() { enabled = true; locked = true; update() }
    #endif
}

/// What the lock shows.
private struct LockView: View {
    @ObservedObject private var lock = AppLock.shared

    var body: some View {
        ZStack {
            Backdrop().ignoresSafeArea()
            if lock.locked {
                VStack(spacing: 18) {
                    Image(systemName: "lock.fill").font(.system(size: 44, weight: .regular))
                    Button { lock.unlock() } label: {
                        Text("Unlock").fontWeight(.semibold).padding(.horizontal, 26).frame(height: 48)
                            .contentShape(Capsule()).glass(in: Capsule(), fallback: .white.opacity(0.16))
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("lock.unlock")
                }
                .foregroundStyle(.white)
            }
        }
        .environment(\.colorScheme, .dark)
    }
}

/// In Settings.
struct LockSection: View {
    @ObservedObject private var lock = AppLock.shared

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { lock.enabled }, set: { lock.set($0) })) { Label("Require Face ID", systemImage: "faceid") }
                .accessibilityIdentifier("settings.lock")
            if let p = lock.problem { Text(p).font(.v(.footnote)).foregroundStyle(.orange) }
        } footer: {
            JustifiedText("Opening the app asks for Face ID or the passcode. Calls still ring and are answered without it.")
        }
    }
}
