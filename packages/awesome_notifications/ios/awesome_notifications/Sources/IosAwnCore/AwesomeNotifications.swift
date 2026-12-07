import Foundation
import UserNotifications

/// Flutter-free notification engine for Apple platforms (iOS & macOS).
///
/// This type is intentionally free of any Flutter dependency: it is shared by the
/// Flutter plugin (app side) and, later, by the Notification Service Extension
/// (push side), which links this core *without* the Flutter engine.
///
/// Delegates building/payload-injection/event-stamping to `NotificationBuilder`
/// and broadcasts lifecycle events through `AwesomeEventsReceiver`.
public final class AwesomeNotifications: NSObject, UNUserNotificationCenterDelegate {

    public static let shared = AwesomeNotifications()
    private override init() { super.init() }

    private var center: UNUserNotificationCenter { .current() }
    private let builder = NotificationBuilder.newInstance()
    /// Real displayed lifecycle of notifications shown with the app open.
    private let displayedTracker = DisplayedLifecycleTracker()

    /// iOS/macOS have no notification channels; the channel config (sound,
    /// importance, critical alerts, …) is kept in `ChannelManager` and honored
    /// per channelKey by the builder.
    private var channels: ChannelManager { .shared }

    // Initial-action (launch) state. Until the launch phase settles, an action
    // arriving through `didReceive` is the one that launched the app.
    private var didFinishLaunch = false
    private var initialAction: [String: Any]?
    private var removeInitialActionFromEvents = false
    /// A `getInitialAction` request that arrived before the launch settled.
    private var pendingInitialActionCompletion: (([String: Any]?) -> Void)?

    // MARK: - Initialization

    public func initialize(channels: [[String: Any]]) {
        // Receive willPresent / didReceive callbacks: foreground display, taps
        // and dismissals.
        claimNotificationCenter()
        registerDefaultCategory()
        for channel in channels {
            registerChannel(channel)
        }
        BadgeManager.shared.sync()
        // As 0.12: the App Group to give Runner and the service extension.
        NSLog("[AwesomeNotifications] App Group: %@", AwesomeAppGroup.shared.name)
    }

    public func setChannel(_ channel: [String: Any]) {
        registerChannel(channel)
    }

    /// 0.12: a notification without a group key takes its channel's.
    private func withChannelGroupKey(_ model: [String: Any]) -> [String: Any] {
        var content = builder.contentMap(fromModel: model)
        if let groupKey = content[Definitions.NOTIFICATION_GROUP_KEY] as? String, !groupKey.isEmpty {
            return model
        }
        guard let channelKey = content[Definitions.NOTIFICATION_CHANNEL_KEY] as? String,
              let groupKey = channels.channel(forKey: channelKey)?[Definitions.NOTIFICATION_GROUP_KEY] as? String,
              !groupKey.isEmpty else { return model }
        content[Definitions.NOTIFICATION_GROUP_KEY] = groupKey
        var updated = model
        updated[Definitions.NOTIFICATION_CONTENT] = content
        return updated
    }

    private func registerChannel(_ channel: [String: Any]) {
        channels.setChannel(channel)
    }

