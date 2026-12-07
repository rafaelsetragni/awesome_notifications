import 'dart:async';
import 'dart:convert';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

import 'awesome_notifications.dart';
import 'awesome_notifications_platform_web.dart';
import 'src/web/js_web_notifications.dart';
import 'src/web/web_notifications_engine.dart';

/// Takes over `createNotification` on the web for the models an add-on owns:
/// answers null when the model isn't its own, true / false when it handled
/// it, or throws to reject it. It may update the map's `content` (a new
/// map): the created / displayed events of a handled model report it.
typedef WebNotificationBuilder = Future<bool?> Function(
    Map<String, dynamic> model);

/// Rewrites the model of a notification being created on the web (a new map),
/// before any builder sees it: the notification and its events report the
/// result. The web counterpart of the native builder decorators.
typedef WebNotificationTransformer = Future<Map<String, dynamic>> Function(
    Map<String, dynamic> model);

/// Which notifications a cancel / dismiss removes: the one with [id], every
/// one of [channelKey] or of [groupKey], or all of them (every field null).
class WebNotificationRemoval {
  final int? id;
  final String? channelKey;
  final String? groupKey;

  const WebNotificationRemoval({this.id, this.channelKey, this.groupKey});

  /// [model] (a model map, as given to a builder) is removed.
  bool matches(Map<String, dynamic> model) {
    final content = model[NOTIFICATION_CONTENT];
    if (content is! Map) return false;
    if (id != null) return content[NOTIFICATION_ID] == id;
    if (channelKey != null) {
      return content[NOTIFICATION_CHANNEL_KEY] == channelKey;
    }
    if (groupKey != null) return content[NOTIFICATION_GROUP_KEY] == groupKey;
    return true;
  }
}

/// Told when the app cancels or dismisses notifications, so an add-on can
/// release what it shows for them.
typedef WebRemovalListener = Future<void> Function(
    WebNotificationRemoval removal);

/// The web implementation: the browser's page notifications through
/// [WebNotificationsEngine], and the add-ons' own (media, calls, live
/// activities) through the builders they register.
///
/// The notifications are shown by the plugin's service worker
/// (`web/awesome_notifications_sw.js`, registered here): they have action
/// buttons, their clicks reach the app after a reload, and a click that
/// brings the app opens it when it was closed. Where a service worker can't
/// run (an insecure page), page notifications are used: no buttons, and they
/// live while the page is open.
class AwesomeNotificationsWeb extends AwesomeNotificationsPlatform {
  /// Constructs a AwesomeNotificationsWeb
  AwesomeNotificationsWeb();

  static void registerWith(Registrar registrar) {
    AwesomeNotificationsPlatform.instance = AwesomeNotificationsWeb();
  }

  static final List<WebNotificationTransformer> _transformers = [];
  static final List<WebNotificationBuilder> _builders = [];
  static final List<WebRemovalListener> _removalListeners = [];

  static WebNotificationsEngine? _engine;

  /// The plugin's service worker, served with the app's assets.
  static const serviceWorkerAsset =
      'packages/awesome_notifications/web/awesome_notifications_sw.js';

  /// The engine over the browser's notifications.
  static WebNotificationsEngine get engine =>
      _engine ??= WebNotificationsEngine(JsWebNotifications(),
          assetUrl: ui_web.assetManager.getAssetUrl);

  @visibleForTesting
  static set engine(WebNotificationsEngine engine) => _engine = engine;

  /// Lets an add-on rewrite (translate) every model before it's shown or
  /// given to a builder.
  static void registerNotificationTransformer(
      WebNotificationTransformer transformer) {
    if (!_transformers.contains(transformer)) _transformers.add(transformer);
  }

  /// Lets an add-on take over `createNotification` for the models it owns.
  /// [builder] receives the whole model map (content, actionButtons and every
  /// extension's entries).
  static void registerNotificationBuilder(WebNotificationBuilder builder) {
    if (!_builders.contains(builder)) _builders.add(builder);
  }

  /// Lets an add-on know when the app cancels or dismisses notifications
  /// (by id, channel, group or all of them).
  static void registerRemovalListener(WebRemovalListener listener) {
    if (!_removalListeners.contains(listener)) _removalListeners.add(listener);
  }

  static Future<void> _removed(WebNotificationRemoval removal) async {
    engine.remove(removal.matches);
    for (final listener in List.of(_removalListeners)) {
      await listener(removal);
    }
  }

