import Foundation
import UserNotifications

/// Builds notifications from a serialized `NotificationModel`, injects the full
/// model into the delivered notification so it can be recovered later, and
/// stamps the lifecycle events (created/displayed/pressed/dismissed).
///
/// Created via a factory (an instance with injected helpers — not static utility
/// methods), mirroring the original IosAwnCore `NotificationBuilder`.
/// The deliverable produced by the builder chain: the built content plus an
/// optional delivery trigger contributed by a scheduling decorator.
public struct BuiltNotification {
    public let id: Int
    public let content: UNMutableNotificationContent
    public let trigger: UNNotificationTrigger?
    /// The (possibly decorator-transformed) model, so the caller stamps events
    /// from the same content that was built.
    public let model: [String: Any]
    /// A decorator took over delivery (e.g. media shown as Now Playing): the
    /// core posts nothing, still emits created + displayed, and the create call
    /// answers true (Android's `BuildOutcome.Handled`).
    public let isHandled: Bool
    public init(
        id: Int,
        content: UNMutableNotificationContent,
        trigger: UNNotificationTrigger? = nil,
        model: [String: Any],
        isHandled: Bool = false
    ) {
        self.id = id
        self.content = content
        self.trigger = trigger
        self.model = model
        self.isHandled = isHandled
    }

    /// The outcome of a decorator that took over delivery of [model].
    public static func handled(model: [String: Any]) -> BuiltNotification {
        let content = (model[Definitions.NOTIFICATION_CONTENT] as? [String: Any]) ?? [:]
        return BuiltNotification(
            id: MapUtils.shared.getInt(content[Definitions.NOTIFICATION_ID]) ?? 0,
            content: UNMutableNotificationContent(), model: model, isHandled: true)
    }
}

open class NotificationBuilder {

    public static func newInstance() -> NotificationBuilder {
        return NotificationBuilder()
    }

    /// The wrapped inner builder — the next in the decorator chain; nil for the
    /// base builder.
    private let inner: NotificationBuilder?
    public init(inner: NotificationBuilder? = nil) {
        self.inner = inner
    }

    private let stringUtils = StringUtils.shared
    private let mapUtils = MapUtils.shared
    private let jsonUtils = JsonUtils.shared

    // MARK: - Decorator chain

    /// Produces the deliverable for a model. The base builds the content (no
    /// trigger); a decorator overrides this, does its work, and calls [next] to
    /// delegate to the wrapped builder. The registry composes the chain in
    /// priority order so the build order is predictable. A decorator rejects the
    /// notification by returning nil (created = false) or by throwing an
    /// `AwesomeNotificationsException` (the call fails with that error).
    open func build(model: [String: Any]) throws -> BuiltNotification? {
        // Stamp the created lifecycle into the content BEFORE building, so it is
        // stored in the delivered notification's userInfo and round-trips to the
        // displayed/action events (otherwise a tapped notification reports a null
        // createdDate). Mirrors the original core's registerCreateEvent.
        var model = model
        let pushUserInfo = model.removeValue(forKey: Self.pushUserInfoKey) as? [String: Any]
        let stampedModel = stampCreatedLifecycle(into: model, lifeCycle: AppLifeCycle.current)
        guard let (id, content) = createNotificationContent(fromModel: stampedModel) else {
            return nil
        }
        // The push's own keys stay readable by other notification delegates
        // (e.g. firebase_messaging); the core's keys win.
        for (key, value) in pushUserInfo ?? [:] where content.userInfo[key] == nil {
            content.userInfo[key] = value
        }
        return BuiltNotification(id: id, content: content, trigger: nil, model: stampedModel)
    }

    /// Set by a push add-on on the model it built from a push: the push's
    /// payload, kept in the notification's `userInfo` beside the core's keys.
    public static let pushUserInfoKey = "awn.pushUserInfo"

    /// Delegates to the wrapped inner builder (called by decorators).
    public func next(_ model: [String: Any]) throws -> BuiltNotification? {
        return try inner?.build(model: model)
    }

    // MARK: - Lifecycle stamping (persisted into the stored content)

