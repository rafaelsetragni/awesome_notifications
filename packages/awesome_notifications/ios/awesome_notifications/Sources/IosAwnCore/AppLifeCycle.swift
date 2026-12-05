import Foundation

/// The app's current lifecycle, as the original core's `LifeCycleManager`: the
/// platform bridge (iOS / macOS plugin) feeds it from the app's state changes,
/// and the core stamps it on the events it registers (created, and displayed
/// while the app is running). Kept here, Flutter- and UIKit/AppKit-free, so the
/// core stays usable without an application object (e.g. an app extension).
public enum AppLifeCycle {

    private static let lock = NSLock()
    private static var value: NotificationLifeCycle = .foreground
    private static var active = true

    /// Where the app keeps its lifecycle in the App Group (0.12.1
    /// `LifeCycleManager`), for its Notification Service Extension.
    static let sharedKey = "awn.lifeCycle"

    /// Whether this process reads the app's lifecycle from the App Group (an
    /// extension) instead of keeping its own.
    static var readsShared = AwesomeAppGroup.shared.isExtension

    /// Whether the process exists. `kill` with no signal only asks: the sandbox
    /// refuses it for another live process (`EPERM`), and the system answers
    /// `ESRCH` when there's no such process.
    static var isProcessAlive: (Int32) -> Bool = { pid in
        kill(pid, 0) == 0 || errno != ESRCH
    }

    /// The app's lifecycle. In an extension, the one the app last saved in the
    /// App Group, with the app's process: a push built there is stamped with
    /// the app's state, as 0.12.1 did (terminated while the app never saved
    /// one), and terminated when the app's process no longer exists.
    public static var current: NotificationLifeCycle {
        get {
            if readsShared {
                let saved = AwesomeAppGroup.shared.value(forKey: sharedKey) as? [String]
                guard let saved,
                      let lifeCycle = saved.first.flatMap(NotificationLifeCycle.init(rawValue:))
                else { return .terminated }
                // The app closed from the app switcher is never told: its process
                // is gone, but its last state stays saved.
                if lifeCycle != .terminated, saved.count > 1, let pid = Int32(saved[1]),
                   !isProcessAlive(pid) {
                    return .terminated
                }
                return lifeCycle
            }
            lock.lock(); defer { lock.unlock() }
            return value
        }
        set {
            lock.lock(); value = newValue; lock.unlock()
            if !readsShared {
                AwesomeAppGroup.shared.set(
                    [newValue.rawValue, String(ProcessInfo.processInfo.processIdentifier)],
                    forKey: sharedKey)
            }
        }
    }

    /// Whether the system asks the app before presenting its notifications
    /// (`willPresent`). On macOS a visible app that isn't the active one is still
    /// in foreground, but the system presents by itself.
    public static var isActive: Bool {
        get { lock.lock(); defer { lock.unlock() }; return active }
        set { lock.lock(); active = newValue; lock.unlock() }
    }
}
