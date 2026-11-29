/// What the web engine shows: a page notification's options, already in the
/// browser's terms.
class WebNotificationOptions {
  const WebNotificationOptions({
    required this.title,
    required this.body,
    this.icon,
    this.image,
    this.silent = false,
    this.requireInteraction = false,
    this.renotify = true,
  });

  final String title;
  final String body;

  /// The large icon's URL.
  final String? icon;

  /// The big picture's URL (shown by the browsers that support it).
  final String? image;

  /// No sound or vibration.
  final bool silent;

  /// Stays on screen until the user acts on it (Chrome and Edge).
  final bool requireInteraction;

  /// Alerts again when it replaces one with the same tag.
  final bool renotify;
}

/// The browser's notifications (`Notification`), behind an interface so the
/// web engine is testable without a browser.
///
/// What a page can do without a service worker:
/// * show a page notification (`new Notification(…)`), replaced in place when
///   shown again with the same tag;
/// * hear a click on its body and its closing by the user, while the page is
///   open;
/// * no action buttons (only a service worker's notification has them), and
///   nothing once the page is closed.
abstract class WebNotificationApi {
  /// The browser's permission: `granted`, `denied` or `default`; null when the
  /// browser has no notifications.
  String? get permission;

  /// Asks the user for the permission and answers the resulting one.
  Future<String?> requestPermission();

  /// Shows (or replaces, same [tag]) a notification: false when the browser
  /// refused it. [onClose] runs when the user (or the browser) closes it, not
  /// on [close].
  bool show(
    String tag,
    WebNotificationOptions options, {
    required void Function() onClick,
    required void Function() onClose,
  });

  /// Closes the notification of [tag], when shown, without [onClose].
  void close(String tag);

  /// Brings the page to the front.
  void focusPage();

  /// The page is visible (the app's foreground).
  bool get pageVisible;

  /// The IANA identifier of the browser's time zone.
  String get localTimeZone;

  /// The installed app's badge (0 clears it), where the browser has one.
  void setAppBadge(int count);

  /// A value kept by the page across reloads (localStorage).
  String? read(String key);

  /// Keeps [value] for [key] across reloads; null removes it.
  void write(String key, String? value);
}
