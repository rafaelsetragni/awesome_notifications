import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';

import '../../awesome_notifications_fcm.dart';

/// The browser's push service, as Firebase Cloud Messaging for the web sees
/// it, behind an interface so [WebFcmController] is testable without a
/// browser.
abstract class WebFcmApi {
  /// Firebase Messaging can run here (a secure page, a browser with push).
  Future<bool> isSupported();

  /// The notification permission: `granted`, `denied` or `default`.
  String? get permission;

  /// The token of this browser, bound to the plugin's service worker (asks
  /// for the permission when it isn't decided yet); null when there is none.
  Future<String?> getToken(String? vapidKey);

  Future<bool> deleteToken();

  /// Receives the messages of the plugin's service worker about pushes.
  set onMessage(void Function(Map<String, dynamic> message)? handler);
}

/// Firebase Cloud Messaging on the web. The plugin's service worker receives
/// the pushes and turns them into notification models, with the rules of the
/// Android decorator; this side shows them through the core while the page is
/// visible, reports the ones the worker showed by itself, and gives the silent
/// data to the app.
class WebFcmController implements FcmPlatformBridge {
  WebFcmController(
    this.api, {
    required this.create,
    required this.notifyShown,
    required this.channelKeys,
  });

  final WebFcmApi api;

  /// Shows a model through the core (its builders and events).
  final Future<bool> Function(Map<String, dynamic> model) create;

  /// Emits the created and displayed events of a model shown by the worker.
  final Future<void> Function(Map<String, dynamic> model) notifyShown;

  /// The app's channels, the first one for a push without its own.
  final List<String> Function() channelKeys;

  String? _vapidKey;
  PushTokenHandler? _onToken;
  FcmSilentDataHandler? _onSilentData;

  @override
  Future<bool> initialize({
    required String? vapidKey,
    required PushTokenHandler onToken,
    required FcmSilentDataHandler onSilentData,
  }) async {
    _vapidKey = vapidKey;
    _onToken = onToken;
    _onSilentData = onSilentData;
    api.onMessage = onMessage;
    if (!await api.isSupported()) return false;
    // Asking for the token now would prompt for the permission: only when it
    // is already granted (requestFirebaseAppToken asks).
    if (api.permission == 'granted') {
      final token = await api.getToken(vapidKey);
      if (token != null && token.isNotEmpty) await onToken(token);
    }
    return true;
  }

  @override
  Future<bool> isFirebaseAvailable() => api.isSupported();

  @override
  Future<String> token() async {
    if (!await api.isSupported()) return '';
    final token = await api.getToken(_vapidKey) ?? '';
    final handler = _onToken;
    if (token.isNotEmpty && handler != null) await handler(token);
    return token;
  }

  @override
  Future<bool> deleteToken() async =>
      await api.isSupported() && await api.deleteToken();

  /// A message of the service worker.
  @visibleForTesting
  Future<void> onMessage(Map<String, dynamic> message) async {
    switch (message['awn']) {
      case 'push':
        final model = _mapOf(message['model']);
        if (model == null) return;
        await create(_withChannel(model));
      case 'pushShown':
        final model = _mapOf(message['model']);
        if (model != null) await notifyShown(model);
      case 'silent':
        final data = _mapOf(message['data']);
        final handler = _onSilentData;
        if (data == null || handler == null) return;
        try {
          final silentData = FcmSilentData().fromMap(data);
          if (silentData != null) await handler(silentData);
        } catch (error) {
          debugPrint('Awesome Notifications FCM: an error occurred in your '
              'silent data handler:\n$error');
        }
    }
  }

  /// As on Android: a push without a channel uses the app's first one.
  Map<String, dynamic> _withChannel(Map<String, dynamic> model) {
    final content = _mapOf(model[NOTIFICATION_CONTENT]) ?? {};
    final key = content[NOTIFICATION_CHANNEL_KEY];
    if (key is String && key.isNotEmpty) return model;
    final keys = channelKeys();
    if (keys.isEmpty) return model;
    return {
      ...model,
      NOTIFICATION_CONTENT: {...content, NOTIFICATION_CHANNEL_KEY: keys.first},
    };
  }

  static Map<String, dynamic>? _mapOf(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : null;
}
