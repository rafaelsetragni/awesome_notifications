@TestOn('browser')
library;

import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications/awesome_notifications_platform_web.dart';
import 'package:awesome_notifications/awesome_notifications_web.dart';
import 'package:awesome_notifications/src/web/web_notifications_engine.dart';
import 'package:awesome_notifications_localizations/awesome_notifications_localizations.dart';
import 'package:awesome_notifications_localizations/awesome_notifications_localizations_web.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeWebApi implements WebNotificationApi {
  @override
  bool get hasActions => false;
  @override
  String get pageUrl => 'https://app.example/';
  @override
  Future<void> prepare(String serviceWorkerUrl) async {}
  @override
  Future<List<Map<String, dynamic>>> shownModels() async => const [];
  @override
  WebNotificationEvent? takeLaunchEvent() => null;
  @override
  set onEvent(void Function(WebNotificationEvent event)? handler) {}
  @override
  String? permission = 'granted';
  final List<WebNotificationOptions> shown = [];
  final Map<String, String> storage = {};

  @override
  bool show(String tag, WebNotificationOptions options,
      {required void Function(String buttonKey) onClick,
      required void Function() onClose}) {
    shown.add(options);
    return true;
  }

  @override
  Future<String?> requestPermission() async => permission;
  @override
  void close(String tag) {}
  @override
  void focusPage() {}
  @override
  bool get pageVisible => true;
  @override
  String get localTimeZone => 'UTC';
  @override
  void setAppBadge(int count) {}
  @override
  String? read(String key) => storage[key];
  @override
  void write(String key, String? value) =>
      value == null ? storage.remove(key) : storage[key] = value;
}

/// The package's translation through the core's web `createNotification`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeWebApi api;
  final received = <ReceivedNotification>[];

  setUp(() async {
    api = FakeWebApi();
    received.clear();
    AwesomeNotificationsWeb.engine =
        WebNotificationsEngine(api, assetUrl: (key) => 'assets/$key');
    AwesomeNotificationsPlatform.instance = AwesomeNotificationsWeb();
    AwesomeNotificationsLocalizationsWeb.registerWith();
    await AwesomeNotifications().initialize(null, [
      NotificationChannel(
          channelKey: 'basic', channelName: 'b', channelDescription: 'b')
    ]);
    await AwesomeNotificationsPlatform.instance.setListeners(
      onActionReceivedMethod: (_) async {},
      onNotificationCreatedMethod: (n) async => received.add(n),
    );
  });

  Future<bool> create() =>
      AwesomeNotificationsPlatform.instance.createNotification(
          content: NotificationContent(
              id: 1, channelKey: 'basic', title: 'Hello', body: 'World'),
          extensions: [
            NotificationLocalizations({
              'pt': NotificationLocalization(
                  title: 'Olá', largeIcon: 'asset://pt.png'),
            }),
          ]);

  test('the notification and its events are translated', () async {
    final localizations = AwesomeNotificationsLocalizations();
    expect(await localizations.setLocalization(languageCode: 'pt-BR'), isTrue);
    expect(await localizations.getLocalization(), 'pt-br');
    expect(await create(), isTrue);
    expect(api.shown.single.title, 'Olá');
    expect(api.shown.single.body, 'World');
    expect(api.shown.single.icon, 'assets/pt.png');
    expect(received.single.title, 'Olá');

    await localizations.setLocalization(languageCode: 'fr');
    await create();
    expect(api.shown.last.title, 'Hello');
  });

  test('a JSON notification is translated too', () async {
    await AwesomeNotificationsLocalizations()
        .setLocalization(languageCode: 'es');
    expect(
        await AwesomeNotificationsPlatform.instance
            .createNotificationFromJsonData({
          'content': '{"id":2,"channelKey":"basic","title":"Hello"}',
          'localizations': '{"es":{"title":"Hola"}}',
        }),
        isTrue);
    expect(api.shown.single.title, 'Hola');
  });

  test('a builder receives the translated model', () async {
    Object? title;
    var take = true;
    AwesomeNotificationsWeb.registerNotificationBuilder((model) async {
      if (!take) return null;
      title = (model[NOTIFICATION_CONTENT] as Map)[NOTIFICATION_TITLE];
      return true;
    });
    await AwesomeNotificationsLocalizations()
        .setLocalization(languageCode: 'pt');
    await create();
    take = false;
    expect(title, 'Olá');
    expect(api.shown, isEmpty);
  });

  test('loc keys come from the app\'s assets', () async {
    const asset = 'awesome_notifications/strings/es.json';
    final requested = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final key = Uri.decodeFull(utf8.decode(message!.buffer
          .asUint8List(message.offsetInBytes, message.lengthInBytes)));
      requested.add(key);
      if (key == asset) {
        return ByteData.sublistView(utf8.encode('{"greeting":"¡Hola, %@!"}'));
      }
      // The manifest (the web's is a base64 JSON string): es.json only.
      final manifest = const StandardMessageCodec().encodeMessage({
        asset: [
          {'asset': asset}
        ]
      })!;
      return ByteData.sublistView(utf8.encode(jsonEncode(base64.encode(manifest
          .buffer
          .asUint8List(manifest.offsetInBytes, manifest.lengthInBytes)))));
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    await AwesomeNotificationsLocalizations()
        .setLocalization(languageCode: 'es-MX');
    await AwesomeNotificationsPlatform.instance.createNotification(
        content: NotificationContent(
            id: 3,
            channelKey: 'basic',
            title: 'Hello',
            body: 'World',
            titleLocKey: 'greeting',
            titleLocArgs: ['Ana'],
            bodyLocKey: 'missing'));
    expect(api.shown.single.title, '¡Hola, Ana!');
    expect(api.shown.single.body, 'World');
    expect(requested.where((key) => key.endsWith('.json')), contains(asset));
    expect(
        requested, isNot(contains('awesome_notifications/strings/es-MX.json')),
        reason: 'only the files of the manifest are requested');
  });

  test('the errors of 0.12.1 are kept', () async {
    api.permission = 'denied';
    expect(create(), throwsA(isA<PlatformException>()));
  });
}
