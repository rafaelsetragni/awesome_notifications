/// Windows push notifications for awesome_notifications, through the Windows
/// Push Notification Services (WNS) of the Windows App SDK.
///
/// A push whose body is an awesome_notifications payload (a JSON object with
/// `content`) is shown as a notification of the core, with every add-on and
/// the four events; any other push reaches the app as [WnsRawData].
library;

import 'dart:async';
import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/idempotency_keys.dart';
import 'src/push_payload.dart';
import 'src/wns_models.dart';

export 'src/wns_models.dart';

/// The WNS operations: the channel and the pushes.
class AwesomeNotificationsWns {
  static final AwesomeNotificationsWns _instance =
      AwesomeNotificationsWns.private(
    const MethodChannel(channelName),
    create: (model) =>
        AwesomeNotifications().createNotificationFromJsonData(model),
  );
  factory AwesomeNotificationsWns() => _instance;

  @visibleForTesting
  AwesomeNotificationsWns.private(this._channel, {required this.create});

  static const channelName = 'awesome_notifications_wns';

  final MethodChannel _channel;

  /// Shows a notification payload through the core.
  @visibleForTesting
  final Future<bool> Function(Map<String, dynamic> model) create;

  /// WNS exists only on Windows; elsewhere every call answers "unavailable".
  static bool get isPlatformSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static final RegExp _guid = RegExp(
    r'^\{?[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}?$',
  );

  WnsChannelHandler? _onChannel;
  WnsRawDataHandler? _onRawData;
  IdempotencyKeys? _received;
  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// Starts receiving pushes. [azureAppId] is the Application (client) ID of
  /// your app registration in Microsoft Entra ID (Azure). [onChannel]
  /// receives the channel, requested right after; [onRawData] the pushes that
  /// are data for the app. Initialize `awesome_notifications` before.
  ///
  /// False where WNS isn't available: not Windows, a Windows without the
  /// Windows App Runtime, or a push service that can't start.
  Future<bool> initialize({
    required String azureAppId,
    required WnsChannelHandler onChannel,
    required WnsRawDataHandler onRawData,
    bool debug = false,
  }) async {
    if (!isPlatformSupported) return false;
    if (!_guid.hasMatch(azureAppId)) {
      throw ArgumentError.value(
        azureAppId,
        'azureAppId',
        'must be the GUID of your Azure app',
      );
    }
    _onChannel = onChannel;
    _onRawData = onRawData;
    _received = IdempotencyKeys(await _readKeys());
    _channel.setMethodCallHandler(handleMethod);
    _initialized = await _channel.invokeMethod<bool>('initialize', {
          'azureAppId': azureAppId,
          'debug': debug,
        }) ??
        false;
    if (_initialized) unawaited(requestChannel());
    return _initialized;
  }

  /// Requests the channel (Windows answers the current one while it is
  /// valid); null when it can't be created. [onChannel] receives it too.
  Future<WnsChannel?> requestChannel() async {
    if (!isPlatformSupported || !_initialized) return null;
    final WnsChannel? channel;
    try {
      channel = WnsChannel.fromMap(
        await _channel.invokeMethod<Object?>('requestChannel'),
      );
    } on PlatformException catch (error) {
      debugPrint('Awesome Notifications WNS: no channel: ${error.message}');
      return null;
    }
    final handler = _onChannel;
    if (channel != null && handler != null) await handler(channel);
    return channel;
  }

  /// Whether WNS can run here (Windows with the Windows App Runtime).
  Future<bool> get isAvailable async =>
      isPlatformSupported &&
      (await _channel.invokeMethod<bool>('isAvailable') ?? false);

  /// The calls of the native side: the pushes.
  @visibleForTesting
  Future<Object?> handleMethod(MethodCall call) async {
    if (call.method != 'pushReceived') return null;
    final arguments = call.arguments;
    if (arguments is! Map || arguments['payload'] is! String) return null;
    final payload = PushPayload.parse(arguments['payload'] as String);
    // Idempotency: WNS gives the app no message id, so the payload's key.
    final received = _received ??= IdempotencyKeys(await _readKeys());
    if (received.isDuplicate(IdempotencyKeys.keyOf(payload.json))) return null;
    await _channel.invokeMethod(
        'writeState', jsonEncode({'recentKeys': received.toList()}));
    if (payload.isNotification) {
      try {
        await create(payload.json!);
      } catch (error) {
        debugPrint(
          'Awesome Notifications WNS: the push is not a valid '
          'notification: $error',
        );
      }
      return null;
    }
    final handler = _onRawData;
    if (handler == null) return null;
    try {
      await handler(
        WnsRawData(
          payload: payload.text,
          json: payload.json,
          launchedApp: arguments['launched'] == true,
        ),
      );
    } catch (error) {
      debugPrint(
        'Awesome Notifications WNS: an error occurred in your raw '
        'data handler:\n$error',
      );
    }
    return null;
  }

  Future<List<Object?>> _readKeys() async {
    final text = await _channel.invokeMethod<String>('readState');
    if (text == null || text.isEmpty) return const [];
    try {
      final state = jsonDecode(text);
      final keys = state is Map ? state['recentKeys'] : null;
      return keys is List ? keys : const [];
    } on FormatException {
      return const [];
    }
  }
}
