import 'package:awesome_notifications_wns/awesome_notifications_wns.dart';
import 'package:awesome_notifications_wns/src/push_payload.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AwesomeNotificationsWns.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const appId = '1b2c3d4e-0000-4a5b-8c9d-0123456789ab';

  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;
  late List<Map<String, dynamic>> created;
  late List<WnsChannel> channels;
  late List<WnsRawData> raw;
  late AwesomeNotificationsWns wns;
  late String? stored;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    calls = [];
    created = [];
    channels = [];
    raw = [];
    stored = null;
    answer = (call) => switch (call.method) {
          'initialize' => true,
          'requestChannel' => {
              'uri': 'https://wns.example/ch',
              'expiration': 86400000
            },
          'isAvailable' => true,
          _ => null,
        };
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'readState') return stored;
      if (call.method == 'writeState') {
        stored = call.arguments as String;
        return true;
      }
      calls.add(call);
      return answer(call);
    });
    wns = AwesomeNotificationsWns.private(channel, create: (model) async {
      created.add(model);
      return true;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<bool> initialize() => wns.initialize(
        azureAppId: appId,
        onChannel: (c) async => channels.add(c),
        onRawData: (d) async => raw.add(d),
      );

  group('initialize', () {
    test('starts the push service, then the channel reaches the handler',
        () async {
      expect(await initialize(), isTrue);
      expect(wns.isInitialized, isTrue);
      await pumpEventQueue();
      expect(calls.map((c) => c.method), ['initialize', 'requestChannel']);
      expect(calls.first.arguments, {'azureAppId': appId, 'debug': false});
      expect(channels.single.uri, 'https://wns.example/ch');
      expect(channels.single.expiration, DateTime.utc(1970, 1, 2));
    });

    test('accepts the GUID in braces', () async {
      expect(
          await wns.initialize(
              azureAppId: '{$appId}',
              onChannel: (_) async {},
              onRawData: (_) async {}),
          isTrue);
    });

    test('a value that is not a GUID is refused', () {
      expect(
          () => wns.initialize(
              azureAppId: 'my-app',
              onChannel: (_) async {},
              onRawData: (_) async {}),
          throwsArgumentError);
    });

    test('false when the native side can not start', () async {
      answer = (call) => call.method == 'initialize' ? false : null;
      expect(await initialize(), isFalse);
      await pumpEventQueue();
      expect(calls.map((c) => c.method), ['initialize']);
      expect(await wns.requestChannel(), isNull);
      answer = (call) => null;
      expect(await initialize(), isFalse);
    });
  });

  group('channel', () {
    test('requested again: the handler receives it too', () async {
      await initialize();
      await pumpEventQueue();
      final again = await wns.requestChannel();
      expect(again!.uri, 'https://wns.example/ch');
      expect(channels, hasLength(2));
      expect(again.toString(), contains('https://wns.example/ch'));
    });

    test('a failure answers null', () async {
      await initialize();
      await pumpEventQueue();
      answer = (call) =>
          throw PlatformException(code: 'CHANNEL_FAILED', message: 'offline');
      expect(await wns.requestChannel(), isNull);
      answer = (call) => {'uri': '', 'expiration': 1};
      expect(await wns.requestChannel(), isNull);
      answer = (call) => 'not a map';
      expect(await wns.requestChannel(), isNull);
      answer = (call) => {'uri': 'u', 'expiration': 'x'};
      expect(await wns.requestChannel(), isNull);
      expect(channels, hasLength(1));
    });

    test('isAvailable asks the native side', () async {
      expect(await wns.isAvailable, isTrue);
      answer = (call) => null;
      expect(await wns.isAvailable, isFalse);
    });
  });

  group('pushes', () {
    Future<void> push(Object? arguments) =>
        wns.handleMethod(MethodCall('pushReceived', arguments));

    test('an awesome payload is shown through the core', () async {
      await initialize();
      await push({
        'payload': '{"content":{"id":1,"channelKey":"basic","title":"Hi"},'
            '"actionButtons":[{"key":"OK","label":"Ok"}]}',
        'launched': false,
      });
      expect(created.single['content'],
          {'id': 1, 'channelKey': 'basic', 'title': 'Hi'});
      expect(raw, isEmpty);
    });

    test('anything else is raw data for the app', () async {
      await initialize();
      await push({'payload': '{"order":7}', 'launched': true});
      await push({'payload': 'plain text'});
      await push({'payload': '{"content":{"id":1},"isSilentData":true}'});
      await push({'payload': '{"content":{"id":1},"isSilentData":"true"}'});
      expect(created, isEmpty);
      expect(raw.map((d) => d.payload).toList(), [
        '{"order":7}',
        'plain text',
        '{"content":{"id":1},"isSilentData":true}',
        '{"content":{"id":1},"isSilentData":"true"}',
      ]);
      expect(raw.first.json, {'order': 7});
      expect(raw.first.launchedApp, isTrue);
      expect(raw[1].json, isNull);
      expect(raw[1].launchedApp, isFalse);
    });

    test("errors in the core or the app's handler don't escape", () async {
      wns = AwesomeNotificationsWns.private(channel,
          create: (_) async =>
              throw PlatformException(code: 'INVALID_ARGUMENTS'));
      await wns.initialize(
          azureAppId: appId,
          onChannel: (_) async {},
          onRawData: (_) async => throw StateError('app bug'));
      await push({'payload': '{"content":{"id":1}}'});
      await push({'payload': 'data'});
    });

    test('ignored: other methods, bad arguments, no handler', () async {
      expect(await wns.handleMethod(const MethodCall('other')), isNull);
      await push(null);
      await push({'payload': 3});
      await push({'payload': 'no handler yet'});
      expect([created, raw], everyElement(isEmpty));
    });

    test('PushPayload reads JSON objects only', () {
      expect(PushPayload.parse('[1]').json, isNull);
      expect(PushPayload.parse('{"a":1}').isNotification, isFalse);
      expect(PushPayload.parse('{"content":"{}"}').isNotification, isTrue);
    });
  });

  group('other platforms', () {
    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.linux,
    ]) {
      test('${platform.name}: answers "unavailable" without the channel',
          () async {
        debugDefaultTargetPlatformOverride = platform;
        expect(AwesomeNotificationsWns.isPlatformSupported, isFalse);
        expect(await initialize(), isFalse);
        expect(await wns.requestChannel(), isNull);
        expect(await wns.isAvailable, isFalse);
        expect(calls, isEmpty);
      });
    }

    test("the default shows through the core's channel", () async {
      const core = MethodChannel('awesome_notifications');
      final sent = <MethodCall>[];
      messenger.setMockMethodCallHandler(core, (call) async {
        sent.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(core, null));
      expect(
          await AwesomeNotificationsWns().create({
            'content': {'id': 3, 'channelKey': 'basic', 'title': 'T'},
          }),
          isTrue);
      expect(sent.single.method, 'createNewNotification');
    });

    test('the singleton', () {
      expect(AwesomeNotificationsWns(), same(AwesomeNotificationsWns()));
      expect(AwesomeNotificationsWns.isPlatformSupported, isTrue);
    });
  });

  group('idempotency', () {
    Future<void> push(String payload) =>
        wns.handleMethod(MethodCall('pushReceived', {'payload': payload}));

    test('a repeated key creates nothing and tells nothing again', () async {
      await initialize();
      const notification =
          '{"idempotencyKey":"order-7","content":{"id":7,"channelKey":"basic","title":"Shipped"}}';
      await push(notification);
      await push(notification);
      await push('{"idempotencyKey":"sync-1","order":1}');
      await push('{"idempotencyKey":"sync-1","order":1}');
      expect(created, hasLength(1));
      expect(raw.map((d) => d.payload).toList(),
          ['{"idempotencyKey":"sync-1","order":1}']);
    });

    test('kept across restarts, by the native side', () async {
      await initialize();
      await push('{"idempotencyKey":"k1","order":1}');
      expect(stored, '{"recentKeys":["k1"]}');
      final restarted =
          AwesomeNotificationsWns.private(channel, create: (model) async {
        created.add(model);
        return true;
      });
      await restarted.initialize(
          azureAppId: appId,
          onChannel: (_) async {},
          onRawData: (d) async => raw.add(d));
      await restarted.handleMethod(const MethodCall(
          'pushReceived', {'payload': '{"idempotencyKey":"k1","order":1}'}));
      expect(raw, hasLength(1));
    });

    test('without a key every push counts; a broken store starts over',
        () async {
      stored = 'not json';
      await initialize();
      await push('{"order":1}');
      await push('{"order":1}');
      expect(raw, hasLength(2));
      stored = '{"recentKeys":"not a list"}';
      final other =
          AwesomeNotificationsWns.private(channel, create: (_) async => true);
      // A push before initialize reads the store itself.
      await other.handleMethod(const MethodCall(
          'pushReceived', {'payload': '{"idempotencyKey":"x"}'}));
      expect(stored, '{"recentKeys":["x"]}');
    });
  });
}
