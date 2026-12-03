/// Linux push notifications for awesome_notifications through UnifiedPush.
///
/// The user's distributor (KUnifiedPush on KDE Plasma, or any D-Bus
/// distributor of the UnifiedPush spec) keeps the connection to a push server
/// and hands this app its messages, encrypted with Web Push (RFC 8291) for
/// keys only this app has. A message whose content is an awesome_notifications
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

  /// UnifiedPush's D-Bus distributors exist on Linux; elsewhere every call
  /// answers "unavailable".
  static bool get isPlatformSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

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

  /// The distributors installed (their bus names).
  Future<List<String>> distributors() async {
    if (!isPlatformSupported) return const [];
    final names =
        await _channel.invokeListMethod<String>('distributors') ?? const [];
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
    final keys = _keys;
    if (url is! String || keys == null) return null;
    return UnifiedPushEndpoint(url: url, p256dh: keys.p256dh, auth: keys.auth);
  }

  /// Registers with [distributor] (a bus name from [distributors]), or the one
  /// already chosen, the `UNIFIEDPUSH_DISTRIBUTOR` environment variable, or
  /// the only one installed. The endpoint then reaches `onNewEndpoint`. Call
  /// it at every start: the distributor answers the same endpoint.
  Future<UnifiedPushRegistration> register({String? distributor}) async {
    if (!isPlatformSupported || !_initialized) {
      return const UnifiedPushRegistration.failed(
          UnifiedPushFailure.internalError);
    }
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
  /// it instead (see the README). True when the file is in place.
  Future<bool> enableAppActivation() async =>
      isPlatformSupported &&
      (await _channel.invokeMethod<bool>('enableAppActivation') ?? false);

  // MARK: - Calls of the distributor (through the native side)

  @visibleForTesting
  Future<Object?> handleMethod(MethodCall call) async {
    final arguments = call.arguments;
    if (arguments is! Map) return null;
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
    await _writeState();
  }

  static UnifiedPushFailure _failureOf(Object? reason) => switch (reason) {
        'NETWORK' => UnifiedPushFailure.network,
        'ACTION_REQUIRED' => UnifiedPushFailure.actionRequired,
        'VAPID_REQUIRED' => UnifiedPushFailure.vapidRequired,
        'UNAUTHORIZED' => UnifiedPushFailure.unauthorized,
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