    /// Returns a copy of [model] with the created lifecycle (date/source/lifeCycle)
    /// merged into its `content` sub-map, unless already present. Persisting it in
    /// the content is what lets a later displayed/action event carry the
    /// createdDate — the original core stamped it the same way.
    public func stampCreatedLifecycle(
        into model: [String: Any],
        lifeCycle: NotificationLifeCycle = .foreground,
        source: NotificationSource = .local
    ) -> [String: Any] {
        var result = model
        var content = contentMap(fromModel: model)
        // Dart sends the unset fields as null (NSNull): unset, as for 0.12.
        let date = content[Definitions.NOTIFICATION_CREATED_DATE]
        if date == nil || date is NSNull {
            content[Definitions.NOTIFICATION_CREATED_DATE] = now()
            content[Definitions.NOTIFICATION_CREATED_LIFECYCLE] = lifeCycle.rawValue
            content[Definitions.NOTIFICATION_CREATED_SOURCE] = source.rawValue
        }
        result[Definitions.NOTIFICATION_CONTENT] = content
        return result
    }

    /// Returns a copy of [model] with the displayed lifecycle merged into its
    /// `content` sub-map. For an immediate notification the caller passes the
    /// created date/lifecycle; for a scheduled one, the (predicted) fire date and
    /// the `AppKilled` lifecycle (it may be shown while the app is not foreground).
    public func stampDisplayedLifecycle(
        into model: [String: Any],
        displayedDate: String,
        lifeCycle: NotificationLifeCycle
    ) -> [String: Any] {
        var result = model
        var content = contentMap(fromModel: model)
        content[Definitions.NOTIFICATION_DISPLAYED_DATE] = displayedDate
        content[Definitions.NOTIFICATION_DISPLAYED_LIFECYCLE] = lifeCycle.rawValue
        result[Definitions.NOTIFICATION_CONTENT] = content
        return result
    }

    /// Bakes the (predicted) displayed lifecycle into a built notification's stored
    /// userInfo, returning the updated deliverable. Immediate → displayed == created
    /// (date and lifecycle, as the original core); scheduled → the trigger's next fire date, lifecycle terminated
    /// (it may be shown while the app is not running).
    public func stampDisplayed(on built: BuiltNotification) -> BuiltNotification {
        let displayedDate: String
        let lifeCycle: NotificationLifeCycle
        if let fireDate = nextTriggerDate(built.trigger) {
            displayedDate = fireDate
            lifeCycle = .terminated
        } else {
            let content = contentMap(fromModel: built.model)
            displayedDate =
                (content[Definitions.NOTIFICATION_CREATED_DATE] as? String) ?? now()
            lifeCycle = NotificationLifeCycle(
                rawValue: content[Definitions.NOTIFICATION_CREATED_LIFECYCLE] as? String ?? ""
            ) ?? .foreground
        }
        let updatedModel = stampDisplayedLifecycle(
            into: built.model, displayedDate: displayedDate, lifeCycle: lifeCycle)
        // Rewrite the stored payload so the delivered notification carries it.
        if let json = jsonUtils.toJson(updatedModel) {
            built.content.userInfo[Definitions.NOTIFICATION_JSON] = json
        }
        return BuiltNotification(
            id: built.id, content: built.content,
            trigger: built.trigger, model: updatedModel)
    }

    /// The lifecycle of a notification a decorator delivered itself (no system
    /// notification): created now (unless already stamped) and displayed at the
    /// same date and lifecycle, as an immediate posted notification. Idempotent,
    /// so a decorator can stamp the model it keeps and the core stamps it again.
    public func stampHandledLifecycle(
        into model: [String: Any],
        lifeCycle: NotificationLifeCycle = AppLifeCycle.current
    ) -> [String: Any] {
        let created = stampCreatedLifecycle(into: model, lifeCycle: lifeCycle)
        let content = contentMap(fromModel: created)
        return stampDisplayedLifecycle(
            into: created,
            displayedDate: (content[Definitions.NOTIFICATION_CREATED_DATE] as? String) ?? now(),
            lifeCycle: NotificationLifeCycle(
                rawValue: content[Definitions.NOTIFICATION_CREATED_LIFECYCLE] as? String ?? ""
            ) ?? lifeCycle)
    }

