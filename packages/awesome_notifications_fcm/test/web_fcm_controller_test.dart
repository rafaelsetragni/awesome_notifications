import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_fcm/awesome_notifications_fcm.dart';
import 'package:awesome_notifications_fcm/src/web/web_fcm_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFcmApi implements WebFcmApi {
  bool supported = true;
  @override
  String? permission = 'granted';
  String? nextToken = 'token-1';
  bool deleted = true;
  final List<String?> asked = [];
  void Function(Map<String, dynamic> message)? handler;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<String?> getToken(String? vapidKey) async {
    asked.add(vapidKey);
    return nextToken;
  }

  @override
  Future<bool> deleteToken() async => deleted;

  @override
  set onMessage(void Function(Map<String, dynamic> message)? handler) =>
      this.handler = handler;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeFcmApi api;
  late WebFcmController controller;
  late List<Map<String, dynamic>> created, shown;
  late List<String> tokens;
  late List<FcmSilentData> silent;
  late List<String> channels;

  setUp(() {
    api = FakeFcmApi();
    created = [];
    shown = [];
    tokens = [];
    silent = [];
    channels = ['basic', 'other'];
    controller = WebFcmController(
      api,
      create: (model) async {
        created.add(model);
        return true;
      },
      notifyShown: (model) async => shown.add(model),
      channelKeys: () => channels,
    );
  });

  Future<bool> initialize({String? vapidKey = 'vapid'}) =>
      controller.initialize(
        vapidKey: vapidKey,
        onToken: (token) async => tokens.add(token),
        onSilentData: (data) async => silent.add(data),
      );

  group('initialize', () {
    test('with the permission, the token reaches the handler', () async {
      expect(await initialize(), isTrue);
      expect(api.asked, ['vapid']);
      expect(tokens, ['token-1']);
      expect(api.handler, isNotNull);
    });

    test("without it, the token isn't asked (that would prompt)", () async {
      api.permission = 'default';
      expect(await initialize(), isTrue);
      expect(api.asked, isEmpty);
      expect(tokens, isEmpty);
    });

    test('no token, no handler call', () async {
      api.nextToken = null;
      expect(await initialize(), isTrue);
      api.nextToken = '';
      expect(await initialize(), isTrue);
      expect(tokens, isEmpty);
    });

    test('where Firebase Messaging can not run', () async {
      api.supported = false;
      expect(await initialize(), isFalse);
      expect(await controller.isFirebaseAvailable(), isFalse);
      expect(await controller.token(), '');
      expect(await controller.deleteToken(), isFalse);
      expect(api.asked, isEmpty);
    });
  });

  group('token', () {
    test('asked on demand, with the key given to initialize', () async {
      api.permission = 'default';
      await initialize(vapidKey: 'key');
      api.nextToken = 'token-2';
      expect(await controller.token(), 'token-2');
      expect(api.asked, ['key']);
      expect(tokens, ['token-2']);
      api.nextToken = null;
      expect(await controller.token(), '');
      expect(tokens, ['token-2']);
    });

    test('before initialize: answered, no handler', () async {
      expect(await controller.token(), 'token-1');
      expect(tokens, isEmpty);
      expect(await controller.isFirebaseAvailable(), isTrue);
    });

    test('deleted', () async {
      expect(await controller.deleteToken(), isTrue);
      api.deleted = false;
      expect(await controller.deleteToken(), isFalse);
    });
  });

  group('messages of the service worker', () {
    test('a push is shown through the core, on the first channel', () async {
      await initialize();
      await controller.onMessage({
        'awn': 'push',
        'model': {
          NOTIFICATION_CONTENT: {NOTIFICATION_ID: 1, NOTIFICATION_TITLE: 'T'},
        },
      });
      expect(created.single[NOTIFICATION_CONTENT], {
        NOTIFICATION_ID: 1,
        NOTIFICATION_TITLE: 'T',
        NOTIFICATION_CHANNEL_KEY: 'basic'
      });
    });

    test("a push's own channel is kept", () async {
      final model = {
        NOTIFICATION_CONTENT: {
          NOTIFICATION_ID: 1,
          NOTIFICATION_CHANNEL_KEY: 'other'
        },
      };
      await controller.onMessage({'awn': 'push', 'model': model});
      expect(created.single, model);
    });

    test('without channels or content, as it came', () async {
      channels = [];
      await controller.onMessage({
        'awn': 'push',
        'model': {
          NOTIFICATION_CONTENT: <String, dynamic>{NOTIFICATION_ID: 1}
        },
      });
      expect(
          (created.single[NOTIFICATION_CONTENT] as Map)
              .containsKey(NOTIFICATION_CHANNEL_KEY),
          isFalse);
      channels = ['basic'];
      await controller.onMessage({'awn': 'push', 'model': <String, dynamic>{}});
      expect(created.last[NOTIFICATION_CONTENT],
          {NOTIFICATION_CHANNEL_KEY: 'basic'});
    });

    test('a push the worker showed emits its events', () async {
      await controller.onMessage({
        'awn': 'pushShown',
        'model': {
          NOTIFICATION_CONTENT: {NOTIFICATION_ID: 2}
        },
      });
      expect(shown.single[NOTIFICATION_CONTENT], {NOTIFICATION_ID: 2});
      expect(created, isEmpty);
    });

    test('silent data reaches the handler', () async {
      await initialize();
      await controller.onMessage({
        'awn': 'silent',
        'data': {
          'order': '7',
          NOTIFICATION_ID: '3',
          NOTIFICATION_CREATED_SOURCE: 'Firebase',
          NOTIFICATION_CREATED_LIFECYCLE: 'Foreground',
        },
      });
      expect(silent.single.data, {'order': '7'});
      expect(silent.single.id, 3);
      expect(silent.single.createdSource, NotificationSource.Firebase);
      expect(silent.single.createdLifeCycle, NotificationLifeCycle.Foreground);
    });

    test("an error in the app's handler doesn't escape", () async {
      await controller.initialize(
        vapidKey: null,
        onToken: (_) async {},
        onSilentData: (_) async => throw StateError('app bug'),
      );
      await controller.onMessage({
        'awn': 'silent',
        'data': {'order': '1'},
      });
    });

    test('ignored: no handler, no model, no data, unknown types', () async {
      await controller.onMessage({
        'awn': 'silent',
        'data': {'x': '1'}
      });
      await initialize();
      for (final message in [
        {'awn': 'push'},
        {'awn': 'push', 'model': 'x'},
        {'awn': 'pushShown'},
        {'awn': 'silent'},
        {'awn': 'click', 'tag': 'awn.1'},
        <String, dynamic>{},
      ]) {
        await controller.onMessage(message);
      }
      expect([created, shown, silent], everyElement(isEmpty));
    });
  });

  group('the facade on the web', () {
    final fcm = AwesomeNotificationsFcm();
    const channel = MethodChannel('awesome_notifications_fcm');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      AwesomeNotificationsFcm.bridge = controller;
    });

    tearDown(() {
      AwesomeNotificationsFcm.bridge = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('goes through the bridge, never the channel', () async {
      expect(
          await fcm.initialize(
            onFcmTokenHandle: (token) async => tokens.add(token),
            onFcmSilentDataHandle: (data) async => silent.add(data),
            webVapidKey: 'web-key',
          ),
          isTrue);
      expect(AwesomeNotificationsFcm.isInitialized, isTrue);
      expect(api.asked, ['web-key']);
      expect(await fcm.isFirebaseAvailable, isTrue);
      expect(await fcm.requestFirebaseAppToken(), 'token-1');
      expect(await fcm.deleteToken(), isTrue);
      // Firebase's web SDK has no topics.
      expect(await fcm.subscribeToTopic('news'), isFalse);
      expect(await fcm.unsubscribeToTopic('news'), isFalse);
      expect(calls, isEmpty);
    });
  });
}
