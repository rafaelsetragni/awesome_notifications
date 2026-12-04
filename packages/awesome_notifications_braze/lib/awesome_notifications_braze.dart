/// Braze pushes built and shown by awesome_notifications, on Android and iOS.
///
/// Keep the official `braze_plugin` for everything Braze offers (the user,
/// in-app messages, content cards, analytics…): this package only takes over
/// how its pushes are displayed. Each Braze push becomes a notification of the
/// core (its channels, layouts, buttons and events), also with the app
/// terminated: on Android through the Braze SDK's notification factory, on iOS
/// through the app's Notification Service Extension. Both plugins see the
/// actions on them: the core's events and listeners, and Braze's analytics,
/// push events and deep links.
library;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bridge between Braze's pushes and the awesome_notifications core.
class AwesomeNotificationsBraze {
  static final AwesomeNotificationsBraze _instance =
      AwesomeNotificationsBraze.private(const MethodChannel(channelName));
  factory AwesomeNotificationsBraze() => _instance;

  @visibleForTesting
  AwesomeNotificationsBraze.private(this._channel);

  static const channelName = 'awesome_notifications_braze';

  /// The payload key that marks a notification built from a Braze push.
  static const brazeKey = '_ab';

  final MethodChannel _channel;

  /// Braze pushes are bridged on Android and iOS; elsewhere every call answers
  /// "unavailable".
  static bool get isPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Starts the bridge. [defaultChannelKey] is the channel (created with
  /// `AwesomeNotifications().initialize`) a push uses when it names none: it
  /// is kept natively, so pushes received with the app terminated use it too.
  ///
  /// On iOS this also sends the device token to Braze and lets Braze see the
  /// pushes received and opened: call it after initializing
  /// `awesome_notifications`. On Android the opens, the button clicks and the
  /// dismissals reach Braze with no call (also with the app terminated).
  Future<bool> initialize({String? defaultChannelKey}) async {
    if (!isPlatformSupported) return false;
    return await _channel.invokeMethod<bool>('initialize', {
          'defaultChannelKey': ?defaultChannelKey,
        }) ??
        false;
  }

  /// Whether [notification] was built from a Braze push.
  static bool isBrazeNotification(ReceivedNotification notification) =>
      notification.payload?[brazeKey] == 'true';
}
