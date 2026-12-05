import AwesomeNotificationsOneSignalExtension

/// Rebuilds every OneSignal push (mutable-content) as an awesome notification:
/// the channel's settings, images, buttons and the additional data in every
/// event. OneSignal's own work (confirmed deliveries, badge increments) still
/// runs.
class NotificationService: AwesomeOneSignalServiceExtension {}
