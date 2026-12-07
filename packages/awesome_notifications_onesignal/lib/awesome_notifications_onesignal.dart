/// OneSignal pushes shown by awesome_notifications.
///
/// Keep the official `onesignal_flutter` plugin in your app for everything
/// OneSignal offers (the user, tags, in-app messages…). This package makes every
/// OneSignal push be built and shown by the awesome_notifications core: its
/// channels, layouts, buttons and events. On Android it is the OneSignal SDK's
/// notification service extension; on iOS, an add-on of your app's Notification
/// Service Extension.
library;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bridge between OneSignal's pushes and the awesome_notifications core.
class AwesomeNotificationsOneSignal {
  static final AwesomeNotificationsOneSignal _instance =
      AwesomeNotificationsOneSignal.private(const MethodChannel(channelName));
  factory AwesomeNotificationsOneSignal() => _instance;

  @visibleForTesting
  AwesomeNotificationsOneSignal.private(this._channel);

  static const channelName = 'awesome_notifications_onesignal';

  /// The payload key with OneSignal's notification id (`custom.i`), in every
  /// notification this package shows.
  static const payloadIdKey = 'onesignalId';

  /// The payload key with the push's launch URL (`custom.u`), when it has one.
  static const payloadLaunchUrlKey = 'onesignalLaunchUrl';

  final MethodChannel _channel;

  /// OneSignal's pushes reach Android and iOS apps; elsewhere every call
  /// answers "unavailable".
  static bool get isPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Keeps [defaultChannelKey], the channel of a push that names none, for
  /// the pushes that arrive while the app is closed. Call it at every start,
  /// after `AwesomeNotifications().initialize`.
  Future<bool> initialize({String? defaultChannelKey}) async {
    if (!isPlatformSupported) return false;
    return await _channel.invokeMethod<bool>('initialize', {
          'defaultChannelKey': ?defaultChannelKey,
        }) ??
        false;
  }

  /// OneSignal's notification id of a notification this package showed, or
  /// null for any other notification.
  static String? oneSignalIdOf(ReceivedNotification notification) {
    final id = notification.payload?[payloadIdKey];
    return id == null || id.isEmpty ? null : id;
  }

  /// The launch URL OneSignal's push carried (null without one). The
  /// OneSignal SDK opens it on a tap, as for its own notifications.
  static String? launchUrlOf(ReceivedNotification notification) {
    final url = notification.payload?[payloadLaunchUrlKey];
    return url == null || url.isEmpty ? null : url;
  }
}
