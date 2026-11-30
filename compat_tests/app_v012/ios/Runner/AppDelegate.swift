import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // lifecycle_main.dart: what the system shows, whatever the plugin answers.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Delivered") {
      FlutterMethodChannel(name: "delivered", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          if call.method == "hold" {
            var task = UIBackgroundTaskIdentifier.invalid
            task = UIApplication.shared.beginBackgroundTask {
              UIApplication.shared.endBackgroundTask(task)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
              UIApplication.shared.endBackgroundTask(task)
            }
            result(nil)
            return
          }
          UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
            let ids = delivered.map { $0.request.identifier }.sorted()
            DispatchQueue.main.async { result(ids) }
          }
        }
    }
  }
}
