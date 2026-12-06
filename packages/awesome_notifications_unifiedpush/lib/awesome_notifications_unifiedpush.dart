/// Android and Linux push notifications for awesome_notifications through
/// UnifiedPush.
///
/// The user's distributor (ntfy and others on Android; KUnifiedPush on KDE
/// Plasma, or any D-Bus distributor of the UnifiedPush spec, on Linux) keeps
/// the connection to a push server and hands this app its messages, encrypted
/// with Web Push (RFC 8291) for keys only this app has. A message whose content is an awesome_notifications
/// payload (a JSON object with `content`) is shown as a notification of the
/// core; any other reaches the app as [UnifiedPushMessage].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/idempotency_keys.dart';
import 'src/push_payload.dart';
import 'src/unifiedpush_models.dart';
import 'src/web_push_crypto.dart';

export 'src/unifiedpush_models.dart';

/// The UnifiedPush operations: the distributor, the endpoint and the pushes.
class AwesomeNotificationsUnifiedPush {
  static final AwesomeNotificationsUnifiedPush _instance =
      AwesomeNotificationsUnifiedPush.private(
    const MethodChannel(channelName),
    create: (model) =>
        AwesomeNotifications().createNotificationFromJsonData(model),
  );
  factory AwesomeNotificationsUnifiedPush() => _instance;

  @visibleForTesting
  AwesomeNotificationsUnifiedPush.private(this._channel,
      {required this.create, Random? random})
      : _random = random ?? Random.secure();

  static const channelName = 'awesome_notifications_unifiedpush';

  /// The bus-name prefix of every distributor.
  static const distributorPrefix = 'org.unifiedpush.Distributor.';

  final MethodChannel _channel;
  final Random _random;

  /// Shows a notification payload through the core.
  @visibleForTesting
  final Future<bool> Function(Map<String, dynamic> model) create;

