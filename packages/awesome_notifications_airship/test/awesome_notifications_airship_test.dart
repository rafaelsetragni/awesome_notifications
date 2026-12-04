import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_airship/awesome_notifications_airship.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ReceivedAction action({Map<String, String?>? payload}) =>
    ReceivedAction().fromMap({'id': 7, 'payload': ?payload});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AwesomeNotificationsAirship.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Object? answer;
  late AwesomeNotificationsAirship airship;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls = [];
    answer = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer;
    });
    airship = AwesomeNotificationsAirship.private(channel);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('the singleton uses the package channel', () {
    expect(
      identical(AwesomeNotificationsAirship(), AwesomeNotificationsAirship()),
      isTrue,
    );
  });

  group('isAirshipNotification', () {
    test('needs a payload', () {
      expect(
        AwesomeNotificationsAirship.isAirshipNotification(action()),
        isFalse,
      );
      expect(
        AwesomeNotificationsAirship.isAirshipNotification(
          action(payload: {'other': 'x'}),
        ),
        isFalse,
      );
    });

    test('recognizes the send id of each platform, or the metadata', () {
      for (final key in const [
        'com.urbanairship.push.PUSH_ID',
        '_',
        'com.urbanairship.metadata',
      ]) {
        expect(
          AwesomeNotificationsAirship.isAirshipNotification(
            action(payload: {key: 'v'}),
          ),
          isTrue,
          reason: key,
        );
      }
    });
  });

  group('isActive', () {
    test('asks the native side', () async {
      expect(await airship.isActive(), isTrue);
      expect(calls.single.method, 'isActive');
      answer = null;
      expect(await airship.isActive(), isFalse);
    });

    test('is false where Airship is not supported', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(await airship.isActive(), isFalse);
      expect(calls, isEmpty);
    });
  });
}