  /// Emits the action event of [model] (a model map, as given to a builder),
  /// as a pressed button does: `onActionReceivedMethod` receives it.
  static Future<void> dispatchAction(
    Map<String, dynamic> model, {
    required String buttonKey,
    String? input,
    Map<String, dynamic>? button,
  }) async {
    final handler = engine.actionHandler;
    if (handler == null) return;
    final content = Map<String, dynamic>.from(
        (model[NOTIFICATION_CONTENT] as Map?) ?? const {});
    final action = ReceivedAction().fromMap({
      ...content,
      NOTIFICATION_BUTTON_KEY_PRESSED: buttonKey,
      NOTIFICATION_BUTTON_KEY_INPUT: input ?? '',
      if (button?[NOTIFICATION_ACTION_TYPE] != null)
        NOTIFICATION_ACTION_TYPE: button![NOTIFICATION_ACTION_TYPE],
      NOTIFICATION_ACTION_LIFECYCLE: NotificationLifeCycle.Foreground.name,
      NOTIFICATION_ACTION_DATE:
          AwesomeDateUtils.parseDateToString(DateTime.now().toUtc()),
    });
    await handler(action);
  }

  /// Creates a notification from a whole model map, as a push decorator
  /// does on the native platforms: the fields the app can't set (the created
  /// source and date) are kept.
  static Future<bool> createNotificationFromModel(
      Map<String, dynamic> model) async {
    final content = model[NOTIFICATION_CONTENT];
    final id = content is Map ? content[NOTIFICATION_ID] : null;
    if (id is int) _validateId(id);
    return _create(model);
  }

  /// Shows [model]: transformed by the add-ons, then by the builder that owns
  /// it or, when none does, by the engine.
  static Future<bool> _create(Map<String, dynamic> model) async {
    for (final transformer in List.of(_transformers)) {
      model = await transformer(model);
    }
    return await _build(model) ?? await engine.present(model);
  }

  /// Runs the builders: null when none took the model.
  static Future<bool?> _build(Map<String, dynamic> model) async {
    for (final builder in List.of(_builders)) {
      final handled = await builder(model);
      if (handled == null) continue;
      if (handled) await engine.notifyShown(model);
      return handled;
    }
    return null;
  }

  static const _allPermissions = [
    NotificationPermission.Alert,
    NotificationPermission.Sound,
    NotificationPermission.Badge,
    NotificationPermission.Vibration,
    NotificationPermission.Light
  ];

  static List<String> _names(List<NotificationPermission> permissions) =>
      [for (final permission in permissions) permission.name];

  static List<NotificationPermission> _permissionsOf(List<String> names) => [
        for (final name in names)
          ...NotificationPermission.values.where((p) => p.name == name),
      ];

  // MARK: - Setup

  @override
  Future<bool> initialize(
    String? defaultIcon,
    List<NotificationChannel> channels, {
    List<NotificationChannelGroup>? channelGroups,
    bool debug = false,
  }) async {
    AwesomeNotifications.localTimeZoneIdentifier = engine.api.localTimeZone;
    AwesomeNotifications.utcTimeZoneIdentifier = 'GMT';
    await engine.start(ui_web.assetManager.getAssetUrl(serviceWorkerAsset));
    return engine.initialize([for (final channel in channels) channel.toMap()]);
  }

  @override
  Future<bool> setListeners(
      {required ActionHandler onActionReceivedMethod,
      NotificationHandler? onNotificationCreatedMethod,
      NotificationHandler? onNotificationDisplayedMethod,
      ActionHandler? onDismissActionReceivedMethod}) async {
    engine
      ..actionHandler = onActionReceivedMethod
      ..createdHandler = onNotificationCreatedMethod
      ..displayedHandler = onNotificationDisplayedMethod
      ..dismissedHandler = onDismissActionReceivedMethod;
    // The click that opened the app, as on the native platforms.
    unawaited(engine.deliverLaunchAction());
    return true;
  }

  @override
  Future<void> setChannel(NotificationChannel notificationChannel,
          {bool forceUpdate = false}) async =>
      engine.setChannel(notificationChannel.toMap());

  @override
  Future<bool> removeChannel(String channelKey) async =>
      engine.removeChannel(channelKey) || channelKey.isNotEmpty;

  // MARK: - Permissions

  @override
  Future<bool> isNotificationAllowed() async => engine.isAllowed;

  @override
  Future<bool> requestPermissionToSendNotifications(
      {String? channelKey,
      List<NotificationPermission> permissions = _allPermissions,
      // A page can't open the browser's settings.
      bool openSettingsWhenDenied = false}) async {
    final missing = await engine.requestPermissions(_names(permissions));
    return missing.isEmpty;
  }

  @override
  Future<List<NotificationPermission>> checkPermissionList(
          {String? channelKey,
          List<NotificationPermission> permissions = _allPermissions}) async =>
      _permissionsOf(engine.checkPermissions(_names(permissions)));

  @override
  Future<Map<NotificationPermission, NotificationPermissionStatus>>
      getPermissionStatusList(
          {String? channelKey,
          List<NotificationPermission> permissions = _allPermissions}) async {
    final statuses = engine.permissionStatuses(_names(permissions));
    return {
      for (final permission in permissions)
        permission: NotificationPermissionStatus.values
            .firstWhere((s) => s.name == statuses[permission.name]),
    };
  }

