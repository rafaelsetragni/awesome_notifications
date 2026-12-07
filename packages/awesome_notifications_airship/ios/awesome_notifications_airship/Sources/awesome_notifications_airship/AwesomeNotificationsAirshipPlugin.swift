import Flutter
import UIKit
import AirshipCore
import AwesomeNotificationsAirshipLogic

/// The Flutter side of the bridge on iOS. The pushes are built by the app's
/// Notification Service Extension (`AwesomeAirshipServiceExtension`); the
/// app keeps the core's button categories registered beside Airship's.
public class AwesomeNotificationsAirshipPlugin: NSObject, FlutterPlugin {

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "awesome_notifications_airship", binaryMessenger: registrar.messenger())
        let instance = AwesomeNotificationsAirshipPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
        AirshipCategoryKeeper.shared.start()
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "isActive":
            // The extension builds the pushes, out of the app's sight: active
            // once Airship took off.
            result(Airship.isFlying)
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}

/// Hands the core's button categories to Airship as custom categories, so
/// Airship's own registration keeps them, and recognizes their buttons. Runs
/// when the plugin starts and each time the app becomes active.
final class AirshipCategoryKeeper: NSObject {
    static let shared = AirshipCategoryKeeper()
    private var started = false

    func start() {
        DispatchQueue.main.async {
            guard !self.started else { return }
            self.started = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(self.keep),
                name: UIApplication.didBecomeActiveNotification, object: nil)
            self.keep()
        }
    }

    @objc func keep() {
        UNUserNotificationCenter.current().getNotificationCategories { registered in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard Airship.isFlying else { return }
                    let push = Airship.push
                    let adopted = AirshipCategories.toAdopt(
                        registered: registered,
                        remembered: AirshipCategories.remembered(),
                        airship: push.combinedCategories)
                    guard !adopted.isEmpty else { return }
                    push.customCategories = AirshipCategories.merging(push.customCategories, adopted)
                }
            }
        }
    }
}
