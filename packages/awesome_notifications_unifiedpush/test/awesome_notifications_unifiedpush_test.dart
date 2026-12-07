import 'dart:convert';
import 'dart:math';

import 'package:awesome_notifications_unifiedpush/awesome_notifications_unifiedpush.dart';
import 'package:awesome_notifications_unifiedpush/src/web_push_crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'web_push_crypto_test.dart' show encryptFor;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AwesomeNotificationsUnifiedPush.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const kde = 'org.unifiedpush.Distributor.kde';
  const ntfy = 'org.unifiedpush.Distributor.ntfy';

  late List<MethodCall> calls;
  late String? stored;
  late List<String> installed;
  late String? environment;
  late Map<String, dynamic>? registerAnswer;
  late bool started;
  late List<Map<String, dynamic>> created;
  late List<UnifiedPushEndpoint> endpoints;
  late List<UnifiedPushMessage> messages;
  late int unregistered;
  late bool activation;
  late AwesomeNotificationsUnifiedPush push;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    calls = [];
    stored = null;
    installed = [kde];
    environment = null;
    registerAnswer = {'success': 'REGISTRATION_SUCCEEDED'};
    started = true;
    created = [];
    endpoints = [];
    messages = [];
    unregistered = 0;
    activation = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'readState':
          return stored;
        case 'writeState':
          stored = call.arguments as String;
          return true;
        case 'start':
          return started;
        case 'distributors':
          return [...installed, 'org.freedesktop.Other'];
        case 'environmentDistributor':
          return environment;
        case 'register':
          return registerAnswer;
        case 'enableAppActivation':
          activation = true;
          return true;
        case 'isAppActivationEnabled':
          return activation;
      }
      return null;
    });
    push =
        AwesomeNotificationsUnifiedPush.private(channel, create: (model) async {
      created.add(model);
      return true;
    }, random: Random(42));
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<bool> initialize({String? vapid, String? description}) =>
      push.initialize(
        onNewEndpoint: (e) async => endpoints.add(e),
        onMessage: (m) async => messages.add(m),
        onUnregistered: () async => unregistered++,
        vapid: vapid,
        description: description,
      );

  Map<String, dynamic> state() => jsonDecode(stored!) as Map<String, dynamic>;

  Future<void> fromDistributor(String method, Map<String, Object?> arguments) =>
      push.handleMethod(MethodCall(method, arguments));

  group('initialize', () {
    test('creates the Web Push keys once and starts the connector', () async {
      expect(await initialize(), isTrue);
      expect(push.isInitialized, isTrue);
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      expect(keys.publicKey, hasLength(65));
      expect(calls.map((c) => c.method), ['readState', 'writeState', 'start']);

      final again = AwesomeNotificationsUnifiedPush.private(channel,
          create: (_) async => true);
      calls.clear();
      expect(
          await again.initialize(
              onNewEndpoint: (_) async {}, onMessage: (_) async {}),
          isTrue);
      expect(calls.map((c) => c.method), ['readState', 'start']);
    });

    test('a broken state starts over', () async {
      stored = 'not json';
      await initialize();
      expect(state()['keys'], isNotNull);
      stored = '[1]';
      await initialize();
      expect(state()['keys'], isNotNull);
    });

    test('false when the connector can not start', () async {
      started = false;
      expect(await initialize(), isFalse);
      expect((await push.register()).failure, UnifiedPushFailure.internalError);
    });
  });

  group('register', () {
    test('the only distributor, with a UUIDv4 token, vapid and description',
        () async {
      await initialize(vapid: 'BVAPID', description: 'Chat');
      final result = await push.register();
      expect(result.succeeded, isTrue);
      expect(result.distributor, kde);
      final call = calls.lastWhere((c) => c.method == 'register');
      final token = (call.arguments as Map)['token'] as String;
      expect(
          token,
          matches(RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(call.arguments, {
        'distributor': kde,
        'token': token,
        'description': 'Chat',
        'vapid': 'BVAPID'
      });
      expect(push.distributor, kde);
      expect(state()['token'], token);

      // Later starts: the same distributor and token.
      calls.clear();
      expect((await push.register()).succeeded, isTrue);
      expect(
          (calls.lastWhere((c) => c.method == 'register').arguments
              as Map)['token'],
          token);
      expect(calls.where((c) => c.method == 'writeState'), isEmpty);
    });

    test('several: the environment variable, or the app asks the user',
        () async {
      installed = [kde, ntfy];
      await initialize();
      expect((await push.register()).failure,
          UnifiedPushFailure.chooseDistributor);
      environment = ntfy;
      expect((await push.register()).distributor, ntfy);
      expect(await push.distributors(), [kde, ntfy]);
      expect((await push.register(distributor: kde)).distributor, kde);
    });

    test('none installed', () async {
      installed = [];
      await initialize();
      expect((await push.register()).failure, UnifiedPushFailure.noDistributor);
      expect((await push.register(distributor: 'com.example.Bus')).failure,
          UnifiedPushFailure.noDistributor);
    });

    test('the reasons of a refusal', () async {
      await initialize();
      for (final (reason, failure) in [
        ('NETWORK', UnifiedPushFailure.network),
        ('ACTION_REQUIRED', UnifiedPushFailure.actionRequired),
        ('VAPID_REQUIRED', UnifiedPushFailure.vapidRequired),
        ('UNAUTHORIZED', UnifiedPushFailure.unauthorized),
        ('INTERNAL_ERROR', UnifiedPushFailure.internalError),
        (null, UnifiedPushFailure.internalError),
      ]) {
        registerAnswer = {'success': 'REGISTRATION_FAILED', 'reason': reason};
        final result = await push.register();
        expect(result.failure, failure, reason: reason);
        expect(result.distributor, kde);
        expect(result.succeeded, isFalse);
      }
      registerAnswer = null;
      expect((await push.register()).failure, UnifiedPushFailure.internalError);
      expect(push.distributor, isNull);
    });
  });

  group('the distributor calls', () {
    late String token;

    setUp(() async {
      await initialize();
      await push.register();
      token = state()['token'] as String;
    });

    test('a new endpoint is kept and reaches the handler, with the keys',
        () async {
      await fromDistributor('newEndpoint',
          {'token': token, 'endpoint': 'https://push.example/abc'});
      final endpoint = endpoints.single;
      expect(endpoint.url, 'https://push.example/abc');
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      expect(endpoint.p256dh, keys.p256dh);
      expect(endpoint.auth, keys.auth);
      expect(endpoint.toSubscription(), {
        'endpoint': 'https://push.example/abc',
        'keys': {'p256dh': keys.p256dh, 'auth': keys.auth},
      });
      expect(push.endpoint!.url, 'https://push.example/abc');
      expect(endpoint.toString(), contains('push.example'));
    });

    test('ignored: another token, not a URL, no arguments, unknown calls',
        () async {
      await fromDistributor(
          'newEndpoint', {'token': 'other', 'endpoint': 'https://x/y'});
      await fromDistributor(
          'newEndpoint', {'token': token, 'endpoint': 'not a url'});
      await fromDistributor('newEndpoint', {'token': token, 'endpoint': 3});
      await fromDistributor('somethingElse', {'token': token});
      expect(await push.handleMethod(const MethodCall('newEndpoint', 'x')),
          isNull);
      expect(endpoints, isEmpty);
      expect(push.endpoint, isNull);
    });

    test('an encrypted notification is shown through the core', () async {
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      final body = encryptFor(
          keys,
          utf8.encode(
              '{"content":{"id":5,"channelKey":"basic","title":"Olá"}}'));
      await fromDistributor(
          'message', {'token': token, 'message': body, 'id': 'm1'});
      expect(created.single['content'],
          {'id': 5, 'channelKey': 'basic', 'title': 'Olá'});
      expect(messages, isEmpty);
    });

    test('other content is data for the app', () async {
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      await fromDistributor('message', {
        'token': token,
        'message': encryptFor(keys, utf8.encode('{"order":1}')),
        'id': 'm2'
      });
      await fromDistributor('message', {
        'token': token,
        'message': encryptFor(keys, utf8.encode('hello')),
        'id': ''
      });
      expect(messages.map((m) => m.text).toList(), ['{"order":1}', 'hello']);
      expect(messages.first.json, {'order': 1});
      expect(messages.first.id, 'm2');
      expect(messages.last.id, isNull);
      expect(messages.last.bytes, utf8.encode('hello'));
    });

    test('ignored: not decryptable, empty, not bytes', () async {
      final stranger = WebPushKeys.generate(Random(9));
      await fromDistributor('message',
          {'token': token, 'message': encryptFor(stranger, utf8.encode('x'))});
      await fromDistributor(
          'message', {'token': token, 'message': Uint8List(0)});
      await fromDistributor('message', {'token': token, 'message': 'text'});
      expect([created, messages], everyElement(isEmpty));
    });

    test('a push shown while the app was closed is not shown again',
        () async {
      await fromDistributor('shown', {'token': token, 'key': 'order-9'});
      await fromDistributor('shown', {'token': 'other', 'key': 'order-10'});
      expect(state()['recentKeys'], ['order-9']);
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      await fromDistributor('message', {
        'token': token,
        'message': encryptFor(
            keys,
            utf8.encode('{"idempotencyKey":"order-9",'
                '"content":{"id":9,"channelKey":"basic","title":"Late"}}'))
      });
      expect([created, messages], everyElement(isEmpty));
    });

    test("errors of the core or the app's handler don't escape", () async {
      final failing = AwesomeNotificationsUnifiedPush.private(channel,
          create: (_) async =>
              throw PlatformException(code: 'INVALID_ARGUMENTS'));
      await failing.initialize(
          onNewEndpoint: (_) async => throw StateError('app'),
          onMessage: (_) async => throw StateError('app'));
      await failing.register();
      final t = state()['token'] as String;
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      await failing.handleMethod(
          MethodCall('newEndpoint', {'token': t, 'endpoint': 'https://a/b'}));
      await failing.handleMethod(MethodCall('message', {
        'token': t,
        'message': encryptFor(keys, utf8.encode('{"content":{}}'))
      }));
      await failing.handleMethod(MethodCall('message',
          {'token': t, 'message': encryptFor(keys, utf8.encode('x'))}));
      await failing.handleMethod(MethodCall('unregistered', {'token': t}));
    });

    test(
        'idempotency: a repeated message creates nothing and tells nothing again',
        () async {
      final keys = WebPushKeys.fromMap(state()['keys'])!;
      final shipped = utf8.encode(
          '{"idempotencyKey":"order-7","content":{"id":7,"channelKey":"basic","title":"Shipped"}}');
      // The same event, encrypted twice (another salt each time is the rule).
      await fromDistributor(
          'message', {'token': token, 'message': encryptFor(keys, shipped)});
      await fromDistributor('message', {
        'token': token,
        'message': encryptFor(keys, shipped, random: Random(5))
      });
      expect(created, hasLength(1));

      // Without the payload's key, the distributor's message id.
      final data = encryptFor(keys, utf8.encode('{"order":1}'));
      await fromDistributor(
          'message', {'token': token, 'message': data, 'id': 'd-1'});
      await fromDistributor(
          'message', {'token': token, 'message': data, 'id': 'd-1'});
      // No key at all: every message counts.
      await fromDistributor('message', {'token': token, 'message': data});
      await fromDistributor('message', {'token': token, 'message': data});
      expect(messages, hasLength(3));
      expect(state()['recentKeys'], ['order-7', 'd-1']);

      // Kept across restarts.
      final restarted = AwesomeNotificationsUnifiedPush.private(channel,
          create: (model) async {
        created.add(model);
        return true;
      });
      await restarted.initialize(
          onNewEndpoint: (_) async {}, onMessage: (_) async {});
      await restarted.handleMethod(MethodCall('message', {
        'token': token,
        'message': encryptFor(keys, shipped, random: Random(6))
      }));
      expect(created, hasLength(1));
    });

    test('unregistered: the registration is forgotten', () async {
      await fromDistributor('newEndpoint',
          {'token': token, 'endpoint': 'https://push.example/abc'});
      await fromDistributor('unregistered', {'token': token});
      expect(unregistered, 1);
      expect(push.distributor, isNull);
      expect(push.endpoint, isNull);
      expect(state()['token'], token, reason: 'the token is reused');
    });

    test('unregister asks the distributor and forgets', () async {
      await push.unregister();
      expect(calls.last.method, 'writeState');
      final call = calls.lastWhere((c) => c.method == 'unregister');
      expect(call.arguments, {'distributor': kde, 'token': token});
      expect(push.distributor, isNull);
      calls.clear();
      await push.unregister();
      expect(calls.where((c) => c.method == 'unregister'), isEmpty);
    });

    test('the app activation file', () async {
      expect(await push.isAppActivationEnabled(), isFalse);
      expect(await push.enableAppActivation(), isTrue);
      expect(await push.isAppActivationEnabled(), isTrue);
    });
  });

  group('without handlers', () {
    test('messages and endpoints are kept quietly', () async {
      final bare = AwesomeNotificationsUnifiedPush.private(channel,
          create: (_) async => true);
      // Not initialized: no token, everything ignored.
      await bare.handleMethod(
          const MethodCall('message', {'token': 'x', 'message': 'y'}));
      expect(bare.endpoint, isNull);
    });
  });

  group('android', () {
    const ntfyApp = 'io.heckel.ntfy';
    late Map<String, dynamic>? startAnswer;
    late Map<String, dynamic>? androidRegisterAnswer;

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      startAnswer = {
        'distributor': ntfyApp,
        'endpoint': 'https://ntfy.sh/upAbc',
        'p256dh': 'BKey',
        'auth': 'secret',
      };
      androidRegisterAnswer = {
        'success': 'REGISTRATION_SUCCEEDED',
        'distributor': ntfyApp,
      };
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'start':
            return startAnswer;
          case 'distributors':
            return [ntfyApp, 'org.example.other'];
          case 'register':
            return androidRegisterAnswer;
        }
        return null;
      });
    });

    test('initialize sends the options and reads the native state', () async {
      expect(AwesomeNotificationsUnifiedPush.isPlatformSupported, isTrue);
      expect(await initialize(vapid: 'V', description: 'My app'), isTrue);
      expect(calls.single.method, 'start');
      expect(calls.single.arguments, {'vapid': 'V', 'description': 'My app'});
      expect(push.distributor, ntfyApp);
      expect(push.endpoint!.toSubscription(), {
        'endpoint': 'https://ntfy.sh/upAbc',
        'keys': {'p256dh': 'BKey', 'auth': 'secret'},
      });
      expect(await push.enableAppActivation(), isTrue);
      expect(await push.isAppActivationEnabled(), isTrue);
    });

    test('initialize without options, and without an endpoint yet', () async {
      startAnswer = {'distributor': null};
      expect(await initialize(), isTrue);
      expect(calls.single.arguments, isEmpty);
      expect(push.endpoint, isNull);
      expect(push.distributor, isNull);
    });

    test('false when the native side does not answer', () async {
      startAnswer = null;
      expect(await initialize(), isFalse);
      expect(push.isInitialized, isFalse);
    });

    test('the distributors are package names', () async {
      expect(await push.distributors(), [ntfyApp, 'org.example.other']);
    });

    test('register: the native side chooses and answers', () async {
      await initialize();
      final registration = await push.register(distributor: ntfyApp);
      expect(registration.succeeded, isTrue);
      expect(registration.distributor, ntfyApp);
      expect(calls.last.arguments, {'distributor': ntfyApp});
      expect(push.distributor, ntfyApp);
    });

    test('register: the reasons of a refusal', () async {
      await initialize();
      for (final (reason, failure) in [
        ('NO_DISTRIBUTOR', UnifiedPushFailure.noDistributor),
        ('CHOOSE_DISTRIBUTOR', UnifiedPushFailure.chooseDistributor),
        ('NETWORK', UnifiedPushFailure.network),
        ('ACTION_REQUIRED', UnifiedPushFailure.actionRequired),
        ('VAPID_REQUIRED', UnifiedPushFailure.vapidRequired),
        ('INTERNAL_ERROR', UnifiedPushFailure.internalError),
      ]) {
        androidRegisterAnswer = {
          'success': 'REGISTRATION_FAILED',
          'reason': reason,
          'distributor': reason == 'NO_DISTRIBUTOR' ? null : ntfyApp,
        };
        final registration = await push.register();
        expect(registration.failure, failure);
        expect(calls.last.arguments, isEmpty);
      }
      androidRegisterAnswer = null;
      expect((await push.register()).failure, UnifiedPushFailure.internalError);
    });

    test('a new endpoint reaches the handler', () async {
      startAnswer = {};
      await initialize();
      await fromDistributor('newEndpoint', {
        'endpoint': 'https://ntfy.sh/upNew',
        'p256dh': 'BNew',
        'auth': 'newSecret',
      });
      expect(endpoints.single.url, 'https://ntfy.sh/upNew');
      expect(endpoints.single.p256dh, 'BNew');
      expect(push.endpoint!.auth, 'newSecret');
      // Incomplete: ignored.
      await fromDistributor('newEndpoint', {'endpoint': 'https://x'});
      expect(endpoints, hasLength(1));
    });

    test('data pushes reach the handler as they are', () async {
      await initialize();
      final json = utf8.encode('{"order":7}');
      await fromDistributor('data', {'message': Uint8List.fromList(json)});
      await fromDistributor(
          'data', {'message': Uint8List.fromList(utf8.encode('ping'))});
      expect(messages.first.json, {'order': 7});
      expect(messages.first.id, isNull);
      expect(messages.last.text, 'ping');
      expect(messages.last.json, isNull);
      // Ignored: empty, not bytes, unknown calls.
      await fromDistributor('data', {'message': Uint8List(0)});
      await fromDistributor('data', {'message': 'text'});
      await fromDistributor('other', {});
      expect(messages, hasLength(2));
      expect(created, isEmpty);
    });

    test('unregistered: forgets the registration and tells the app', () async {
      await initialize();
      await fromDistributor('unregistered', {});
      expect(unregistered, 1);
      expect(push.endpoint, isNull);
      expect(push.distributor, isNull);
    });

    test('unregister asks the native side and forgets', () async {
      await initialize();
      await push.unregister();
      expect(calls.last.method, 'unregister');
      expect(push.endpoint, isNull);
    });

    test('without handlers, the events are dropped quietly', () async {
      await push.initialize(
          onNewEndpoint: (_) async => throw StateError('app'),
          onMessage: (_) async => throw StateError('app'));
      await fromDistributor(
          'newEndpoint', {'endpoint': 'https://e', 'p256dh': 'k', 'auth': 'a'});
      await fromDistributor('data', {
        'message': Uint8List.fromList([1])
      });
      await fromDistributor('unregistered', {});
      expect(push.endpoint, isNull);
    });
  });

  group('other platforms', () {
    for (final platform in [
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    ]) {
      test('${platform.name}: answers "unavailable" without the channel',
          () async {
        debugDefaultTargetPlatformOverride = platform;
        expect(AwesomeNotificationsUnifiedPush.isPlatformSupported, isFalse);
        expect(await initialize(), isFalse);
        expect(await push.distributors(), isEmpty);
        expect(
            (await push.register()).failure, UnifiedPushFailure.internalError);
        await push.unregister();
        expect(await push.enableAppActivation(), isFalse);
        expect(await push.isAppActivationEnabled(), isFalse);
        expect(calls, isEmpty);
      });
    }

    test("the singleton and the default shows through the core's channel",
        () async {
      expect(AwesomeNotificationsUnifiedPush(),
          same(AwesomeNotificationsUnifiedPush()));
      const core = MethodChannel('awesome_notifications');
      messenger.setMockMethodCallHandler(core, (call) async => true);
      addTearDown(() => messenger.setMockMethodCallHandler(core, null));
      expect(
          await AwesomeNotificationsUnifiedPush().create({
            'content': {'id': 3, 'channelKey': 'basic', 'title': 'T'},
          }),
          isTrue);
    });
  });
}
