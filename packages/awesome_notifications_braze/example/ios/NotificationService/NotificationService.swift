import AwesomeNotificationsBrazeExtension

/// Rebuilds every Braze push (mutable-content) as an awesome notification: the
/// channel's settings, images, buttons and the campaign's key-value pairs in
/// every event. Braze's own keys stay in it, for Braze's open analytics.
class NotificationService: AwesomeBrazeServiceExtension {}