  /// A denied permission can't be asked again by the page: the user changes
  /// it in the browser's site settings.
  @override
  Future<List<NotificationPermission>> shouldShowRationaleToRequest(
          {String? channelKey,
          List<NotificationPermission> permissions = _allPermissions}) async =>
      const [];

  // MARK: - Create

  @override
  Future<bool> createNotification({
    required NotificationContent content,
    List<NotificationActionButton>? actionButtons,
    List<NotificationExtension>? extensions,
  }) async {
    _validateId(content.id!);
    final Map<String, dynamic> data = NotificationModel(
      content: content,
      actionButtons: actionButtons,
    ).toMap();
    for (final extension in extensions ?? const <NotificationExtension>[]) {
      data.addAll(extension.toMap());
    }
    return await _create(data);
  }

  /// As the method channel does: the id must fit 32 bits.
  static void _validateId(int id) {
    if (id > 0x7FFFFFFF || id < -0x80000000) {
      throw ArgumentError(
          'The id field must be the limited to 32-bit size integer');
    }
  }

  /// As the method channel does: string entries holding JSON are decoded,
  /// extra top-level keys are kept, and any failure answers false.
  @override
  Future<bool> createNotificationFromJsonData(
      Map<String, dynamic> mapData) async {
    try {
      final normalized = Map<String, dynamic>.from(mapData);
      for (final key in normalized.keys.toList()) {
        final value = normalized[key];
        if (value is! String) continue;
        try {
          final decoded = json.decode(value);
          if (decoded is Map || decoded is List) normalized[key] = decoded;
        } catch (_) {
          // Not JSON: keep the string.
        }
      }
      final model = NotificationModel().fromMap(normalized);
      if (model == null) throw Exception('Notification map data is invalid');
      final data = model.toMap();
      for (final entry in normalized.entries) {
        data.putIfAbsent(entry.key, () => entry.value);
      }
      return await _create(data);
    } catch (_) {
      return false;
    }
  }

  // MARK: - Dismiss / cancel

  @override
  Future<void> dismiss(int id) => _removed(WebNotificationRemoval(id: id));

  @override
  Future<void> cancel(int id) => _removed(WebNotificationRemoval(id: id));

  @override
  Future<void> dismissNotificationsByChannelKey(String channelKey) =>
      _removed(WebNotificationRemoval(channelKey: channelKey));

  @override
  Future<void> cancelNotificationsByChannelKey(String channelKey) =>
      _removed(WebNotificationRemoval(channelKey: channelKey));

  @override
  Future<void> dismissNotificationsByGroupKey(String groupKey) =>
      _removed(WebNotificationRemoval(groupKey: groupKey));

  @override
  Future<void> cancelNotificationsByGroupKey(String groupKey) =>
      _removed(WebNotificationRemoval(groupKey: groupKey));

  @override
  Future<void> dismissAllNotifications() =>
      _removed(const WebNotificationRemoval());

  @override
  Future<void> cancelAll() => _removed(const WebNotificationRemoval());

  @override
  Future<bool> isNotificationActiveOnStatusBar({required int id}) async =>
      engine.isActive(id);

  @override
  Future<List<int>> getAllActiveNotificationIdsOnStatusBar() async =>
      engine.activeIds;

  // MARK: - Badge

  @override
  Future<int> getGlobalBadgeCounter() async => engine.badge;

  @override
  Future<void> setGlobalBadgeCounter(int? amount) async =>
      engine.badge = amount ?? 0;

  @override
  Future<int> incrementGlobalBadgeCounter() async {
    engine.badge = engine.badge + 1;
    return engine.badge;
  }

  @override
  Future<int> decrementGlobalBadgeCounter() async {
    engine.badge = engine.badge - 1;
    return engine.badge;
  }

  @override
  Future<void> resetGlobalBadge() async => engine.badge = 0;

  // MARK: - App

  @override
  Future<NotificationLifeCycle> getAppLifeCycle() async => engine.lifeCycle;

  /// The click (on a notification of the service worker) that opened the
  /// app.
  @override
  Future<ReceivedAction?> getInitialNotificationAction(
          {bool removeFromActionEvents = false}) async =>
      engine.takeLaunchAction(remove: removeFromActionEvents);

  @override
  Future<String> getLocalTimeZoneIdentifier() async => engine.api.localTimeZone;

  @override
  Future<String> getUtcTimeZoneIdentifier() async => 'GMT';

  /// Android resources don't exist on the web.
  @override
  Future<Uint8List?> getDrawableData(String drawablePath) async => null;

  /// The browser's site settings can't be opened by a page.
  @override
  Future<void> showNotificationConfigPage({String? channelKey}) async {}

  @override
  Future<void> showAlarmPage() async {}

  @override
  Future<void> showGlobalDndOverridePage() async {}

  @override
  Future<void> dispose() async {}
}
