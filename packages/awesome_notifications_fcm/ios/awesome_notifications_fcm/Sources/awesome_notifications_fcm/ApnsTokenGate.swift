import Foundation

/// Holds the FCM token and topic requests until the APNs registration answers.
///
/// Firebase answers "No APNS token specified before fetching FCM Token" when
/// asked before the APNs token arrives, and that token comes asynchronously,
/// some time after the registration. The gate makes the order irrelevant: a
/// request made once the APNs token is known runs at once; one made before
/// waits for the system's answer to the registration, and runs the moment it
/// comes: with the token, or with the registration's error.
///
/// Flutter-free and Firebase-free, so it is unit tested. Used on the main
/// thread only.
final class ApnsTokenGate {

    private var waiting: [(Error?) -> Void] = []

    /// The last APNs token received.
    private(set) var nativeToken: Data?

    /// The APNs token as the hex string sent to Dart.
    static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }

    /// Runs [work] once the APNs token is known: now, when it is already known
    /// here or by Firebase ([firebaseHasToken]), or when the registration
    /// answers (with its error if it failed). Answers whether [work] waits:
    /// the caller then asks the system for the registration's answer.
    @discardableResult
    func whenReady(firebaseHasToken: Bool = false, _ work: @escaping (Error?) -> Void) -> Bool {
        if nativeToken != nil || firebaseHasToken {
            work(nil)
            return false
        }
        waiting.append(work)
        return true
    }

    /// The APNs token arrived: runs every waiting request.
    func receive(_ token: Data) {
        nativeToken = token
        flush(nil)
    }

    /// The registration failed: every waiting request gets the error. The
    /// next request waits for a new registration.
    func fail(_ error: Error) {
        flush(error)
    }

    private func flush(_ error: Error?) {
        let pending = waiting
        waiting = []
        pending.forEach { $0(error) }
    }
}
