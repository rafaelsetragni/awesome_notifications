import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_braze/awesome_notifications_braze.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AwesomeNotificationsBraze.channelName);
  final calls = <MethodCall>[];
  Object? answer = true;
  final braze = AwesomeNotificationsBraze.private(channel);

  setUp(() {
    calls.clear();
    answer = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer;
        });
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  ReceivedAction action(Map<String, String?>? payload, [String button = '']) =>
      ReceivedAction().fromMap({
        'id': 1,
        'channelKey': 'push',
        'payload': ?payload,
        'buttonKeyPressed': button,
      });

  test('is a singleton on the plugin channel', () {
    expect(AwesomeNotificationsBraze(), same(AwesomeNotificationsBraze()));
    expect(
      AwesomeNotificationsBraze.channelName,
      'awesome_notifications_braze',
    );
  });

  group('platforms', () {
    test('Android and iOS are supported', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(AwesomeNotificationsBraze.isPlatformSupported, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(AwesomeNotificationsBraze.isPlatformSupported, isTrue);
    });

    test('elsewhere every call answers "unavailable"', () async {
      for (final platform in const [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(AwesomeNotificationsBraze.isPlatformSupported, isFalse);
        expect(await braze.initialize(defaultChannelKey: 'push'), isFalse);
      }
      expect(calls, isEmpty);
    });
  });

  group('initialize', () {
    test('sends the default channel key', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await braze.initialize(defaultChannelKey: 'push'), isTrue);
      expect(calls.single.method, 'initialize');
      expect(calls.single.arguments, {'defaultChannelKey': 'push'});
    });

    test('without a default channel key', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await braze.initialize(), isTrue);
      expect(calls.single.arguments, isEmpty);
    });

    test('a null answer is false', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      answer = null;
      expect(await braze.initialize(), isFalse);
    });
  });

  group('isBrazeNotification', () {
    test('the Braze marker in the payload', () {
      expect(
        AwesomeNotificationsBraze.isBrazeNotification(
          action({'_ab': 'true', 'cid': 'c1'}),
        ),
        isTrue,
      );
      expect(
        AwesomeNotificationsBraze.isBrazeNotification(action({'a': 'b'})),
        isFalse,
      );
      expect(
        AwesomeNotificationsBraze.isBrazeNotification(action(null)),
        isFalse,
      );
    });
  });
}
