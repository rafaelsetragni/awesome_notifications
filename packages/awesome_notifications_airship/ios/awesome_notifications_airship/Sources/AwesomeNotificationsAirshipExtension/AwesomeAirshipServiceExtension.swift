import Foundation
import UserNotifications
import AirshipNotificationServiceExtension
@_exported import IosAwnCore
@_exported import AwesomeNotificationsAirshipLogic

/// The app's Notification Service Extension for Airship's pushes: subclass it
/// and each Airship push is shown as a notification of the core.
///
/// ```swift
/// import AwesomeNotificationsAirshipExtension
///
/// class NotificationService: AwesomeAirshipServiceExtension {}
/// ```
///
/// Airship's own extension runs first (it downloads the push's media
/// attachments and applies its text overrides), then the core rebuilds the
/// push from its result. Any other push is handled as by
/// `AwesomeServiceExtension`. Override `registerAddOns` to add other add-ons,
/// calling super.
open class AwesomeAirshipServiceExtension: AwesomeServiceExtension {

    private enum Stage { case airship, core, done }

    private let stateLock = NSLock()
    private var stage = Stage.done
    private var airship: UNNotificationServiceExtension?
    private var pending: ((UNNotificationContent) -> Void)?
    private var original: UNNotificationContent?

    /// Airship's service extension. Override it to return your subclass of
    /// `UANotificationServiceExtension` (e.g. for its `airshipConfig`).
    open func makeAirshipExtension() -> UNNotificationServiceExtension {
        UANotificationServiceExtension()
    }

    open override func registerAddOns() {
        AwesomeAirshipExtension.register()
    }

    open override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        let userInfo = AirshipRemoteModelProvider.userInfo(of: request.content)
        guard AirshipPushParser.isAirship(userInfo) else {
            super.didReceive(request, withContentHandler: contentHandler)
            return
        }
        let airship = makeAirshipExtension()
        stateLock.lock()
        stage = .airship
        self.airship = airship
        pending = contentHandler
        original = request.content
        stateLock.unlock()

        airship.didReceive(request) { [weak self] mutated in
            guard let self = self else { return }
            guard let finish = self.enterCore() else { return }
            let next = UNNotificationRequest(
                identifier: request.identifier, content: mutated, trigger: request.trigger)
            self.render(next) { built in
                let content = AirshipContentMerger.merge(built: built, push: mutated)
                AirshipCategories.remember(content.categoryIdentifier)
                finish(content)
            }
        }
    }

    open override func serviceExtensionTimeWillExpire() {
        stateLock.lock()
        let current = stage
        let finish = pending
        let content = original
        if current == .airship {
            stage = .done
            pending = nil
        }
        let airship = self.airship
        stateLock.unlock()

        switch current {
        case .airship:
            // Airship is still downloading: the push as it arrived.
            airship?.serviceExtensionTimeWillExpire()
            if let content = content { finish?(content) }
        case .core:
            super.serviceExtensionTimeWillExpire()
        case .done:
            break
        }
    }

    /// Moves on to the core, unless the time ran out: the handler to finish with.
    private func enterCore() -> ((UNNotificationContent) -> Void)? {
        stateLock.lock(); defer { stateLock.unlock() }
        guard stage == .airship, let finish = pending else { return nil }
        stage = .core
        pending = nil
        return finish
    }

    private func render(
        _ request: UNNotificationRequest,
        _ handler: @escaping (UNNotificationContent) -> Void
    ) {
        super.didReceive(request) { [weak self] content in
            self?.stateLock.lock()
            self?.stage = .done
            self?.stateLock.unlock()
            handler(content)
        }
    }
}
