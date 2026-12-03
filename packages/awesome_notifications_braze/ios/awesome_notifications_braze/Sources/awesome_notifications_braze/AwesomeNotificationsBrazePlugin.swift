import BrazeKit
import Flutter
import UIKit
import UserNotifications

/// The app side of the bridge on iOS. The Notification Service Extension shows
/// the Braze pushes through the core; this plugin gives Braze what its own
/// integration would: the device token, the background pushes, the pushes
/// presented in the foreground and the responses to them (opens, buttons, deep
/// links, braze_plugin's push events), in front of the core's delegate, which
/// keeps receiving every callback unchanged.
///
/// Hand it the Braze instance from braze_plugin's post-initialization:
///
/// ```swift
/// BrazePlugin.configure({ configuration in
///   // …
/// }, postInitialization: { braze in
///   AwesomeNotificationsBrazePlugin.attach(braze)
/// })
/// ```
public class AwesomeNotificationsBrazePlugin: NSObject, FlutterPlugin {

    static let channelName = "awesome_notifications_braze"
    static let proxy = BrazeNotificationCenterProxy()
    private static var braze: Braze?
    private static var pendingToken: Data?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
        let instance = AwesomeNotificationsBrazePlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
        registrar.addApplicationDelegate(instance)
    }

    /// The Braze instance braze_plugin created (call it from its
    /// `postInitialization`). The responses and the token received before
    /// reach it now.
    public static func attach(_ braze: Braze) {
        Self.braze = braze
        proxy.attach(BrazeKitHandling(braze))
        if let token = pendingToken {
            pendingToken = nil
            braze.notifications.register(deviceToken: token)
        }
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "initialize":
            let arguments = call.arguments as? [String: Any]
            BrazeSettings.defaultChannelKey = arguments?["defaultChannelKey"] as? String
            // In front of the core's delegate (initialize the core first).
            Self.proxy.install(on: UNUserNotificationCenter.current())
            DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
            result(true)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Application delegate

    public func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        if let braze = Self.braze {
            braze.notifications.register(deviceToken: deviceToken)
        } else {
            Self.pendingToken = deviceToken
        }
    }

    public func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) -> Bool {
        guard let braze = Self.braze, Braze.Notifications.isBrazeNotification(userInfo) else { return false }
        return braze.notifications.handleBackgroundNotification(
            userInfo: userInfo, fetchCompletionHandler: completionHandler)
    }
}

/// BrazeKit's notifications API, for the proxy.
final class BrazeKitHandling: BrazeNotificationHandling {
    private let braze: Braze

    init(_ braze: Braze) { self.braze = braze }

    func isBrazeNotification(_ userInfo: [AnyHashable: Any]) -> Bool {
        Braze.Notifications.isBrazeNotification(userInfo)
    }

    func handleForeground(_ notification: UNNotification) {
        braze.notifications.handleForegroundNotification(notification: notification)
    }

    func handleResponse(_ response: UNNotificationResponse) {
        // The core completes the response: Braze gets a completion of its own.
        _ = braze.notifications.handleUserNotification(response: response, withCompletionHandler: {})
    }
}
