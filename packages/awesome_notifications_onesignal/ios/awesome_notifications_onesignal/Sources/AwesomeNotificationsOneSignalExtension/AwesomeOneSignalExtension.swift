import Foundation
import IosAwnCore
import OneSignalExtension
import UserNotifications

/// OneSignal in a Notification Service Extension: turns a OneSignal push into
/// the core's notification model, so the extension rebuilds it through the
/// builder chain (images, buttons, translations, chat messages…).
public enum AwesomeOneSignalExtension {
    /// Registers the OneSignal push parser. Call it from `registerAddOns()`.
    public static func register() {
        OneSignalAddOn.register()
    }
}

/// The Notification Service Extension of an app with OneSignal: every
/// OneSignal push is built by the core, then the OneSignal SDK does its own
/// extension work on it (badges, confirmed delivery, its session) and delivers
/// it. Subclass it (override `registerAddOns` to add other add-ons, calling
/// super).
open class AwesomeOneSignalServiceExtension: AwesomeServiceExtension {

    private var flow: OneSignalServiceFlow?

    open override func registerAddOns() {
        AwesomeOneSignalExtension.register()
    }

    open override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        let flow = OneSignalServiceFlow(
            request: request, work: OneSignalSdkWork(), deliver: contentHandler)
        self.flow = flow
        super.didReceive(request, withContentHandler: flow.rendered)
    }

    open override func serviceExtensionTimeWillExpire() {
        flow?.expire()
        super.serviceExtensionTimeWillExpire()
    }
}

/// The OneSignal SDK's own extension helpers.
struct OneSignalSdkWork: OneSignalExtensionWork {
    func didReceive(
        _ request: UNNotificationRequest,
        content: UNMutableNotificationContent,
        handler: @escaping (UNNotificationContent) -> Void
    ) {
        _ = OneSignalExtension.didReceiveNotificationExtensionRequest(
            request, with: content, withContentHandler: handler)
    }

    func willExpire(
        _ request: UNNotificationRequest, content: UNMutableNotificationContent
    ) -> UNMutableNotificationContent {
        OneSignalExtension.serviceExtensionTimeWillExpireRequest(request, with: content) ?? content
    }
}
