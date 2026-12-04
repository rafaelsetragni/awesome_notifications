/// A WNS channel: the address your server posts this app's pushes to.
class WnsChannel {
  const WnsChannel({required this.uri, required this.expiration});

  /// The channel URI. Send it to your server, which posts to it with an access
  /// token of your Azure app.
  final String uri;

  /// When the channel expires (about 30 days): request a new one before.
  final DateTime expiration;

  static WnsChannel? fromMap(Object? map) {
    if (map is! Map) return null;
    final uri = map['uri'];
    final expiration = map['expiration'];
    if (uri is! String || uri.isEmpty || expiration is! int) return null;
    return WnsChannel(
      uri: uri,
      expiration: DateTime.fromMillisecondsSinceEpoch(expiration, isUtc: true),
    );
  }

  @override
  String toString() => 'WnsChannel($uri, expires $expiration)';
}

/// A raw push that isn't a notification: the app's own data.
class WnsRawData {
  const WnsRawData({
    required this.payload,
    this.json,
    this.launchedApp = false,
  });

  /// The push's body, as UTF-8 text.
  final String payload;

  /// [payload] as a JSON object, when it is one.
  final Map<String, dynamic>? json;

  /// Windows started the app to deliver it (packaged apps only).
  final bool launchedApp;
}

/// Receives the channel, and each new one.
typedef WnsChannelHandler = Future<void> Function(WnsChannel channel);

/// Receives the pushes that are data for the app.
typedef WnsRawDataHandler = Future<void> Function(WnsRawData data);