    /// The next fire date of a delivery trigger (interval or calendar), formatted
    /// like the other lifecycle dates, or nil for an immediate (nil) trigger.
    private func nextTriggerDate(_ trigger: UNNotificationTrigger?) -> String? {
        if let calendar = trigger as? UNCalendarNotificationTrigger,
           let date = calendar.nextTriggerDate() {
            return format(date)
        }
        if let interval = trigger as? UNTimeIntervalNotificationTrigger,
           let date = interval.nextTriggerDate() {
            return format(date)
        }
        return nil
    }

    // MARK: - Build

    /// Builds the content for a notification from a serialized model, injecting
    /// the full model JSON so it can be recovered on display/tap/dismiss.
    /// Returns the notification id and the built content, or nil if invalid.
    public func createNotificationContent(
        fromModel model: [String: Any]
    ) -> (id: Int, content: UNMutableNotificationContent)? {
        let content = contentMap(fromModel: model)
        guard let id = mapUtils.getInt(content[Definitions.NOTIFICATION_ID]) else {
            return nil
        }

        let unContent = UNMutableNotificationContent()
        let title = mapUtils.getString(content[Definitions.NOTIFICATION_TITLE])
        if !stringUtils.isNullOrEmpty(title) { unContent.title = stringUtils.plainText(fromHtml: title!) }
        let body = mapUtils.getString(content[Definitions.NOTIFICATION_BODY])
        if !stringUtils.isNullOrEmpty(body) { unContent.body = stringUtils.plainText(fromHtml: body!) }
        let summary = mapUtils.getString(content[Definitions.NOTIFICATION_SUMMARY])
        if !stringUtils.isNullOrEmpty(summary) { unContent.subtitle = stringUtils.plainText(fromHtml: summary!) }
        unContent.categoryIdentifier = categoryIdentifier(forModel: model)
        if let thread = threadIdentifier(forContent: content) {
            unContent.threadIdentifier = thread
        }

        // The channel's configuration, in the 0.12 order: importance → sound,
        // then wakeUpScreen and critical alert (each may raise the
        // interruption level the previous one set).
        let channel = ChannelManager.shared.channel(
            forKey: mapUtils.getString(content[Definitions.NOTIFICATION_CHANNEL_KEY]))
        setBadge(content: content, channel: channel, unContent: unContent)
        let importance = setImportance(channel: channel, content: unContent)
        setSound(content: content, channel: channel, importance: importance, unContent: unContent)

        applyImages(content, to: unContent)

        setWakeUpScreen(content: content, unContent: unContent)
        setCriticalAlert(channel: channel, unContent: unContent)
        setUserInfoContent(model: model, content: unContent)
        return (id, unContent)
    }

    /// 0.12.1 `shouldDisplay`: whether [content] is presented by the running
    /// app in [lifeCycle] (default yes).
    func shouldDisplay(_ content: [String: Any], in lifeCycle: NotificationLifeCycle) -> Bool {
        switch lifeCycle {
        case .foreground:
            return mapUtils.getBool(content[Definitions.NOTIFICATION_DISPLAY_ON_FOREGROUND]) ?? true
        case .background:
            return mapUtils.getBool(content[Definitions.NOTIFICATION_DISPLAY_ON_BACKGROUND]) ?? true
        default:
            return true
        }
    }

    /// 0.12.1 `setBadgeIndicator`: the content's `badge` is the app's badge;
    /// without it, a channel showing badges adds one.
    func setBadge(
        content: [String: Any],
        channel: [String: Any]?,
        unContent: UNMutableNotificationContent
    ) {
        if let badge = mapUtils.getInt(content[Definitions.NOTIFICATION_BADGE]) {
            let value = max(badge, 0)
            unContent.badge = NSNumber(value: value)
            // The system sets the icon; where it can't be read back, the
            // counter follows here.
            if BadgeManager.shared.keepsCountInStorage { BadgeManager.shared.store(value) }
            return
        }
        if mapUtils.getBool(channel?[Definitions.NOTIFICATION_CHANNEL_SHOW_BADGE]) ?? false {
            unContent.badge = NSNumber(value: BadgeManager.shared.increment())
        }
    }