    /// Registers a category with `.customDismissAction` so the system reports
    /// when the user swipes a notification away (otherwise dismiss is silent).
    private func registerDefaultCategory() {
        let category = UNNotificationCategory(
            identifier: Definitions.DEFAULT_CATEGORY_IDENTIFIER,
            actions: [],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        registerCategory(category)
    }

    /// Adds a category to the notification center, keeping the existing ones.
    private func registerCategory(_ category: UNNotificationCategory) {
        center.getNotificationCategories { existing in
            // Replace any same-identifier category, then add the new one.
            let kept = existing.filter { $0.identifier != category.identifier }
            self.center.setNotificationCategories(Set(kept).union([category]))
        }
    }

    // MARK: - Permissions

    public func requestPermission(_ completion: @escaping (Bool) -> Void) {
        center.requestAuthorization(options: [.alert, .badge, .sound]) { granted, error in
            // 0.12.1: the answer may change the critical-alert availability.
            CriticalAlertUtils.clearCache()
            if let error = error {
                // e.g. UNErrorDomain 1 "Notifications are not allowed for this
                // application" — an unsigned/ad-hoc macOS build can't ask.
                NSLog("[AwesomeNotifications] requestAuthorization failed: %@", "\(error)")
            }
            DispatchQueue.main.async { completion(granted) }
        }
    }

    /// 0.12.1 `areNotificationsGloballyAllowed`: an extension always is.
    public func isNotificationAllowed(_ completion: @escaping (Bool) -> Void) {
        if PermissionManager.isRunningOnExtension { return completion(true) }
        center.getNotificationSettings { settings in
            CriticalAlertUtils.updateCache(from: settings)
            let allowed = PermissionManager.isAuthorized(settings.authorizationStatus)
            DispatchQueue.main.async { completion(allowed) }
        }
    }

    /// 0.12.1 `getPermissionStatuses`: each permission name → `granted`,
    /// `denied`, `notDetermined` or `notSupported` (answered on main).
    public func getPermissionStatuses(
        _ permissions: [String],
        filteringByChannelKey channelKey: String?,
        whenGotResults completion: @escaping ([String: String]) -> Void
    ) {
        PermissionManager.shared.getPermissionStatuses(
            permissions, filteringByChannelKey: channelKey
        ) { statuses in
            DispatchQueue.main.async { completion(statuses) }
        }
    }

    // MARK: - Launch / initial action

    /// Claims the notification-center delegate as early as the plugin registers.
    /// Apple requires the delegate to be assigned *before the app finishes
    /// launching*; otherwise a notification that launched a killed app is dropped
    /// by the system instead of being delivered via `didReceive` — which is
    /// exactly the getInitialAction path. Under UIScene the plugin registers
    /// during scene connection, so this must not be deferred to `initialize`.
    public func attachToNotificationCenter() {
        claimNotificationCenter()
    }

    // MARK: - The delegate it replaced

    /// The notification-center delegate set before this one (the app's or
    /// another plugin's, e.g. firebase_messaging). It keeps receiving what
    /// isn't this plugin's, and sees the taps on the pushes this plugin shows.
    private weak var previousDelegate: UNUserNotificationCenterDelegate?
    private let forwardingLock = NSLock()
    /// The callbacks being forwarded to [previousDelegate] right now, and
    /// whether each is about a notification of this plugin. One of them coming
    /// back here (the previous delegate forwards to the one it replaced: us)
    /// ends the chain instead of going round it again.
    private var forwarding: [String: Bool] = [:]

    private func claimNotificationCenter() {
        if let current = center.delegate, current !== self {
            previousDelegate = current
        }
        center.delegate = self
    }

    /// Test-only: forgets the delegate it replaced.
    func forgetPreviousDelegateForTest() {
        previousDelegate = nil
        forwardingLock.lock(); forwarding = [:]; forwardingLock.unlock()
    }

    /// The delegate to forward to: none when it is the center's delegate, as
    /// it then already had the callback and handed it here.
    private func forwardTarget(_ center: UNUserNotificationCenter) -> UNUserNotificationCenterDelegate? {
        guard let previous = previousDelegate, previous !== self,
              center.delegate !== previous else { return nil }
        return previous
    }

    /// Whether [key] is coming back while forwarded: nil when it is not, else
    /// whether it is about a notification of this plugin.
    private func returning(_ key: String) -> Bool? {
        forwardingLock.lock(); defer { forwardingLock.unlock() }
        return forwarding[key]
    }

    private func forward(_ key: String, ours: Bool, _ body: () -> Void) {
        forwardingLock.lock(); forwarding[key] = ours; forwardingLock.unlock()
        body()
        forwardingLock.lock(); forwarding.removeValue(forKey: key); forwardingLock.unlock()
    }

    /// A notification that came from a push: delivered by APNs, or built from
    /// a push's payload (which carries its `aps`).
    private func cameFromPush(_ notification: UNNotification) -> Bool {
        return notification.request.trigger is UNPushNotificationTrigger
            || notification.request.content.userInfo["aps"] != nil
    }

    /// Marks the launch phase complete and resolves any pending
    /// `getInitialAction`. Idempotent — called both from the platform's "app
    /// became active" signal (via the plugin bridge, which owns UIKit) and from
    /// `didReceive` once the launch action is captured, whichever happens first.
    public func finishLaunching() {
        if didFinishLaunch { return }
        didFinishLaunch = true
        if let completion = pendingInitialActionCompletion {
            let action = initialAction
            if removeInitialActionFromEvents {
                initialAction = nil
                forgetKeptAction(action)
            }
            completion(action)
            pendingInitialActionCompletion = nil
        }
    }

    /// Test-only: a new launch phase (the process launches once).
    func restartLaunchForTest() {
        didFinishLaunch = false
        initialAction = nil
        pendingInitialActionCompletion = nil
    }

    /// Returns the action that launched the app, or nil. Reliable under both the
    /// classic and UIScene lifecycles: if the launch hasn't settled yet, the
    /// request is parked and answered by `finishLaunching()`.
    public func getInitialAction(
        removeFromEvents: Bool,
        completion: @escaping ([String: Any]?) -> Void
    ) {
        if didFinishLaunch {
            let action = initialAction
            if removeFromEvents {
                initialAction = nil
                forgetKeptAction(action)
            }
            completion(action)
            return
        }
        removeInitialActionFromEvents = removeFromEvents
        pendingInitialActionCompletion = completion
    }

    // MARK: - Create / display

    /// Builds and delivers a notification from a serialized `NotificationModel`
    /// (the same map produced by the Dart `NotificationModel.toMap()`).
    public func createNotification(
        _ rawNotification: [String: Any],
        completion: @escaping (Bool) -> Void
    ) {
        createNotification(rawNotification, completion: completion) { _ in
            completion(false)
        }
    }

    /// Same as `createNotification(_:completion:)`, but a decorator's rejection
    /// (an `AwesomeNotificationsException` thrown while building) is reported to
    /// [failure] instead of as `false`.
    public func createNotification(
        _ rawNotification: [String: Any],
        completion: @escaping (Bool) -> Void,
        failure: @escaping (AwesomeNotificationsException) -> Void
    ) {
        // Build off the main thread (image loading does I/O), once the
        // critical-alert availability is resolved (async, never blocking), so
        // the builder's synchronous check reads the real value (0.12.1).
        CriticalAlertUtils.ensureAvailabilityResolved { [weak self] in
            self?.center.getNotificationSettings { settings in
                // 0.12.1 rejects what it can't create before building it.
                let rejected: AwesomeNotificationsException?
                switch settings.authorizationStatus {
                case .notDetermined, .denied: rejected = NotificationValidator.notificationsDisabled()
                default: rejected = NotificationValidator.failure(of: rawNotification)
                }
                if let rejected = rejected {
                    DispatchQueue.main.async { failure(rejected) }
                    return
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    self?.buildAndDeliver(rawNotification, completion: completion, failure: failure)
                }
            }
        }
    }

    private func buildAndDeliver(
        _ rawNotification: [String: Any],
        completion: @escaping (Bool) -> Void,
        failure: @escaping (AwesomeNotificationsException) -> Void
    ) {
        // Build through the decorator chain (localization, scheduling, …),
        // composed in priority order by the registry. Each decorator may
        // transform the model and/or contribute a delivery trigger.
        let builder = NotificationBuilderRegistry.shared.makeBuilder()
        let chained: BuiltNotification?
        do {
            chained = try builder.build(model: self.withChannelGroupKey(rawNotification))
        } catch let exception as AwesomeNotificationsException {
            DispatchQueue.main.async { failure(exception) }
            return
        } catch {
            DispatchQueue.main.async { completion(false) }
            return
        }
        guard let chained = chained else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        // A decorator took over delivery (as Android's BuildOutcome.Handled):
        // nothing to post, but it was created and shown like any other.
        if chained.isHandled {
            let model = builder.stampHandledLifecycle(into: chained.model)
            let content = builder.contentMap(fromModel: model)
            self.displayedTracker.forget(id: chained.id)
            self.emit(
                Definitions.EVENT_NOTIFICATION_CREATED,
                builder.registerCreatedEvent(content, lifeCycle: AppLifeCycle.current))
            self.emit(Definitions.EVENT_NOTIFICATION_DISPLAYED, content)
            DispatchQueue.main.async { completion(true) }
            return
        }

        // Bake the (predicted) displayed lifecycle into the stored payload now
        // that the trigger is known, so the createdDate + displayedDate both
        // round-trip to the displayed/action events (a tapped notification
        // otherwise reports them as null).
        let built = builder.stampDisplayed(on: chained)

        #if os(macOS)
        // The system would keep in Notification Center what the app asks not to
        // present (and doesn't even ask an inactive one): not posted at all.
        let shownContent = builder.contentMap(fromModel: built.model)
        if built.trigger == nil, AppLifeCycle.current == .foreground,
           !builder.shouldDisplay(shownContent, in: .foreground) {
            self.displayedTracker.forget(id: built.id)
            self.emit(
                Definitions.EVENT_NOTIFICATION_CREATED,
                builder.registerCreatedEvent(shownContent, lifeCycle: .foreground))
            self.emit(
                Definitions.EVENT_NOTIFICATION_DISPLAYED,
                builder.registerDisplayedEvent(shownContent, lifeCycle: .foreground))
            DispatchQueue.main.async { completion(true) }
            return
        }
        #endif

        // Register the per-notification action-button category (if any) so
        // iOS shows the buttons and reports which one was pressed.
        if let category = builder.actionCategory(forModel: built.model) {
            self.registerCategory(category)
        }

        // A scheduling decorator contributes a trigger from the notification's
        // `schedule`; otherwise nil delivers it immediately.
        // A new notification reusing an id starts with no display record.
        self.displayedTracker.forget(id: built.id)
        let request = UNNotificationRequest(
            identifier: String(built.id),
            content: built.content,
            trigger: built.trigger
        )
        self.center.add(request) { error in
            let created = error == nil
            if created {
                let content = builder.contentMap(fromModel: built.model)
                self.emit(
                    Definitions.EVENT_NOTIFICATION_CREATED,
                    builder.registerCreatedEvent(content, lifeCycle: AppLifeCycle.current)
                )
                // 0.12.1: out of the foreground the system shows it without
                // telling the app; its displayed event waits for the app's return.
                if built.trigger == nil && AppLifeCycle.current != .foreground {
                    self.keepDisplayed(content)
                } else if built.trigger == nil && !AppLifeCycle.isActive {
                    self.emit(Definitions.EVENT_NOTIFICATION_DISPLAYED, content)
                }
            }
            DispatchQueue.main.async { completion(created) }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// A notification of this plugin is presented as it decides; a pushed one
    /// is also shown to the delegate it replaced, which can't present it. Any
    /// other notification is the previous delegate's to present.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let key = "willPresent:" + notification.request.identifier
        if let ours = returning(key) {
            if ours { completionHandler([]) } else { present(center, notification, completionHandler) }
            return
        }
        guard let previous = forwardTarget(center) else {
            present(center, notification, completionHandler)
            return
        }
        if isOurs(notification) {
            present(center, notification, completionHandler)
            if notification.request.trigger is UNPushNotificationTrigger {
                forward(key, ours: true) {
                    _ = previous.userNotificationCenter?(
                        center, willPresent: notification, withCompletionHandler: { _ in })
                }
            }
            return
        }
        var answered: Void?
        forward(key, ours: false) {
            answered = previous.userNotificationCenter?(
                center, willPresent: notification, withCompletionHandler: completionHandler)
        }
        if answered == nil { present(center, notification, completionHandler) }
    }

    /// Whether this plugin presents [notification]: one it built, or (macOS) a
    /// push an add-on builds itself.
    private func isOurs(_ notification: UNNotification) -> Bool {
        if builder.notificationModel(fromUserInfo: notification.request.content.userInfo) != nil {
            return true
        }
        #if os(macOS)
        return notification.request.trigger is UNPushNotificationTrigger
            && RemoteModelProviderRegistry.shared.model(from: notification.request) != nil
        #else
        return false
        #endif
    }

    private func present(
        _ center: UNUserNotificationCenter,
        _ notification: UNNotification,
        _ completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        #if os(macOS)
        // macOS hands every push to the running app, where the add-on (FCM)
        // builds it as an awesome notification: the system's raw copy of that
        // push would show it twice.
        if notification.request.trigger is UNPushNotificationTrigger,
           builder.notificationModel(fromUserInfo: notification.request.content.userInfo) == nil,
           RemoteModelProviderRegistry.shared.model(from: notification.request) != nil {
            completionHandler([])
            return
        }
        #endif
        let shownModel = builder.notificationModel(
            fromUserInfo: notification.request.content.userInfo)
        // A push the extension rebuilt kept its created event: deliver it first
        // (its kept displayed event is replaced by the live one below).
        recoverLostEvents(skippingDisplayedOf: shownModel.flatMap {
            builder.readId(builder.contentMap(fromModel: $0))
        })
        if let model = shownModel {
            let content = builder.contentMap(fromModel: model)
            // As the original core: displayed in the app's current lifecycle.
            let lifeCycle = AppLifeCycle.current
            let displayed = builder.registerDisplayedEvent(content, lifeCycle: lifeCycle)
            if let id = builder.readId(content),
               let date = displayed[Definitions.NOTIFICATION_DISPLAYED_DATE] as? String {
                displayedTracker.recordDisplay(id: id, date: date, lifeCycle: lifeCycle)
            }
            emit(Definitions.EVENT_NOTIFICATION_DISPLAYED, displayed)
            DisplayedRecoveryRegistry.shared.lastDate = Date()
            // 0.12.1: not presented when the content asks so for this lifecycle.
            if !builder.shouldDisplay(content, in: lifeCycle) {
                completionHandler([])
                #if os(macOS)
                // macOS keeps it in Notification Center (iOS doesn't).
                let identifier = notification.request.identifier
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    center.removeDeliveredNotifications(withIdentifiers: [identifier])
                }
                #endif
                return
            }
        }
        if #available(iOS 14.0, macOS 11.0, *) {
            completionHandler([.banner, .list, .sound, .badge])
        } else {
            completionHandler([.alert, .sound, .badge])
        }
    }

