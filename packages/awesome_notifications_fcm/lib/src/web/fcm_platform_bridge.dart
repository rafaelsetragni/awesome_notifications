import '../../awesome_notifications_fcm.dart';

/// Internal: platform implementations only. Not part of the public API (it
/// may change at any time); apps use [AwesomeNotificationsFcm].
///
/// The push service in the app's own process, where there is no platform
/// channel (web).
abstract class FcmPlatformBridge {
  /// Starts receiving pushes: [onToken] receives the token (when the
  /// notifications are already allowed), [onSilentData] the silent data.
  Future<bool> initialize({
    required String? vapidKey,
    required PushTokenHandler onToken,
    required FcmSilentDataHandler onSilentData,
  });

  Future<bool> isFirebaseAvailable();

  /// The push token ('' when there is none).
  Future<String> token();

  Future<bool> deleteToken();
}
