import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_foreground_service/awesome_notifications_foreground_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// The deprecated API of 0.12.1 is tested too.
// ignore_for_file: deprecated_member_use_from_same_package

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(CHANNEL_FLUTTER_PLUGIN);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  final content =
      NotificationContent(id: 7, channelKey: 'services', title: 'Running');

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  Map args() => calls.single.arguments as Map;

  group('startAndroidForegroundService', () {
    test('sends the model, the mode and the type', () async {
      await AndroidForegroundService.startAndroidForegroundService(
        content: content,
        actionButtons: [NotificationActionButton(key: 'STOP', label: 'Stop')],
        foregroundStartMode: ForegroundStartMode.notStick,
        foregroundServiceType: ForegroundServiceType.dataSync,
      );
      expect(calls.single.method, CHANNEL_METHOD_START_FOREGROUND);
      expect(args()[FOREGROUND_START_MODE], 'notStick');
      expect(args()[FOREGROUND_SERVICE_TYPE], 'dataSync');
      final model = args()[FOREGROUND_NOTIFICATION_MODEL] as Map;
      expect((model[NOTIFICATION_CONTENT] as Map)[NOTIFICATION_ID], 7);
      expect(
          ((model[NOTIFICATION_BUTTONS] as List).single as Map)['key'], 'STOP');
    });

    test('is stick and none by default', () async {
      await AndroidForegroundService.startAndroidForegroundService(
          content: content);
      expect(args()[FOREGROUND_START_MODE], 'stick');
      expect(args()[FOREGROUND_SERVICE_TYPE], 'none');
    });

    test('every mode and type goes by its name', () async {
      for (final mode in ForegroundStartMode.values) {
        for (final type in ForegroundServiceType.values) {
          calls.clear();
          await AndroidForegroundService.startAndroidForegroundService(
              content: content,
              foregroundStartMode: mode,
              foregroundServiceType: type);
          expect(args()[FOREGROUND_START_MODE], mode.name);
          expect(args()[FOREGROUND_SERVICE_TYPE], type.name);
        }
      }
    });

    test('a refused start reaches the app', () async {
      messenger.setMockMethodCallHandler(channel,
          (_) async => throw PlatformException(code: 'INVALID_ARGUMENTS'));
      await expectLater(
          AndroidForegroundService.startAndroidForegroundService(
              content: content),
          throwsA(isA<PlatformException>()));
    });
  });

  test('stopForeground sends the id', () async {
    await AndroidForegroundService.stopForeground(7);
    expect(calls.single.method, CHANNEL_METHOD_STOP_FOREGROUND);
    expect(calls.single.arguments, {NOTIFICATION_ID: 7});
  });

  group('startForeground (deprecated)', () {
    test('translates the Android values', () async {
      await AndroidForegroundService.startForeground(
        content: content,
        startType: AndroidForegroundServiceConstants.startNotSticky,
        foregroundServiceType:
            AndroidForegroundServiceConstants.foregroundServiceTypeLocation,
      );
      expect(calls.single.method, CHANNEL_METHOD_START_FOREGROUND);
      expect(args()[FOREGROUND_START_MODE], 'notStick');
      expect(args()[FOREGROUND_SERVICE_TYPE], 'location');
    });

    test('is sticky without a type by default', () async {
      await AndroidForegroundService.startForeground(content: content);
      expect(args()[FOREGROUND_START_MODE], 'stick');
      expect(args()[FOREGROUND_SERVICE_TYPE], 'none');
    });

    test('a refused start reaches the app', () async {
      messenger.setMockMethodCallHandler(channel,
          (_) async => throw PlatformException(code: 'INVALID_ARGUMENTS'));
      await expectLater(
          AndroidForegroundService.startForeground(content: content),
          throwsA(isA<PlatformException>()));
    });
  });

  test('on the other platforms nothing is called', () async {
    for (final platform
        in TargetPlatform.values.where((p) => p != TargetPlatform.android)) {
      debugDefaultTargetPlatformOverride = platform;
      await AndroidForegroundService.startAndroidForegroundService(
          content: content);
      await AndroidForegroundService.startForeground(content: content);
      await AndroidForegroundService.stopForeground(7);
    }
    debugDefaultTargetPlatformOverride = null;
    expect(calls, isEmpty);
  });

  test('AndroidForegroundServiceConstants: the values of Android', () {
    expect({
      for (final v in [0, 1, 2, 3, 99])
        v: AndroidForegroundServiceConstants.startModeFromAndroidValues(v)
    }, {
      AndroidForegroundServiceConstants.startStickyCompatibility:
          ForegroundStartMode.stickCompatibility,
      AndroidForegroundServiceConstants.startSticky: ForegroundStartMode.stick,
      AndroidForegroundServiceConstants.startNotSticky:
          ForegroundStartMode.notStick,
      AndroidForegroundServiceConstants.startRedeliverIntent:
          ForegroundStartMode.redeliverIntent,
      99: ForegroundStartMode.stick,
    });
    expect({
      for (final v in [-1, 0, 1, 2, 4, 8, 16, 32, 64, 128, 99])
        v: AndroidForegroundServiceConstants.serviceTypeFromAndroidValues(v)
    }, {
      AndroidForegroundServiceConstants.foregroundServiceTypeManifest:
          ForegroundServiceType.manifest,
      AndroidForegroundServiceConstants.foregroundServiceTypeNone:
          ForegroundServiceType.none,
      AndroidForegroundServiceConstants.foregroundServiceTypeDataSync:
          ForegroundServiceType.dataSync,
      AndroidForegroundServiceConstants.foregroundServiceTypeMediaPlayback:
          ForegroundServiceType.mediaPlayback,
      AndroidForegroundServiceConstants.foregroundServiceTypePhoneCall:
          ForegroundServiceType.phoneCall,
      AndroidForegroundServiceConstants.foregroundServiceTypeLocation:
          ForegroundServiceType.location,
      AndroidForegroundServiceConstants.foregroundServiceTypeConnectedDevice:
          ForegroundServiceType.connectedDevice,
      AndroidForegroundServiceConstants.foregroundServiceTypeMediaProjection:
          ForegroundServiceType.mediaProjection,
      AndroidForegroundServiceConstants.foregroundServiceTypeCamera:
          ForegroundServiceType.camera,
      AndroidForegroundServiceConstants.foregroundServiceTypeMicrophone:
          ForegroundServiceType.microphone,
      99: ForegroundServiceType.none,
    });
  });
}
