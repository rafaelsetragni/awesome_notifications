import 'dart:convert';

/// A button of a notification, in the browser's terms.
class WebNotificationAction {
  const WebNotificationAction(this.key, this.label);

  /// The button's key (the `action` the browser reports).
  final String key;
  final String label;
}

/// A click or a closing the browser reported for a notification the page
/// doesn't hold (shown before a reload, or the click that opened the app).
class WebNotificationEvent {
  const WebNotificationEvent({
    required this.isClick,
    required this.tag,
    this.buttonKey = '',
    this.model,
  });

  /// A click (on the body or a button); otherwise, a closing.
  final bool isClick;
  final String tag;

  /// The pressed button's key, '' for the body.
  final String buttonKey;

  /// The model the notification was shown with.
  final Map<String, dynamic>? model;
}

/// The page address the service worker opens the app with: the page's own,
/// plus the click in the [parameter] query parameter.
abstract final class WebLaunch {
  static const parameter = 'awn_launch';

  /// The click in [href], when the service worker opened it.
  static WebNotificationEvent? eventOf(String href) {
    final raw = Uri.tryParse(href)?.queryParameters[parameter];
    if (raw == null) return null;
    try {
      final message = jsonDecode(raw);
      final tag = message is Map ? message['tag'] : null;
      if (message is! Map || message['awn'] != 'click' || tag is! String) {
        return null;
      }
      final action = message['action'];
      final model = message['model'];
      return WebNotificationEvent(
        isClick: true,
        tag: tag,
        buttonKey: action is String ? action : '',
        model: model is Map ? model.cast<String, dynamic>() : null,
      );
    } on FormatException {
      return null;
    }
  }

  /// [href] without the launch parameter (the other parameters and the
  /// fragment kept).
  static String withoutLaunch(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null || !uri.queryParameters.containsKey(parameter)) return href;
    final query = Map.of(uri.queryParameters)..remove(parameter);
    final search = query.isEmpty ? '' : '?${Uri(queryParameters: query).query}';
    final fragment = uri.hasFragment ? '#${uri.fragment}' : '';
    return '${uri.scheme}://${uri.authority}${uri.path}$search$fragment';
  }
}

/// What the web engine shows: a notification's options, already in the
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
    this.actions = const [],
    this.data,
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

  /// The buttons (only a service worker's notification shows them).
  final List<WebNotificationAction> actions;

  /// Kept by the browser with the notification, for the service worker.
  final Map<String, dynamic>? data;
}

/// The browser's notifications, behind an interface so the web engine is
/// testable without a browser.
///
/// With the plugin's service worker (a secure page: https or localhost), the
/// notifications have action buttons and their clicks reach the app after a
/// reload, or open it when it was closed. Without it, a page notification
/// (`new Notification(…)`) has no buttons and lives while the page is open.
abstract class WebNotificationApi {
  /// Registers the service worker at [serviceWorkerUrl]; the page
  /// notifications are used when it can't be.
  Future<void> prepare(String serviceWorkerUrl);

  /// The notifications have buttons (the service worker is running).
  bool get hasActions;

  /// The page's address, opened by a click that must bring the app back.
  String get pageUrl;

  /// The models of the notifications still on screen (after a reload).
  Future<List<Map<String, dynamic>>> shownModels();

  /// The click that opened this page, once.
  WebNotificationEvent? takeLaunchEvent();

  /// Receives the events of the notifications the page doesn't hold.
  set onEvent(void Function(WebNotificationEvent event)? handler);

  /// The browser's permission: `granted`, `denied` or `default`; null when the
  /// browser has no notifications.
  String? get permission;

  /// Asks the user for the permission and answers the resulting one.
  Future<String?> requestPermission();

  /// Shows (or replaces, same [tag]) a notification: false when the browser
  /// refused it. [onClick] receives the pressed button's key ('' for the
  /// body); [onClose] runs when the user (or the browser) closes it, not on
  /// [close].
  bool show(
    String tag,
    WebNotificationOptions options, {
    required void Function(String buttonKey) onClick,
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
