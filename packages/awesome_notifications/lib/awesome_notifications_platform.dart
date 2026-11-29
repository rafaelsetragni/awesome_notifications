import 'package:awesome_notifications/i_awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'awesome_notifications_empty.dart';
import 'method_channel_awesome_notifications.dart';

abstract class AwesomeNotificationsPlatform extends PlatformInterface
    implements IAwesomeNotifications {
  /// Constructs a AwesomeNotificationsPlatform.
  AwesomeNotificationsPlatform() : super(token: _token);

  static final Object _token = Object();

  static AwesomeNotificationsPlatform? _instance;

  @visibleForTesting
  // From `defaultTargetPlatform`, not `dart:io`'s `Platform`, so this file
  // also compiles for the web (WASM included). Same values: android, ios,
  // macos, windows, linux, fuchsia.
  static String operatingSystem = defaultTargetPlatform.name.toLowerCase();

  /// The default instance of [AwesomeNotificationsPlatform] to use.
  ///
  /// Defaults to [MethodChannelAwesomeNotifications].
  static AwesomeNotificationsPlatform get instance {
    if (_instance == null) {
      switch (operatingSystem) {
        // Platforms with a native engine; the rest get the no-op
        // implementation.
        case "android":
        case "ios":
        case "macos":
        case "windows":
        case "linux":
          _instance = MethodChannelAwesomeNotifications();
          break;
        default:
          _instance = AwesomeNotificationsEmpty();
          break;
      }
    }
    return _instance!;
  }

  @visibleForTesting
  static void resetInstance() {
    _instance = null;
  }

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [AwesomeNotificationsPlatform] when
  /// they register themselves.
  static set instance(AwesomeNotificationsPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }
}