    // MARK: - Importance, sound and interruption level (0.12.1)

    /// 0.12 `setImportance`: the channel's importance (`Default` without one)
    /// is the interruption level — None/Min/Low passive, Default active,
    /// High/Max time sensitive (iOS 15 / macOS 12). The content has no
    /// importance of its own (0.12 never read one).
    @discardableResult
    func setImportance(
        channel: [String: Any]?,
        content unContent: UNMutableNotificationContent
    ) -> NotificationImportance {
        let importance = NotificationImportance.from(channel?[Definitions.NOTIFICATION_IMPORTANCE])
        if #available(iOS 15.0, macOS 12.0, *) {
            switch importance {
            case .none, .min, .low: unContent.interruptionLevel = .passive
            case .default: unContent.interruptionLevel = .active
            case .high, .max: unContent.interruptionLevel = .timeSensitive
            }
        }
        return importance
    }

    /// 0.12 `setSound`. A critical channel whose alerts can be delivered plays
    /// the content's custom sound, else the channel's sound source, else the
    /// default critical sound — or nothing when either the content or the
    /// channel turned the sound off, whatever the importance. Otherwise a
    /// Default/High/Max importance plays the same sources ending in the default
    /// sound (or nothing when turned off), and None/Min/Low plays nothing.
    func setSound(
        content: [String: Any],
        channel: [String: Any]?,
        importance: NotificationImportance,
        unContent: UNMutableNotificationContent
    ) {
        let playSound = (mapUtils.getBool(content[Definitions.NOTIFICATION_PLAY_SOUND]) ?? true)
            && (mapUtils.getBool(channel?[Definitions.NOTIFICATION_PLAY_SOUND]) ?? true)
        let customSound = mapUtils.getString(content[Definitions.NOTIFICATION_CUSTOM_SOUND])
        let soundSource = mapUtils.getString(channel?[Definitions.NOTIFICATION_SOUND_SOURCE])

        if CriticalAlertUtils.isCriticalAlertRequested(channel: channel)
            && CriticalAlertUtils.canDeliverCriticalAlerts() {
            guard playSound else {
                unContent.sound = nil
                return
            }
            if !stringUtils.isNullOrEmpty(customSound) {
                unContent.sound = AudioUtils.shared.getSoundFromSource(customSound)
                return
            }
            if !stringUtils.isNullOrEmpty(soundSource) {
                unContent.sound = AudioUtils.shared.getSoundFromSource(soundSource)
                return
            }
            unContent.sound = Self.defaultCriticalSound
            return
        }

        switch importance {
        case .default, .high, .max:
            guard playSound else {
                unContent.sound = nil
                return
            }
            if !stringUtils.isNullOrEmpty(customSound) {
                unContent.sound = AudioUtils.shared.getSoundFromSource(customSound)
                return
            }
            if !stringUtils.isNullOrEmpty(soundSource) {
                unContent.sound = AudioUtils.shared.getSoundFromSource(soundSource)
                return
            }
            unContent.sound = .default
        case .none, .min, .low:
            break
        }
    }

    static var defaultCriticalSound: UNNotificationSound { .defaultCritical }

    /// 0.12 `setWakeUpScreen`: `wakeUpScreen` makes it time sensitive (iOS 15 /
    /// macOS 12), over the importance's level.
    func setWakeUpScreen(content: [String: Any], unContent: UNMutableNotificationContent) {
        guard mapUtils.getBool(content[Definitions.NOTIFICATION_WAKE_UP_SCREEN]) ?? false else {
            return
        }
        if #available(iOS 15.0, macOS 12.0, *) {
            unContent.interruptionLevel = .timeSensitive
        }
    }

    /// 0.12.1 `setCriticalAlert`: a critical channel makes it critical (iOS 15 /
    /// macOS 12) when critical alerts can be delivered — over wakeUpScreen and
    /// the importance. Otherwise it keeps the standard delivery.
    func setCriticalAlert(channel: [String: Any]?, unContent: UNMutableNotificationContent) {
        guard CriticalAlertUtils.isCriticalAlertRequested(channel: channel) else { return }
        guard CriticalAlertUtils.canDeliverCriticalAlerts() else {
            NSLog("[AwesomeNotifications] Critical alert requested but not available; using standard delivery")
            return
        }
        if #available(iOS 15.0, macOS 12.0, *) {
            unContent.interruptionLevel = .critical
        }
    }

    /// 0.12 `setGrouping` + `setMessagingLayout`: the messaging layouts thread
    /// their channel's messages ("Messaging.<channelKey>", "MessagingGR.<channelKey>");
    /// any other notification is threaded by its group key.
    public func threadIdentifier(forContent content: [String: Any]) -> String? {
        let channelKey = mapUtils.getString(content[Definitions.NOTIFICATION_CHANNEL_KEY]) ?? ""
        switch mapUtils.getString(content[Definitions.NOTIFICATION_LAYOUT]) {
        case "Messaging": return "Messaging." + channelKey
        case "MessagingGroup": return "MessagingGR." + channelKey
        default:
            let groupKey = mapUtils.getString(content[Definitions.NOTIFICATION_GROUP_KEY])
            return stringUtils.isNullOrEmpty(groupKey) ? nil : groupKey
        }
    }

    // MARK: - Action buttons

    /// The serialized action buttons of a model (the `actionButtons` list).
    public func actionButtons(fromModel model: [String: Any]) -> [[String: Any]] {
        return (model[Definitions.NOTIFICATION_BUTTONS] as? [[String: Any]]) ?? []
    }

    /// The category identifier a notification should use: `DEFAULT` when it has
    /// no buttons, otherwise a deterministic id derived from the button keys so
    /// the same set of buttons reuses the same registered category.
    public func categoryIdentifier(forModel model: [String: Any]) -> String {
        let keys = actionButtons(fromModel: model)
            .compactMap { mapUtils.getString($0[Definitions.NOTIFICATION_BUTTON_KEY]) }
            .filter { !$0.isEmpty }
        return keys.isEmpty ? Definitions.DEFAULT_CATEGORY_IDENTIFIER : keys.joined(separator: ",")
    }

    /// Builds the `UNNotificationCategory` (with its actions) for a model's
    /// buttons, or nil when there are none. The caller registers it.
    public func actionCategory(forModel model: [String: Any]) -> UNNotificationCategory? {
        let buttons = actionButtons(fromModel: model)
        var actions: [UNNotificationAction] = []
        for button in buttons {
            guard let key = mapUtils.getString(button[Definitions.NOTIFICATION_BUTTON_KEY]),
                  !key.isEmpty else { continue }
            let label = stringUtils.plainText(
                fromHtml: mapUtils.getString(button[Definitions.NOTIFICATION_BUTTON_LABEL]) ?? key)
            let actionType =
                ActionType.from(mapUtils.getString(button[Definitions.NOTIFICATION_ACTION_TYPE]))

            var options: UNNotificationActionOptions = []
            if actionType == .default { options.insert(.foreground) }
            if mapUtils.getBool(button[Definitions.NOTIFICATION_IS_DANGEROUS_OPTION]) == true {
                options.insert(.destructive)
            }
            if mapUtils.getBool(button[Definitions.NOTIFICATION_AUTHENTICATION_REQUIRED]) == true {
                options.insert(.authenticationRequired)
            }

            if mapUtils.getBool(button[Definitions.NOTIFICATION_REQUIRE_INPUT_TEXT]) == true {
                actions.append(UNTextInputNotificationAction(
                    identifier: key, title: label, options: options))
            } else {
                actions.append(UNNotificationAction(
                    identifier: key, title: label, options: options))
            }
        }
        if actions.isEmpty { return nil }
        return UNNotificationCategory(
            identifier: categoryIdentifier(forModel: model),
            actions: actions,
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
    }

    /// Finds a button map by its key (nil for the content tap / unknown key).
    public func findButton(inModel model: [String: Any], key: String) -> [String: Any]? {
        if key.isEmpty { return nil }
        return actionButtons(fromModel: model).first {
            (mapUtils.getString($0[Definitions.NOTIFICATION_BUTTON_KEY]) ?? "") == key
        }
    }

    /// Attaches the notification image. iOS shows a single attachment, so prefer
    /// the big picture and fall back to the large icon — also when the big
    /// picture is set but cannot be loaded (dead URL, missing asset, …).
    private func applyImages(_ content: [String: Any], to unContent: UNMutableNotificationContent) {
        let sources = [
            mapUtils.getString(content[Definitions.NOTIFICATION_BIG_PICTURE]),
            mapUtils.getString(content[Definitions.NOTIFICATION_LARGE_ICON])
        ]
        if let attachment = firstAttachment(from: sources) {
            unContent.attachments = [attachment]
        }
    }

    /// The attachment of the first source that actually loads, in order.
    func firstAttachment(from sources: [String?]) -> UNNotificationAttachment? {
        for source in sources {
            if let attachment = bitmapAttachment(from: source) { return attachment }
        }
        return nil
    }

    private func bitmapAttachment(from source: String?) -> UNNotificationAttachment? {
        #if canImport(UIKit) || canImport(AppKit)
        guard let source = source, !source.isEmpty,
              let image = BitmapUtils.shared.getBitmapFromSource(source),
              let data = BitmapUtils.shared.pngData(image)
        else { return nil }

        // Each call writes into its own unique temp subfolder (like the original
        // core's `globallyUniqueString` subfolder), so concurrent builds never
        // share a path. The attachment identifier is unique too.
        let uniqueName = UUID().uuidString
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(uniqueName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            let fileURL = directory.appendingPathComponent(uniqueName + ".png")
            try data.write(to: fileURL)
            return try UNNotificationAttachment(
                identifier: uniqueName + ".png", url: fileURL, options: nil)
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Stores the full serialized model into userInfo for later recovery.
    private func setUserInfoContent(
        model: [String: Any],
        content: UNMutableNotificationContent
    ) {
        if let json = jsonUtils.toJson(model) {
            content.userInfo[Definitions.NOTIFICATION_JSON] = json
        }
    }

    // MARK: - Recover

    /// Rebuilds the model map from a delivered notification's userInfo.
    public func notificationModel(fromUserInfo userInfo: [AnyHashable: Any]) -> [String: Any]? {
        guard let json = userInfo[Definitions.NOTIFICATION_JSON] as? String else {
            return nil
        }
        return jsonUtils.fromJson(json)
    }

    /// The content sub-map of a serialized model.
    public func contentMap(fromModel model: [String: Any]) -> [String: Any] {
        return (model[Definitions.NOTIFICATION_CONTENT] as? [String: Any]) ?? [:]
    }

    // MARK: - Event registration (stamps date + lifecycle on the content)

    public func registerCreatedEvent(
        _ content: [String: Any],
        lifeCycle: NotificationLifeCycle
    ) -> [String: Any] {
        var map = content
        // Preserve values already stamped into the content (e.g. a scheduling
        // decorator sets the source to Schedule); only fill what's missing.
        map[Definitions.NOTIFICATION_CREATED_DATE] =
            content[Definitions.NOTIFICATION_CREATED_DATE] ?? now()
        map[Definitions.NOTIFICATION_CREATED_LIFECYCLE] =
            content[Definitions.NOTIFICATION_CREATED_LIFECYCLE] ?? lifeCycle.rawValue
        map[Definitions.NOTIFICATION_CREATED_SOURCE] =
            content[Definitions.NOTIFICATION_CREATED_SOURCE] ?? NotificationSource.local.rawValue
        return map
    }

    public func registerDisplayedEvent(
        _ content: [String: Any],
        lifeCycle: NotificationLifeCycle
    ) -> [String: Any] {
        var map = content
        map[Definitions.NOTIFICATION_DISPLAYED_DATE] = now()
        map[Definitions.NOTIFICATION_DISPLAYED_LIFECYCLE] = lifeCycle.rawValue
        return map
    }

    public func registerActionEvent(
        _ content: [String: Any],
        lifeCycle: NotificationLifeCycle,
        actionType: ActionType = .default
    ) -> [String: Any] {
        var map = content
        map[Definitions.NOTIFICATION_ACTION_DATE] = now()
        map[Definitions.NOTIFICATION_ACTION_LIFECYCLE] = lifeCycle.rawValue
        map[Definitions.NOTIFICATION_ACTION_TYPE] = actionType.rawValue
        return map
    }

    public func registerDismissedEvent(
        _ content: [String: Any],
        lifeCycle: NotificationLifeCycle
    ) -> [String: Any] {
        var map = content
        map[Definitions.NOTIFICATION_DISMISSED_DATE] = now()
        // 0.12: a dismissal fills its own lifecycle (dismissedLifeCycle).
        map[Definitions.NOTIFICATION_DISMISSED_LIFECYCLE] = lifeCycle.rawValue
        return map
    }

    /// What a notification's control does when used: the event to emit and
    /// its data, and the notification to dismiss (if any). The path a pressed
    /// button takes, open to add-ons whose controls are not notification
    /// buttons (a media remote command, for instance).
    ///
    /// [button] describes such a control (its key, `actionType`,
    /// `autoDismissible`); nil takes the model's button with [buttonKey].
    public func controlEvent(
        model: [String: Any],
        buttonKey: String,
        input: String? = nil,
        button: [String: Any]? = nil,
        lifeCycle: NotificationLifeCycle
    ) -> (eventName: String, data: [String: Any], dismissId: Int?) {
        let control = button ?? findButton(inModel: model, key: buttonKey)
        var content = contentMap(fromModel: model)
        content[Definitions.NOTIFICATION_BUTTON_KEY_PRESSED] = buttonKey
        if let input = input { content[Definitions.NOTIFICATION_BUTTON_KEY_INPUT] = input }
        let dismissId = shouldButtonAutoDismiss(control) ? readId(content) : nil
        if buttonActionType(control) == .dismissAction {
            return (Definitions.EVENT_NOTIFICATION_DISMISSED,
                    registerDismissedEvent(content, lifeCycle: lifeCycle), dismissId)
        }
        return (Definitions.EVENT_DEFAULT_ACTION,
                registerActionEvent(content, lifeCycle: lifeCycle, actionType: buttonActionType(control)),
                dismissId)
    }

    // MARK: - Dismiss concepts

    func readId(_ content: [String: Any]) -> Int? {
        return mapUtils.getInt(content[Definitions.NOTIFICATION_ID])
    }

    /// A `DismissAction` notification/button behaves like a user dismissal: it
    /// dismisses the notification and fires the dismiss event (ignoring
    /// autoDismissible).
    func isDismissAction(_ content: [String: Any]) -> Bool {
        return ActionType.from(
            mapUtils.getString(content[Definitions.NOTIFICATION_ACTION_TYPE])) == .dismissAction
    }

    /// The actionType of a pressed button (`.default` when the content itself was
    /// tapped / the button is unknown).
    func buttonActionType(_ button: [String: Any]?) -> ActionType {
        return ActionType.from(mapUtils.getString(button?[Definitions.NOTIFICATION_ACTION_TYPE]))
    }

    /// Whether a pressed button should auto-dismiss its notification.
    /// `DismissAction` always dismisses; `KeepOnTop` never; otherwise honor the
    /// button's `autoDismissible` flag (default true).
    func shouldButtonAutoDismiss(_ button: [String: Any]?) -> Bool {
        switch buttonActionType(button) {
        case .dismissAction: return true
        case .keepOnTop: return false
        default:
            return mapUtils.getBool(button?[Definitions.NOTIFICATION_AUTO_DISMISSIBLE] ?? "")
                ?? true
        }
    }

    private func now() -> String {
        return format(Date())
    }

    /// [content] displayed at [date], for an event computed afterwards.
    func displayedContent(
        _ content: [String: Any], at date: Date, lifeCycle: NotificationLifeCycle
    ) -> [String: Any] {
        var displayed = content
        displayed[Definitions.NOTIFICATION_DISPLAYED_DATE] = format(date)
        displayed[Definitions.NOTIFICATION_DISPLAYED_LIFECYCLE] = lifeCycle.rawValue
        return displayed
    }

    /// Formats a date the way all lifecycle dates are serialized (UTC), so Dart's
    /// `AwesomeDateUtils` parses it back consistently.
    private func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = TimeZone(identifier: Definitions.UTC_TIMEZONE)
        return formatter.string(from: date)
    }
}