  /// UnifiedPush's distributors exist on Android and Linux; elsewhere every
  /// call answers "unavailable".
  static bool get isPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.android);

  /// On Android the official connector keeps the keys, decrypts the messages
  /// and shows the notifications natively (also with the app terminated):
  /// Dart receives the endpoint, the data pushes and the unregistrations.
  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  UnifiedPushEndpointHandler? _onNewEndpoint;
  UnifiedPushMessageHandler? _onMessage;
  UnifiedPushUnregisteredHandler? _onUnregistered;
  String? _vapid;
  String? _description;

  Map<String, dynamic> _state = {};
  WebPushKeys? _keys;
  IdempotencyKeys _received = IdempotencyKeys();
  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// Starts receiving pushes, and the ones that arrived before (the app may
  /// have been started by the distributor for one). [vapid] is your server's
  /// VAPID public key (base64url, 87 characters), which some distributors
  /// require. Initialize `awesome_notifications` before.
  Future<bool> initialize({
    required UnifiedPushEndpointHandler onNewEndpoint,
    required UnifiedPushMessageHandler onMessage,
    UnifiedPushUnregisteredHandler? onUnregistered,
    String? vapid,
    String? description,
  }) async {
    if (!isPlatformSupported) return false;
    _onNewEndpoint = onNewEndpoint;
    _onMessage = onMessage;
    _onUnregistered = onUnregistered;
    _vapid = vapid;
    _description = description;
    _channel.setMethodCallHandler(handleMethod);
    if (_isAndroid) {
      // The answer is the endpoint and the distributor; the pushes kept while
      // Dart wasn't listening come next, as calls.
      final state = await _channel.invokeMapMethod<String, dynamic>('start', {
        'vapid': ?vapid,
        'description': ?description,
      });
      _state = {...?state};
      _initialized = state != null;
      return _initialized;
    }
    _state = await _readState();
    final recent = _state['recentKeys'];
    _received = IdempotencyKeys(recent is List ? recent : const []);
    _keys = WebPushKeys.fromMap(_state['keys']);
    if (_keys == null) {
      _keys = WebPushKeys.generate(_random);
      _state['keys'] = _keys!.toMap();
      await _writeState();
    }
    _initialized = await _channel.invokeMethod<bool>('start') ?? false;
    return _initialized;
  }

  /// The distributors installed: their bus names on Linux, their package
  /// names on Android.
  Future<List<String>> distributors() async {
    if (!isPlatformSupported) return const [];
    final names =
        await _channel.invokeListMethod<String>('distributors') ?? const [];
    if (_isAndroid) return names;
    return [
      for (final name in names)
        if (name.startsWith(distributorPrefix)) name,
    ];
  }

  /// The distributor this app is registered with.
  String? get distributor => _state['distributor'] as String?;

  /// The current endpoint (null before the first registration).
  UnifiedPushEndpoint? get endpoint {
    final url = _state['endpoint'];
    if (_isAndroid) {
      final p256dh = _state['p256dh'];
      final auth = _state['auth'];
      if (url is! String || p256dh is! String || auth is! String) return null;
      return UnifiedPushEndpoint(url: url, p256dh: p256dh, auth: auth);
    }
    final keys = _keys;
    if (url is! String || keys == null) return null;
    return UnifiedPushEndpoint(url: url, p256dh: keys.p256dh, auth: keys.auth);
  }

  /// Registers with [distributor] (one of [distributors]), or the one already
  /// chosen, else the user's default (Android) or the
  /// `UNIFIEDPUSH_DISTRIBUTOR` environment variable (Linux), else the only one
  /// installed. The endpoint then reaches `onNewEndpoint`. Call it at every
  /// start: the distributor answers the same endpoint.
  Future<UnifiedPushRegistration> register({String? distributor}) async {
    if (!isPlatformSupported || !_initialized) {
      return const UnifiedPushRegistration.failed(
          UnifiedPushFailure.internalError);
    }
    if (_isAndroid) return _registerOnAndroid(distributor);
    final installed = await distributors();
    var chosen = distributor ?? this.distributor;
    if (chosen == null || !installed.contains(chosen)) {
      final environment =
          await _channel.invokeMethod<String>('environmentDistributor');
      if (distributor == null &&
          environment != null &&
          installed.contains(environment)) {
        chosen = environment;
      } else if (distributor == null && installed.length == 1) {
        chosen = installed.single;
      } else if (distributor == null) {
        return UnifiedPushRegistration.failed(installed.isEmpty
            ? UnifiedPushFailure.noDistributor
            : UnifiedPushFailure.chooseDistributor);
      }
    }
    if (!chosen!.startsWith(distributorPrefix)) {
      return const UnifiedPushRegistration.failed(
          UnifiedPushFailure.noDistributor);
    }
    final token = (_state['token'] as String?) ?? _newToken();
    final answer = await _channel.invokeMapMethod<String, dynamic>('register', {
      'distributor': chosen,
      'token': token,
      if (_description != null) 'description': _description,
      if (_vapid != null) 'vapid': _vapid,
    });
    if (answer?['success'] != 'REGISTRATION_SUCCEEDED') {
      return UnifiedPushRegistration.failed(
          _failureOf(answer?['reason']), chosen);
    }
    if (_state['distributor'] != chosen || _state['token'] != token) {
      _state
        ..['distributor'] = chosen
        ..['token'] = token;
      await _writeState();
    }
    return UnifiedPushRegistration.succeeded(chosen);
  }

  /// Stops the pushes: the distributor forgets this app.
  Future<void> unregister() async {
    if (!isPlatformSupported) return;
    if (_isAndroid) {
      await _channel.invokeMethod('unregister');
      await _forgetRegistration();
      return;
    }
    final distributor = this.distributor;
    final token = _state['token'];
    if (distributor != null && token is String) {
      await _channel.invokeMethod('unregister', {
        'distributor': distributor,
        'token': token,
      });
    }
    await _forgetRegistration();
  }

  /// Lets the distributor start the app for a push when it isn't running:
  /// writes the D-Bus service file of the app (in the user's data folder),
  /// pointing to this executable. Packages (deb, Flatpak, Snap) usually ship
  /// it instead (see the README). True when the file is in place. On Android
  /// the distributor always starts the app for a push: true.
  Future<bool> enableAppActivation() async {
    if (!isPlatformSupported) return false;
    if (_isAndroid) return true;
    return await _channel.invokeMethod<bool>('enableAppActivation') ?? false;
  }

  /// Whether the distributor can start the app for a push when it isn't
  /// running: on Linux, the D-Bus knows a service of the app's id (written by
  /// [enableAppActivation] or shipped by a package). On Android: always true.
  Future<bool> isAppActivationEnabled() async {
    if (!isPlatformSupported) return false;
    if (_isAndroid) return true;
    return await _channel.invokeMethod<bool>('isAppActivationEnabled') ??
        false;
  }

  Future<UnifiedPushRegistration> _registerOnAndroid(
      String? distributor) async {
    final answer = await _channel.invokeMapMethod<String, dynamic>(
        'register', {'distributor': ?distributor});
    final chosen = answer?['distributor'] as String?;
    if (answer?['success'] != 'REGISTRATION_SUCCEEDED') {
      return UnifiedPushRegistration.failed(
          _failureOf(answer?['reason']), chosen);
    }
    _state['distributor'] = chosen;
    return UnifiedPushRegistration.succeeded(chosen!);
  }

  // MARK: - Calls of the distributor (through the native side)

  @visibleForTesting
  Future<Object?> handleMethod(MethodCall call) async {
    final arguments = call.arguments;
    if (arguments is! Map) return null;
    if (_isAndroid) return _handleAndroidEvent(call.method, arguments);
    // The spec: calls with another token are ignored.
    final token = arguments['token'];
    if (token is! String || token != _state['token']) return null;
    switch (call.method) {
      case 'newEndpoint':
        final url = arguments['endpoint'];
        final uri = url is String ? Uri.tryParse(url) : null;
        if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
          return null;
        }
        _state['endpoint'] = url;
        await _writeState();
        final handler = _onNewEndpoint;
        if (handler != null) await _guard(() => handler(endpoint!));
      case 'message':
        final bytes = arguments['message'];
        if (bytes is! Uint8List || bytes.isEmpty) return null;
        await _onEncryptedMessage(bytes, arguments['id'] as String?);
      case 'shown':
        // The push receiver showed it while the app was closed.
        final key = arguments['key'];
        if (key is! String || _received.isDuplicate(key)) return null;
        _state['recentKeys'] = _received.toList();
        await _writeState();
      case 'unregistered':
        await _forgetRegistration();
        final handler = _onUnregistered;
        if (handler != null) await _guard(handler);
    }
    return null;
  }

  /// The events of the Android service: already decrypted and deduplicated,
  /// and the notifications already shown.
  Future<Object?> _handleAndroidEvent(String method, Map arguments) async {
    switch (method) {
      case 'newEndpoint':
        final url = arguments['endpoint'];
        final p256dh = arguments['p256dh'];
        final auth = arguments['auth'];
        if (url is! String || p256dh is! String || auth is! String) return null;
        _state
          ..['endpoint'] = url
          ..['p256dh'] = p256dh
          ..['auth'] = auth;
        final handler = _onNewEndpoint;
        if (handler != null) await _guard(() => handler(endpoint!));
      case 'data':
        final bytes = arguments['message'];
        if (bytes is! Uint8List || bytes.isEmpty) return null;
        final handler = _onMessage;
        if (handler == null) return null;
        final payload =
            PushPayload.parse(utf8.decode(bytes, allowMalformed: true));
        await _guard(() => handler(UnifiedPushMessage(
            bytes: bytes, text: payload.text, json: payload.json)));
      case 'unregistered':
        await _forgetRegistration();
        final handler = _onUnregistered;
        if (handler != null) await _guard(handler);
    }
    return null;
  }

  Future<void> _onEncryptedMessage(Uint8List body, String? id) async {
    final keys = _keys;
    if (keys == null) return;
    final Uint8List plain;
    try {
      plain = keys.decrypt(body);
    } on FormatException catch (error) {
      debugPrint('Awesome Notifications UnifiedPush: a message could not be '
          'decrypted (${error.message}); it was ignored.');
      return;
    }
    final payload = PushPayload.parse(utf8.decode(plain, allowMalformed: true));
    // Idempotency: the payload's key, else the distributor's message id.
    if (_received.isDuplicate(IdempotencyKeys.keyOf(payload.json, id))) return;
    _state['recentKeys'] = _received.toList();
    await _writeState();
    if (payload.isNotification) {
      await _guard(() => create(payload.json!));
      return;
    }
    final handler = _onMessage;
    if (handler == null) return;
    await _guard(() => handler(UnifiedPushMessage(
          bytes: plain,
          text: payload.text,
          json: payload.json,
          id: id == null || id.isEmpty ? null : id,
        )));
  }

  static Future<void> _guard(Future<Object?> Function() work) async {
    try {
      await work();
    } catch (error) {
      debugPrint('Awesome Notifications UnifiedPush: $error');
    }
  }

  Future<void> _forgetRegistration() async {
    _state
      ..remove('distributor')
      ..remove('endpoint');
    if (_isAndroid) {
      _state
        ..remove('p256dh')
        ..remove('auth');
      return;
    }
    await _writeState();
  }

  static UnifiedPushFailure _failureOf(Object? reason) => switch (reason) {
        'NETWORK' => UnifiedPushFailure.network,
        'ACTION_REQUIRED' => UnifiedPushFailure.actionRequired,
        'VAPID_REQUIRED' => UnifiedPushFailure.vapidRequired,
        'UNAUTHORIZED' => UnifiedPushFailure.unauthorized,
        'NO_DISTRIBUTOR' => UnifiedPushFailure.noDistributor,
        'CHOOSE_DISTRIBUTOR' => UnifiedPushFailure.chooseDistributor,
        _ => UnifiedPushFailure.internalError,
      };

  /// A UUIDv4, as the spec suggests for the token.
  String _newToken() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<Map<String, dynamic>> _readState() async {
    final text = await _channel.invokeMethod<String>('readState');
    if (text == null || text.isEmpty) return {};
    try {
      final decoded = jsonDecode(text);
      return decoded is Map ? decoded.cast<String, dynamic>() : {};
    } on FormatException {
      return {};
    }
  }

  Future<void> _writeState() =>
      _channel.invokeMethod('writeState', jsonEncode(_state));
}
