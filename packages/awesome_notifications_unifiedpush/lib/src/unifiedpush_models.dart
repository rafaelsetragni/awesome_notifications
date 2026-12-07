import 'dart:typed_data';

/// Where your application server sends this app's pushes: a Web Push
/// subscription (RFC 8030 endpoint, RFC 8291 keys).
class UnifiedPushEndpoint {
  const UnifiedPushEndpoint({
    required this.url,
    required this.p256dh,
    required this.auth,
  });

  /// The push resource your server POSTs the encrypted message to.
  final String url;

  /// The public key the messages are encrypted for (base64url).
  final String p256dh;

  /// The authentication secret (base64url).
  final String auth;

  /// The subscription as a browser's `PushSubscription.toJSON()`: any Web
  /// Push library of your server takes it as is.
  Map<String, dynamic> toSubscription() => {
        'endpoint': url,
        'keys': {'p256dh': p256dh, 'auth': auth},
      };

  @override
  String toString() => 'UnifiedPushEndpoint($url)';
}

/// A push that isn't a notification: the app's own data.
class UnifiedPushMessage {
  const UnifiedPushMessage(
      {required this.bytes, required this.text, this.json, this.id});

  /// The decrypted message.
  final Uint8List bytes;

  /// [bytes] as UTF-8 text (malformed sequences replaced).
  final String text;

  /// [text] as a JSON object, when it is one.
  final Map<String, dynamic>? json;

  /// The distributor's message id, when it gave one.
  final String? id;
}

/// Why a registration failed.
enum UnifiedPushFailure {
  /// No distributor is installed: the user needs one (for example
  /// KUnifiedPush on KDE Plasma, or ntfy).
  noDistributor,

  /// Several distributors are installed: ask the user which one, then
  /// register with it (`distributors` lists them).
  chooseDistributor,

  /// The distributor or the bus failed.
  internalError,

  /// The distributor's server can't be reached.
  network,

  /// The user must act in the distributor (for example, log in).
  actionRequired,

  /// The distributor needs your server's VAPID public key (`vapid` in
  /// `initialize`).
  vapidRequired,

  /// The distributor refused this app.
  unauthorized,
}

/// The answer of `register`.
class UnifiedPushRegistration {
  const UnifiedPushRegistration.succeeded(this.distributor) : failure = null;
  const UnifiedPushRegistration.failed(this.failure, [this.distributor]);

  /// The distributor: its bus name on Linux (`org.unifiedpush.Distributor.*`),
  /// its package name on Android.
  final String? distributor;
  final UnifiedPushFailure? failure;

  bool get succeeded => failure == null;
}

/// Receives the endpoint, at the first registration and whenever it
/// changes: send it to your server.
typedef UnifiedPushEndpointHandler = Future<void> Function(
    UnifiedPushEndpoint endpoint);

/// Receives the pushes that are data for the app.
typedef UnifiedPushMessageHandler = Future<void> Function(
    UnifiedPushMessage message);

/// Told when the distributor no longer delivers to this app.
typedef UnifiedPushUnregisteredHandler = Future<void> Function();
