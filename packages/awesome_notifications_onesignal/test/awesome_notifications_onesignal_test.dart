import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_onesignal/awesome_notifications_onesignal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AwesomeNotificationsOneSignal.channelName);
  final calls = <MethodCall>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  ReceivedAction action(Map<String, String?>? payload) => ReceivedAction()
      .fromMap({'id': 1, 'channelKey': 'basic', 'payload': ?payload});

  test('the factory answers one instance', () {
    expect(
      identical(
        AwesomeNotificationsOneSignal(),
        AwesomeNotificationsOneSignal(),
      ),
      isTrue,
    );
  });

  group('isPlatformSupported', () {
    for (final platform in TargetPlatform.values) {
      test('$platform', () {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          AwesomeNotificationsOneSignal.isPlatformSupported,
          platform == TargetPlatform.android || platform == TargetPlatform.iOS,
        );
      });
    }
  });

  group('initialize', () {
    test('sends the default channel', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final ok = await AwesomeNotificationsOneSignal().initialize(
        defaultChannelKey: 'basic',
      );
      expect(ok, isTrue);
      expect(calls.single.method, 'initialize');
      expect(calls.single.arguments, {'defaultChannelKey': 'basic'});
    });

    test('without a default channel', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      answer = null;
      final ok = await AwesomeNotificationsOneSignal().initialize();
      expect(ok, isFalse);
      expect(calls.single.arguments, <String, Object?>{});
    });

    test('is unavailable elsewhere', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(await AwesomeNotificationsOneSignal().initialize(), isFalse);
      expect(calls, isEmpty);
    });
  });

  group('payload helpers', () {
    test('read the id and the launch URL', () {
      final received = action({
        AwesomeNotificationsOneSignal.payloadIdKey: 'abc',
        AwesomeNotificationsOneSignal.payloadLaunchUrlKey: 'https://x',
      });
      expect(AwesomeNotificationsOneSignal.oneSignalIdOf(received), 'abc');
      expect(AwesomeNotificationsOneSignal.launchUrlOf(received), 'https://x');
    });

    test('answer null for other notifications', () {
      for (final received in [
        action(null),
        action({'other': 'x'}),
        action({
          AwesomeNotificationsOneSignal.payloadIdKey: '',
          AwesomeNotificationsOneSignal.payloadLaunchUrlKey: '',
        }),
      ]) {
        expect(AwesomeNotificationsOneSignal.oneSignalIdOf(received), isNull);
        expect(AwesomeNotificationsOneSignal.launchUrlOf(received), isNull);
      }
    });
  });
}
