import Flutter
import IosAwnCore
import UIKit

/// The Flutter side of the package on iOS: keeps the default channel for the
/// Notification Service Extension (which builds every OneSignal push), and
/// registers the push parser in the app too.
public class AwesomeNotificationsOnesignalPlugin: NSObject, FlutterPlugin {

    public static func register(with registrar: FlutterPluginRegistrar) {
        OneSignalAddOn.register()
        let channel = FlutterMethodChannel(
            name: OneSignalDefinitions.channel, binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(AwesomeNotificationsOnesignalPlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        result(OneSignalMethods.handle(method: call.method, arguments: call.arguments)
            ?? FlutterMethodNotImplemented)
    }
}
