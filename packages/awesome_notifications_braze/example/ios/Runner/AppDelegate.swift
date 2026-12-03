import BrazeKit
import Flutter
import UIKit
import awesome_notifications_braze
import braze_plugin

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The Braze instance is created when Dart calls initialize(apiKey, endpoint).
    BrazePlugin.configure(
      { configuration in
        // awesome_notifications_braze registers the token and hands Braze the
        // pushes and their responses: Braze's automation stays off.
        configuration.push.automation = false
        configuration.forwardUniversalLinks = true
      },
      postInitialization: { braze in
        AwesomeNotificationsBrazePlugin.attach(braze)
      }
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
