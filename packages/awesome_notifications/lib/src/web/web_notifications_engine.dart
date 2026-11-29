import 'package:flutter/services.dart' show PlatformException;

import '../../awesome_notifications.dart';
import 'web_notification_api.dart';

export 'web_notification_api.dart';

/// The core's web engine: the browser in the role the OS plays on the native
/// platforms, with the rules of the desktop engine (Windows and Linux follow
/// Android).
///
/// * Channels are kept as given (the browser has none): their sound and
///   importance decide whether a notification is silent.
/// * The four events carry the whole content, stamped as on Android: created
///   and displayed with the app's lifecycle at that moment, the action and the
///   dismissal with theirs.
/// * The lifecycle is Foreground while the page is visible, Background while
///   it's hidden.
/// * The permission covers Alert and Sound; the rest has no web meaning
///   (notSupported), as on desktop.
class WebNotificationsEngine {
  WebNotificationsEngine(
    this.api, {
    required this.assetUrl,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final WebNotificationApi api;
  final String Function(String key) assetUrl;
  final DateTime Function() _now;

  NotificationHandler? createdHandler;
  NotificationHandler? displayedHandler;
  ActionHandler? actionHandler;
  ActionHandler? dismissedHandler;

  final Map<String, Map<String, dynamic>> _channels = {};

  /// id → the model of each notification the page shows.
  final Map<int, Map<String, dynamic>> _shown = {};

  static const badgeStorageKey = 'awesome_notifications.badge';
  static const _webPermissions = {'Alert', 'Sound'};

  static String tagOf(int id) => 'awn.$id';

  // MARK: - Setup

  bool initialize(List<Map<String, dynamic>> channels) {
    for (final channel in channels) {
      setChannel(channel);
    }
    return true;
  }

  void setChannel(Map<String, dynamic> channel) {
    final key = channel[NOTIFICATION_CHANNEL_KEY];
    if (key is String) _channels[key] = Map<String, dynamic>.from(channel);
  }

  bool removeChannel(String channelKey) => _channels.remove(channelKey) != null;

  Map<String, dynamic>? channel(String? key) =>
      key == null ? null : _channels[key];

  NotificationLifeCycle get lifeCycle => api.pageVisible
      ? NotificationLifeCycle.Foreground
      : NotificationLifeCycle.Background;

  // MARK: - Permissions

  bool get isAllowed => api.permission == 'granted';

  /// The requested permissions still missing after asking the browser.
  Future<List<String>> requestPermissions(List<String> permissions) async {
    if (api.permission == null) return permissions;
    if (!isAllowed && api.permission != 'denied') await api.requestPermission();
    return isAllowed ? const [] : permissions;
  }

  /// The requested permissions granted now.
  List<String> checkPermissions(List<String> permissions) => [
        if (isAllowed)
          for (final permission in permissions)
            if (_webPermissions.contains(permission)) permission,
      ];

  /// 0.12.1 contract: permission name → granted | denied | notSupported.
  Map<String, String> permissionStatuses(List<String> permissions) => {
        for (final permission in permissions)
          permission: !_webPermissions.contains(permission)
              ? 'notSupported'
              : isAllowed
                  ? 'granted'
                  : 'denied',
      };

  // MARK: - Create

  /// Shows [model]'s notification: false when the browser refused it (no
  /// permission, no notifications).
  Future<bool> present(Map<String, dynamic> model) async {
    // A page can't schedule: never shown immediately by mistake.
    if (model[NOTIFICATION_SCHEDULE] != null) return false;

    final content = Map<String, dynamic>.from(
        (model[NOTIFICATION_CONTENT] as Map?) ?? const {});
    final id = content[NOTIFICATION_ID];
    if (id is! int) return false;

    validate(model, content);
    final channel = this.channel(content[NOTIFICATION_CHANNEL_KEY] as String?);

    final stamped = {...model, NOTIFICATION_CONTENT: stampCreated(content)};
    // 0.12.1: not shown in this lifecycle (or at all, without texts), but its
    // events are emitted.
    final hasText = [content[NOTIFICATION_TITLE], content[NOTIFICATION_BODY]]
        .any((text) => text is String && text.isNotEmpty);
    final shownHere = content[lifeCycle == NotificationLifeCycle.Foreground
            ? NOTIFICATION_DISPLAY_ON_FOREGROUND
            : NOTIFICATION_DISPLAY_ON_BACKGROUND] !=
        false;
    if (!hasText || !shownHere) {
      await notifyShown(stamped, displayed: hasText);
      return true;
    }
    final shown = api.show(
      tagOf(id),
      optionsOf(content, channel),
      onClick: () => _onClick(id),
      onClose: () => _onClosed(id),
    );
    if (!shown) return false;
    _shown[id] = stamped;
    _applyBadge(content, channel);
    await notifyShown(stamped);
    return true;
  }

  /// What 0.12.1 checked before creating a notification; throws its errors.
  void validate(Map<String, dynamic> model, Map<String, dynamic> content) {
    if (!isAllowed) {
      throw PlatformException(
          code: 'INSUFFICIENT_PERMISSIONS',
          message: 'Notifications are disabled',
          details: 'insufficientPermissions.global');
    }
    final key = content[NOTIFICATION_CHANNEL_KEY];
    final channel = key is String ? _channels[key] : null;
    if (channel == null) {
      throw PlatformException(
          code: 'INVALID_ARGUMENTS',
          message: "Notification channel '$key' does not exist.",
          details: 'arguments.invalid.notificationContent.$key');
    }
    if (channel[NOTIFICATION_IMPORTANCE] == NotificationImportance.None.name) {
      throw PlatformException(
          code: 'INSUFFICIENT_PERMISSIONS',
          message: "Channel '$key' is disabled",
          details: 'insufficientPermissions.channel.disabled.$key');
    }
  }

  /// Fills the created date, lifecycle and source of [content], when missing
  /// (a decorator may have stamped them).
  Map<String, dynamic> stampCreated(Map<String, dynamic> content) => {
        ...content,
        NOTIFICATION_CREATED_DATE:
            content[NOTIFICATION_CREATED_DATE] ?? _date(),
        NOTIFICATION_CREATED_LIFECYCLE:
            content[NOTIFICATION_CREATED_LIFECYCLE] ?? lifeCycle.name,
        NOTIFICATION_CREATED_SOURCE: content[NOTIFICATION_CREATED_SOURCE] ??
            NotificationSource.Local.name,
      };

  /// Emits the created and displayed events of a shown [model].
  Future<void> notifyShown(Map<String, dynamic> model,
      {bool displayed = true}) async {
    final content = stampCreated(Map<String, dynamic>.from(
        (model[NOTIFICATION_CONTENT] as Map?) ?? const {}));
    final created = createdHandler;
    final onDisplayed = displayed ? displayedHandler : null;
    if (created != null) await created(ReceivedNotification().fromMap(content));
    final current = lifeCycle;
    final displayedContent = {
      ...content,
      NOTIFICATION_DISPLAYED_DATE: _date(),
      NOTIFICATION_DISPLAYED_LIFECYCLE: current.name,
    };
    final id = content[NOTIFICATION_ID];
    if (id is int && _shown.containsKey(id)) {
      _shown[id] = {...model, NOTIFICATION_CONTENT: displayedContent};
    }
    if (onDisplayed != null) {
      await onDisplayed(ReceivedNotification().fromMap(displayedContent));
    }
  }

  /// The browser's options for a notification's [content] on [channel].
  WebNotificationOptions optionsOf(
      Map<String, dynamic> content, Map<String, dynamic>? channel) {
    final layout = content[NOTIFICATION_LAYOUT];
    final body = plainText(content[NOTIFICATION_BODY] as String?);
    final lines = [if (body.isNotEmpty) body];
    final progress = content[NOTIFICATION_PROGRESS];
    if (layout == NotificationLayout.ProgressBar.name && progress is num) {
      final percent = progress.clamp(0, 100).round();
      final filled = (percent / 10).round();
      lines.add('${'▰' * filled}${'▱' * (10 - filled)} $percent%');
    }
    final importance = channel?[NOTIFICATION_IMPORTANCE];
    final image = layout == NotificationLayout.BigPicture.name
        ? imageUrlOf(content[NOTIFICATION_BIG_PICTURE] as String?)
        : null;
    // A big picture without a large icon of its own is also the large icon:
    // the browsers that can't draw the big image (macOS, Firefox, Safari)
    // still show it.
    final icon =
        imageUrlOf(content[NOTIFICATION_LARGE_ICON] as String?) ?? image;
    return WebNotificationOptions(
      title: plainText(content[NOTIFICATION_TITLE] as String?),
      body: lines.join('\n'),
      icon: icon,
      image: image,
      silent: channel?[NOTIFICATION_PLAY_SOUND] == false ||
          importance == NotificationImportance.None.name ||
          importance == NotificationImportance.Min.name ||
          importance == NotificationImportance.Low.name,
      requireInteraction: content[NOTIFICATION_LOCKED] == true,
      renotify: channel?[NOTIFICATION_ONLY_ALERT_ONCE] != true,
    );
  }

  /// The URL the browser loads an image from: http(s) as is, asset:// through
  /// [assetUrl]; null for what a page can't load (resource://, file://).
  String? imageUrlOf(String? image) {
    if (image == null || image.isEmpty) return null;
    if (image.startsWith('http://') || image.startsWith('https://')) {
      return image;
    }
    const asset = 'asset://';
    if (image.startsWith(asset)) return assetUrl(image.substring(asset.length));
    return null;
  }

  /// A page notification shows plain text: the HTML tags the native
  /// platforms render are left out, and the entities decoded.
  static String plainText(String? html) {
    if (html == null || html.isEmpty) return '';
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&amp;', '&');
  }

  // MARK: - Browser callbacks

  /// A click on the body: as a tap on a native notification. It leaves the
  /// screen unless it's KeepOnTop or not autoDismissible, the page comes to
  /// the front for a Default action, and a DismissAction is a dismissal.
  Future<void> _onClick(int id) async {
    final model = _shown[id];
    if (model == null) return;
    final content = Map<String, dynamic>.from(
        (model[NOTIFICATION_CONTENT] as Map?) ?? const {});
    final actionType =
        content[NOTIFICATION_ACTION_TYPE] as String? ?? ActionType.Default.name;
    // The lifecycle the click found the app in.
    final current = lifeCycle;

    if (actionType == ActionType.DismissAction.name) {
      _forget(id, close: true);
      await _emitDismissed(content, current);
      return;
    }
    final keep = actionType == ActionType.KeepOnTop.name ||
        content[NOTIFICATION_AUTO_DISMISSIBLE] == false;
    if (!keep) _forget(id, close: true);
    if (actionType == ActionType.Default.name) api.focusPage();

    final handler = actionHandler;
    if (handler == null) return;
    await handler(ReceivedAction().fromMap({
      ...content,
      NOTIFICATION_BUTTON_KEY_PRESSED: '',
      NOTIFICATION_BUTTON_KEY_INPUT: '',
      NOTIFICATION_ACTION_DATE: _date(),
      NOTIFICATION_ACTION_LIFECYCLE: current.name,
      NOTIFICATION_ACTION_TYPE: actionType,
    }));
  }

  /// The user (or the browser) closed it.
  Future<void> _onClosed(int id) async {
    final model = _shown.remove(id);
    if (model == null) return;
    await _emitDismissed(
        Map<String, dynamic>.from(
            (model[NOTIFICATION_CONTENT] as Map?) ?? const {}),
        lifeCycle);
  }

  Future<void> _emitDismissed(
      Map<String, dynamic> content, NotificationLifeCycle current) async {
    final handler = dismissedHandler;
    if (handler == null) return;
    await handler(ReceivedAction().fromMap({
      ...content,
      NOTIFICATION_DISMISSED_DATE: _date(),
      NOTIFICATION_DISMISSED_LIFE_CYCLE: current.name,
    }));
  }

  // MARK: - Dismiss / cancel

  void _forget(int id, {required bool close}) {
    if (_shown.remove(id) != null && close) api.close(tagOf(id));
  }

  /// Closes the notifications whose model [matches] (all of them when null),
  /// with no dismissed event, as a dismiss / cancel from the app.
  void remove([bool Function(Map<String, dynamic> model)? matches]) {
    for (final entry in _shown.entries.toList()) {
      if (matches == null || matches(entry.value)) {
        _forget(entry.key, close: true);
      }
    }
  }

  List<int> get activeIds => _shown.keys.toList();

  bool isActive(int id) => _shown.containsKey(id);

  // MARK: - Badge

  /// 0.12.1: the content's `badge` is the app's badge; without it, a channel
  /// showing badges adds one.
  void _applyBadge(
      Map<String, dynamic> content, Map<String, dynamic>? channel) {
    final value = content[NOTIFICATION_BADGE];
    if (value is int) {
      badge = value;
    } else if (channel?[NOTIFICATION_CHANNEL_SHOW_BADGE] == true) {
      badge = badge + 1;
    }
  }

  int get badge => int.tryParse(api.read(badgeStorageKey) ?? '') ?? 0;

  set badge(int count) {
    final value = count < 0 ? 0 : count;
    api.write(badgeStorageKey, value == 0 ? null : '$value');
    api.setAppBadge(value);
  }

  String _date() => AwesomeDateUtils.parseDateToString(_now().toUtc())!;
}
