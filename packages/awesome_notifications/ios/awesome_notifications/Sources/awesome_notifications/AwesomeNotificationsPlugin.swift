import Flutter
import UIKit
import UserNotifications
import IosAwnCore

/// Thin Flutter bridge: translates method-channel calls into the Flutter-free
/// IosAwnCore engine. All notification logic lives in the core so it can be
/// shared with a Notification Service Extension later.
public class AwesomeNotificationsPlugin: NSObject, FlutterPlugin, AwesomeEventListener {

  private var channel: FlutterMethodChannel?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "awesome_notifications",
      binaryMessenger: registrar.messenger()
    )
    let instance = AwesomeNotificationsPlugin()
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)

    // Subscribe to core lifecycle events (created/displayed/tap/dismiss) and
    // forward them to Dart.
    AwesomeEventsReceiver.shared.subscribe(listener: instance)

    // The app icon's badge (the core doesn't link UIKit).
    BadgeManager.shared.readIcon = { UIApplication.shared.applicationIconBadgeNumber }
    BadgeManager.shared.writeIcon = { value, confirmed in
      if #available(iOS 16.0, *) {
        UNUserNotificationCenter.current().setBadgeCount(value) { _ in confirmed() }
      } else {
        UIApplication.shared.applicationIconBadgeNumber = value
        confirmed()
      }
    }

    PermissionManager.shared.openSettings = {
      guard let url = URL(string: UIApplication.openSettingsURLString) else { return false }
      UIApplication.shared.open(url)
      return true
    }

    // Claim the notification-center delegate now — Apple requires it before the
    // app finishes launching, so a notification that launched a killed app is
    // captured. This is what makes getInitialAction reliable, including under
    // the UIScene lifecycle. Then settle the launch state once the app becomes
    // active (deferred one run loop so a launch response is processed first).
    AwesomeNotifications.shared.attachToNotificationCenter()
    NotificationCenter.default.addObserver(
      instance,
      selector: #selector(appDidBecomeActive),
      name: UIApplication.didBecomeActiveNotification,
      object: nil
    )

    // Keep the core's lifecycle as the original LifeCycleManager: foreground once
    // active; background after it went foreground and left, terminated (killed)
    // while it never did (launched in background).
    if UIApplication.shared.applicationState == .background {
      AppLifeCycle.current = .terminated
    }
    NotificationCenter.default.addObserver(
      instance,
      selector: #selector(appDidEnterBackground),
      name: UIApplication.didEnterBackgroundNotification,
      object: nil
    )
  }

  private var hasGoneForeground = false

  @objc private func appDidBecomeActive() {
    hasGoneForeground = true
    AppLifeCycle.current = .foreground
    BadgeManager.shared.sync()
    DispatchQueue.main.async {
      AwesomeNotifications.shared.finishLaunching()
      PermissionManager.shared.onForeground()
      // Pushes the extension showed while the app was away (0.12).
      AwesomeNotifications.shared.recoverLostEvents()
    }
  }

  @objc private func appDidEnterBackground() {
    AppLifeCycle.current = hasGoneForeground ? .background : .terminated
    BadgeManager.shared.sync()
  }

  // MARK: - AwesomeEventListener

  public func onNewAwesomeEvent(eventType: String, content: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.channel?.invokeMethod(eventType, arguments: content)
    }
  }

  // MARK: - Method channel

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "getPlatformVersion" {
      result("iOS " + UIDevice.current.systemVersion)
      return
    }
    // The shared (iOS + macOS) router drives the core and the decorators.
    let handled = AwesomeMethodRouter.shared.handle(
      method: call.method,
      arguments: call.arguments
    ) { value in
      if let exception = value as? AwesomeNotificationsException {
        result(FlutterError(
          code: exception.code, message: exception.message, details: exception.detailedCode))
      } else if let data = value as? Data {
        result(FlutterStandardTypedData(bytes: data))
      } else {
        result(value)
      }
    }
    if !handled {
      result(FlutterMethodNotImplemented)
    }
  }
}