    /// The response to a notification of this plugin is handled here; a tap on
    /// one that came from a push is also shown to the delegate it replaced
    /// (which can't complete it). Any other response is the previous
    /// delegate's.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let notification = response.notification
        let key = "didReceive:" + notification.request.identifier
        if let ours = returning(key) {
            if ours { completionHandler() } else { respond(center, response, completionHandler) }
            return
        }
        guard let previous = forwardTarget(center) else {
            respond(center, response, completionHandler)
            return
        }
        if builder.notificationModel(fromUserInfo: notification.request.content.userInfo) != nil {
            respond(center, response, completionHandler)
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
               cameFromPush(notification) {
                forward(key, ours: true) {
                    _ = previous.userNotificationCenter?(
                        center, didReceive: response, withCompletionHandler: {})
                }
            }
            return
        }
        var answered: Void?
        forward(key, ours: false) {
            answered = previous.userNotificationCenter?(
                center, didReceive: response, withCompletionHandler: completionHandler)
        }
        if answered == nil { respond(center, response, completionHandler) }
    }

    /// The app's own notification settings screen belongs to the delegate it
    /// replaced.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        openSettingsFor notification: UNNotification?
    ) {
        let key = "openSettings"
        guard returning(key) == nil, let previous = forwardTarget(center) else { return }
        forward(key, ours: false) {
            _ = previous.userNotificationCenter?(center, openSettingsFor: notification)
        }
    }

    private func respond(
        _ center: UNUserNotificationCenter,
        _ response: UNNotificationResponse,
        _ completionHandler: @escaping () -> Void
    ) {
        // The created / displayed events the extension kept come before the
        // action on them (0.12 delivered them in date order).
        recoverLostEvents()
        if let model = builder.notificationModel(
            fromUserInfo: response.notification.request.content.userInfo
        ) {
            // The stored content carries the displayed lifecycle predicted at
            // creation; correct it if the notification was shown in foreground.
            let stored = builder.contentMap(fromModel: model)
            var content = displayedTracker.resolve(stored, id: builder.readId(stored))
            let actionId = response.actionIdentifier
            let systemDismiss = actionId == UNNotificationDismissActionIdentifier
            let defaultTap = actionId == UNNotificationDefaultActionIdentifier
            // Anything else is one of our button keys.
            let buttonKey = (systemDismiss || defaultTap) ? "" : actionId
            let pressedButton = builder.findButton(inModel: model, key: buttonKey)
            // An add-on may act on its own buttons first, and keep the event.
            let emitEvent = buttonKey.isEmpty
                || NotificationActionInterceptorRegistry.shared.shouldEmit(model: model, buttonKey: buttonKey)

            // Carry the pressed button key + any typed text back to Dart.
            if !buttonKey.isEmpty {
                content[Definitions.NOTIFICATION_BUTTON_KEY_PRESSED] = buttonKey
                if let textResponse = response as? UNTextInputNotificationResponse {
                    content[Definitions.NOTIFICATION_BUTTON_KEY_INPUT] = textResponse.userText
                }
            }

            // A swipe, a DismissAction notification, or a DismissAction button all
            // count as a dismissal.
            let isDismiss = systemDismiss
                || (buttonKey.isEmpty && builder.isDismissAction(content))
                || builder.buttonActionType(pressedButton) == .dismissAction

            if isDismiss {
                if !systemDismiss, let id = builder.readId(content) {
                    dismiss(id: id)
                }
                if emitEvent {
                    emit(
                        Definitions.EVENT_NOTIFICATION_DISMISSED,
                        // 0.12.1: the app's lifecycle when the user acted.
                        builder.registerDismissedEvent(content, lifeCycle: AppLifeCycle.current)
                    )
                }
            } else {
                // Default tap, or a non-dismiss button. Auto-dismiss the button's
                // notification when requested (a plain tap is auto-dismissed by iOS).
                if !buttonKey.isEmpty,
                   builder.shouldButtonAutoDismiss(pressedButton),
                   let id = builder.readId(content) {
                    dismiss(id: id)
                }
                if !emitEvent {
                    completionHandler()
                    return
                }
                // If the launch phase hasn't settled yet, this notification is the
                // one that launched the app from a killed state: capture it as the
                // initial action and settle any pending getInitialAction with it.
                let launchAction = !didFinishLaunch
                let actionMap = builder.registerActionEvent(
                    content,
                    // 0.12.1: the app's lifecycle when the user acted (a tap that
                    // brings it back from the background comes before it is
                    // active again: background).
                    lifeCycle: launchAction ? .terminated : AppLifeCycle.current,
                    actionType: builder.buttonActionType(pressedButton)
                )
                // Emitted (or kept, before the listeners) first: a parked
                // getInitialAction(removeFromEvents: true) then removes it.
                emit(Definitions.EVENT_DEFAULT_ACTION, actionMap)
                if launchAction {
                    initialAction = actionMap
                    finishLaunching()
                }
            }
        }
        completionHandler()
    }

    // MARK: - Controls that are not buttons

    /// Emits the action (or dismiss) event of [model] for the control
    /// [buttonKey], with [input] as its typed value, as a pressed button does
    /// (see `NotificationBuilder.controlEvent`). For add-ons whose controls are
    /// not notification buttons: a media remote command, for instance.
    public func dispatchAction(
        model: [String: Any],
        buttonKey: String,
        input: String? = nil,
        button: [String: Any]? = nil
    ) {
        let event = builder.controlEvent(
            model: model, buttonKey: buttonKey, input: input, button: button,
            lifeCycle: AppLifeCycle.current)
        if let id = event.dismissId { dismiss(id: id) }
        emit(event.eventName, event.data)
    }

    // MARK: - Dismiss / cancel

    public func dismiss(id: Int) {
        NotificationRemovalRegistry.shared.notify(.id(id), cancel: false)
        displayedTracker.forget(id: id)
        center.removeDeliveredNotifications(withIdentifiers: [String(id)])
    }

    public func cancel(id: Int) {
        NotificationRemovalRegistry.shared.notify(.id(id), cancel: true)
        displayedTracker.forget(id: id)
        let identifiers = [String(id)]
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    /// The ids of the app's notifications shown in Notification Center (as
    /// Android's status bar); answered on the main thread.
    public func activeIdsOnStatusBar(completion: @escaping ([Int]) -> Void) {
        center.getDeliveredNotifications { delivered in
            let ids = delivered.compactMap { Int($0.request.identifier) }
            DispatchQueue.main.async { completion(ids) }
        }
    }

    /// Whether the notification [id] is shown in Notification Center.
    public func isActiveOnStatusBar(id: Int, completion: @escaping (Bool) -> Void) {
        activeIdsOnStatusBar { completion($0.contains(id)) }
    }

    public func dismissAllNotifications() {
        NotificationRemovalRegistry.shared.notify(.all, cancel: false)
        displayedTracker.forgetAll()
        center.removeAllDeliveredNotifications()
    }

    public func cancelAll() {
        NotificationRemovalRegistry.shared.notify(.all, cancel: true)
        displayedTracker.forgetAll()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    // dismiss* removes the visible notification (keeps the schedule); cancel* also
    // removes the pending request (which will be the schedule once that exists).

    public func dismissByChannelKey(_ channelKey: String) {
        NotificationRemovalRegistry.shared.notify(.channelKey(channelKey), cancel: false)
        removeDelivered(matchingKey: Definitions.NOTIFICATION_CHANNEL_KEY, value: channelKey)
    }

    public func dismissByGroupKey(_ groupKey: String) {
        NotificationRemovalRegistry.shared.notify(.groupKey(groupKey), cancel: false)
        removeDelivered(matchingKey: Definitions.NOTIFICATION_GROUP_KEY, value: groupKey)
    }

    public func cancelByChannelKey(_ channelKey: String) {
        NotificationRemovalRegistry.shared.notify(.channelKey(channelKey), cancel: true)
        removeDelivered(matchingKey: Definitions.NOTIFICATION_CHANNEL_KEY, value: channelKey)
        removePending(matchingKey: Definitions.NOTIFICATION_CHANNEL_KEY, value: channelKey)
    }

    public func cancelByGroupKey(_ groupKey: String) {
        NotificationRemovalRegistry.shared.notify(.groupKey(groupKey), cancel: true)
        removeDelivered(matchingKey: Definitions.NOTIFICATION_GROUP_KEY, value: groupKey)
        removePending(matchingKey: Definitions.NOTIFICATION_GROUP_KEY, value: groupKey)
    }

    // MARK: - Helpers

    /// Content fields the 0.12 Apple events never carried (its content model
    /// never read `category` / `fullScreenIntent`, and its events came without
    /// `wakeUpScreen`): Dart reads them as null / false. They stay in the model,
    /// where the builder uses them (wakeUpScreen → interruption level).
    static let fieldsAbsentFromEvents = [
        Definitions.NOTIFICATION_CATEGORY,
        Definitions.NOTIFICATION_FULL_SCREEN_INTENT,
        Definitions.NOTIFICATION_WAKE_UP_SCREEN,
    ]

    // MARK: - Lost events (0.12)

    private var listenersSet = false

    /// The app set its listeners (`setEventHandles`): the events kept while it
    /// couldn't hear them are delivered now, and from then on.
    public func setEventHandles(actionHandle: Int64?) {
        listenersSet = (actionHandle ?? 0) != 0
        recoverLostEvents()
    }

    /// Delivers the events the Notification Service Extension kept, oldest
    /// first, once the app's listeners are set. [skippingDisplayedOf] is a
    /// notification whose displayed event is being delivered live.
    public func recoverLostEvents(skippingDisplayedOf id: Int? = nil) {
        guard listenersSet else { return }
        // Not while presenting: those events are being delivered live.
        if id == nil {
            let lifeCycle: NotificationLifeCycle =
                AppLifeCycle.current == .terminated ? .terminated : .background
            for shown in DisplayedRecoveryRegistry.shared.takeDisplayed() {
                keepDisplayed(builder.displayedContent(
                    shown.content, at: shown.date, lifeCycle: lifeCycle))
            }
        }
        for (eventType, content) in LostEventsManager.shared.takeAll() {
            if eventType == Definitions.EVENT_NOTIFICATION_DISPLAYED, let id = id,
               builder.readId(content) == id {
                continue
            }
            emit(eventType, content)
        }
    }

    private func keepDisplayed(_ content: [String: Any]) {
        var content = content
        for key in Self.fieldsAbsentFromEvents { content.removeValue(forKey: key) }
        LostEventsManager.shared.save(
            eventType: Definitions.EVENT_NOTIFICATION_DISPLAYED, content: content)
    }

    /// The events kept until the app sets its listeners (0.12).
    private static let eventsKeptUntilListening: Set<String> = [
        Definitions.EVENT_NOTIFICATION_CREATED,
        Definitions.EVENT_NOTIFICATION_DISPLAYED,
        Definitions.EVENT_DEFAULT_ACTION,
        Definitions.EVENT_NOTIFICATION_DISMISSED
    ]

    private func emit(_ eventName: String, _ data: [String: Any]) {
        var data = data
        for key in Self.fieldsAbsentFromEvents { data.removeValue(forKey: key) }
        // Before the app sets its listeners Dart would drop the event (a launch
        // tap, for instance): kept and delivered once they are set, as 0.12.
        if !listenersSet && Self.eventsKeptUntilListening.contains(eventName) {
            LostEventsManager.shared.save(eventType: eventName, content: data)
            return
        }
        AwesomeEventsReceiver.shared.notifyAwesomeEvent(eventType: eventName, content: data)
    }

    /// `getInitialAction(removeFromEvents: true)`: the launch action isn't
    /// delivered to the action listener too (0.12).
    private func forgetKeptAction(_ action: [String: Any]?) {
        guard let action = action else { return }
        let id = builder.readId(action)
        let date = action[Definitions.NOTIFICATION_ACTION_DATE] as? String
        LostEventsManager.shared.remove { type, content in
            type == Definitions.EVENT_DEFAULT_ACTION && builder.readId(content) == id
                && content[Definitions.NOTIFICATION_ACTION_DATE] as? String == date
        }
    }

    /// Reads a stored content string (channelKey/groupKey) from a notification's
    /// injected payload.
    private func contentString(_ userInfo: [AnyHashable: Any], _ key: String) -> String? {
        guard let model = builder.notificationModel(fromUserInfo: userInfo) else {
            return nil
        }
        return builder.contentMap(fromModel: model)[key] as? String
    }

    private func removeDelivered(matchingKey key: String, value: String) {
        center.getDeliveredNotifications { [weak self] delivered in
            guard let self = self else { return }
            let ids = delivered
                .filter { self.contentString($0.request.content.userInfo, key) == value }
                .map { $0.request.identifier }
            if !ids.isEmpty {
                self.center.removeDeliveredNotifications(withIdentifiers: ids)
            }
        }
    }

    private func removePending(matchingKey key: String, value: String) {
        center.getPendingNotificationRequests { [weak self] pending in
            guard let self = self else { return }
            let ids = pending
                .filter { self.contentString($0.content.userInfo, key) == value }
                .map { $0.identifier }
            if !ids.isEmpty {
                self.center.removePendingNotificationRequests(withIdentifiers: ids)
            }
        }
    }
}
