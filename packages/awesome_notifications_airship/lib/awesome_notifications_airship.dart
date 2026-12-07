/// Airship pushes built and shown by awesome_notifications.
///
/// The app keeps the official `airship_flutter` plugin for everything Airship
/// offers (channel, named user, tags, in-app automation, Message Center…).
/// This package takes over how Airship's pushes are shown: natively, also with
/// the app terminated, each push becomes a notification of the core (its
/// channels, layouts, buttons and events) instead of one built by the Airship
/// SDK. On Android it replaces the SDK's notification provider; on iOS the
/// app's Notification Service Extension builds the pushes (see the README).
///
/// Both plugins keep their events: the core's (created, displayed, action,
/// dismissed) as for a local notification, and Airship's (push received,
/// notification response, deep links, actions and open analytics), reported
/// natively, with nothing to call.
library;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bridge between Airship's pushes and the awesome_notifications core.
class AwesomeNotificationsAirship {
  static final AwesomeNotificationsAirship _instance =
      AwesomeNotificationsAirship.private(const MethodChannel(channelName));
  factory AwesomeNotificationsAirship() => _instance;

  @visibleForTesting
  AwesomeNotificationsAirship.private(this._channel);

  static const channelName = 'awesome_notifications_airship';

  /// The payload key of the Airship send id on Android.
  static const androidSendIdKey = 'com.urbanairship.push.PUSH_ID';

  /// The payload key of the Airship send id on iOS.
  static const iosSendIdKey = '_';

  /// The payload key of the Airship send metadata (both platforms).
  static const metadataKey = 'com.urbanairship.metadata';

  final MethodChannel _channel;

  /// Airship's pushes are shown by this package on Android and iOS; elsewhere
  /// every call answers "unavailable".
  static bool get isPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Whether a notification came from an Airship push: its payload carries
  /// Airship's send id or metadata (every push this package shows does).
  static bool isAirshipNotification(ReceivedNotification notification) {
    final payload = notification.payload;
    if (payload == null) return false;
    return payload[androidSendIdKey] != null ||
        payload[iosSendIdKey] != null ||
        payload[metadataKey] != null;
  }

  /// Whether Airship's pushes are shown through the core right now. On
  /// Android, true once Airship took off with this package's notification
  /// provider. On iOS, true once Airship took off: the app's Notification
  /// Service Extension builds each push, out of the app's sight.
  Future<bool> isActive() async {
    if (!isPlatformSupported) return false;
    return await _channel.invokeMethod<bool>('isActive') ?? false;
  }
}
