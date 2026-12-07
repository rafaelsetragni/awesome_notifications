import Cocoa
import FlutterMacOS
import UserNotifications

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    // lifecycle_main.dart: puts the app in background and shows what the system has.
    FlutterMethodChannel(
      name: "delivered", binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setMethodCallHandler { call, result in
      switch call.method {
      case "hold": NSApp.hide(nil); result(nil)
      case "show": NSApp.unhide(nil); NSApp.activate(ignoringOtherApps: true); result(nil)
      default:
        UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
          let ids = delivered.map { $0.request.identifier }.sorted()
          DispatchQueue.main.async { result(ids) }
        }
      }
    }

    super.awakeFromNib()
  }
}
