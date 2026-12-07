import Foundation

/// Routes the `awesome_notifications` method-channel protocol to the engine.
/// A call fails by answering an `AwesomeNotificationsException`, which the
/// bridges turn into a `FlutterError`.
///
/// Flutter-free and shared by the iOS and macOS plugin bridges, which only adapt
/// `result` to `FlutterResult`, answer platform-specific methods (e.g.
/// `getPlatformVersion`) and report `FlutterMethodNotImplemented` when this
/// returns false. Methods the core doesn't know fall through to the decorators
/// registered in `AwesomeMethodHandlerRegistry`.
public final class AwesomeMethodRouter {

    public static let shared = AwesomeMethodRouter()
    init() {}

    private var core: AwesomeNotifications { AwesomeNotifications.shared }
    private let mapUtils = MapUtils.shared

    /// Handles `method`; calls `result` exactly once and returns true, or
    /// returns false (without calling `result`) when nobody implements it.
    public func handle(
        method: String,
        arguments: Any?,
        result: @escaping (Any?) -> Void
    ) -> Bool {
        switch method {

        case "initialize":
            let args = arguments as? [String: Any]
            let channels = (args?[Definitions.INITIALIZE_CHANNELS] as? [[String: Any]]) ?? []
            core.initialize(channels: channels)
            result(true)

        case "getLocalTimeZoneIdentifier":
            result(TimeZone.current.identifier)

        case "getUtcTimeZoneIdentifier":
            result("GMT") // 0.12.1's name for it

        case "setEventHandles":
            // Foreground events are delivered live through the channel; with the
            // listeners set, the events the extension kept are delivered too.
            result(true)
            let args = arguments as? [String: Any]
            core.setEventHandles(actionHandle: mapUtils.getInt(args?["actionHandle"]).map(Int64.init))

        case "getInitialAction":
            // The action that launched the app (killed state), or nil.
            let removeFromEvents = arguments as? Bool ?? false
            core.getInitialAction(removeFromEvents: removeFromEvents) { result($0) }

        case "isNotificationAllowed":
            core.isNotificationAllowed { result($0) }

        case "requestNotifications":
            // Dart expects back the permissions still MISSING after the request
            // (empty list = everything granted).
            permissionCall(arguments, result) { permissions, channelKey in
                let args = arguments as? [String: Any]
                PermissionManager.shared.requestUserPermissions(
                    permissions,
                    filteringByChannelKey: channelKey,
                    openSettingsWhenDenied: args?[Definitions.NOTIFICATION_OPEN_SETTINGS_WHEN_DENIED] as? Bool ?? false
                ) { result($0) }
            }

        case "getPermissionStatuses":
            permissionCall(arguments, result) { permissions, channelKey in
                core.getPermissionStatuses(permissions, filteringByChannelKey: channelKey) {
                    result($0)
                }
            }

        case "checkPermissions":
            permissionCall(arguments, result) { permissions, channelKey in
                PermissionManager.shared.arePermissionsAllowed(
                    permissions, filteringByChannelKey: channelKey
                ) { allowed in DispatchQueue.main.async { result(allowed) } }
            }

        case "shouldShowRationale":
            permissionCall(arguments, result) { permissions, _ in
                PermissionManager.shared.shouldShowRationale(permissions) { needed in
                    DispatchQueue.main.async { result(needed) }
                }
            }

        // Apple has one settings page for the app (0.12.1).
        case "showNotificationPage", "showAlarmPage", "showGlobalDndPage":
            PermissionManager.shared.showSettingsPage { result(true) }

        case "getAppLifeCycle":
            result(AppLifeCycle.current.rawValue)

        case "getDrawableData":
            let reference = arguments as? String
            DispatchQueue.global(qos: .userInitiated).async {
                let data = BitmapUtils.shared.getBitmapFromSource(reference)
                    .flatMap { BitmapUtils.shared.pngData($0) }
                DispatchQueue.main.async { result(data) }
            }

        case "removeNotificationChannel":
            if let key = arguments as? String {
                result(ChannelManager.shared.removeChannel(key))
            } else {
                result(AwesomeNotificationsException(
                    code: AwesomeNotificationsException.CODE_INVALID_ARGUMENTS,
                    message: "Empty channel key",
                    detailedCode: AwesomeNotificationsException.DETAILED_INVALID_ARGUMENTS
                        + ".channel.key"))
            }

        // 0.12.1 badge counter.
        case "getBadgeCount":
            result(BadgeManager.shared.count)

        case "setBadgeCount":
            if let count = mapUtils.getInt(arguments) {
                BadgeManager.shared.count = count
                result(nil)
            } else {
                result(AwesomeNotificationsException(
                    code: AwesomeNotificationsException.CODE_INVALID_ARGUMENTS,
                    message: "Invalid Badge value",
                    detailedCode: AwesomeNotificationsException.DETAILED_INVALID_ARGUMENTS
                        + ".badge.value"))
            }

        case "incBadgeCount":
            result(BadgeManager.shared.increment())

        case "decBadgeCount":
            result(BadgeManager.shared.decrement())

        case "resetBadge":
            BadgeManager.shared.reset()
            result(nil)

        case "setNotificationChannel":
            if let args = arguments as? [String: Any] { core.setChannel(args) }
            result(true)

        case "createNewNotification":
            if let args = arguments as? [String: Any] {
                core.createNotification(
                    args, completion: { result($0) }, failure: { result($0) })
            } else {
                result(false)
            }

        case "dismissNotification":
            if let id = mapUtils.getInt(arguments) { core.dismiss(id: id) }
            result(true)

        case "cancelNotification":
            if let id = mapUtils.getInt(arguments) { core.cancel(id: id) }
            result(true)

        case "dismissNotificationsByChannelKey":
            if let key = arguments as? String { core.dismissByChannelKey(key) }
            result(true)

        case "cancelNotificationsByChannelKey":
            if let key = arguments as? String { core.cancelByChannelKey(key) }
            result(true)

        case "dismissNotificationsByGroupKey":
            if let key = arguments as? String { core.dismissByGroupKey(key) }
            result(true)

        case "cancelNotificationsByGroupKey":
            if let key = arguments as? String { core.cancelByGroupKey(key) }
            result(true)

        case "isNotificationActive":
            if let id = mapUtils.getInt(arguments) {
                core.isActiveOnStatusBar(id: id) { result($0) }
            } else {
                result(AwesomeNotificationsException(
                    code: AwesomeNotificationsException.CODE_MISSING_ARGUMENTS,
                    message: "Id is required",
                    detailedCode: AwesomeNotificationsException.DETAILED_REQUIRED_ARGUMENTS))
            }

        case "getAllActiveNotificationIds":
            core.activeIdsOnStatusBar { result($0) }

        case "dismissAllNotifications":
            core.dismissAllNotifications()
            result(true)

        case "cancelAllNotifications":
            core.cancelAll()
            result(true)

        default:
            // Let registered decorators (e.g. localization) answer their own methods.
            return AwesomeMethodHandlerRegistry.shared.handle(
                method: method,
                arguments: arguments,
                result: result
            )
        }
        return true
    }

    /// 0.12.1: the arguments map and a non-empty permission list are required.
    private func permissionCall(
        _ arguments: Any?,
        _ result: (Any?) -> Void,
        _ answer: (_ permissions: [String], _ channelKey: String?) -> Void
    ) {
        guard let args = arguments as? [String: Any] else {
            result(AwesomeNotificationsException(
                code: AwesomeNotificationsException.CODE_MISSING_ARGUMENTS,
                message: "Arguments are missing",
                detailedCode: AwesomeNotificationsException.DETAILED_REQUIRED_ARGUMENTS))
            return
        }
        guard let permissions = args[Definitions.NOTIFICATION_PERMISSIONS] as? [String],
              !permissions.isEmpty else {
            result(AwesomeNotificationsException(
                code: AwesomeNotificationsException.CODE_INVALID_ARGUMENTS,
                message: "Permission list is required",
                detailedCode: AwesomeNotificationsException.DETAILED_REQUIRED_ARGUMENTS
                    + ".permissionList"))
            return
        }
        answer(permissions, args[Definitions.NOTIFICATION_CHANNEL_KEY] as? String)
    }
}
