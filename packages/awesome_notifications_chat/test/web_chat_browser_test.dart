@TestOn('browser')
library;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications/awesome_notifications_platform_web.dart';
import 'package:awesome_notifications/awesome_notifications_web.dart';
import 'package:awesome_notifications/src/web/web_notifications_engine.dart';
import 'package:awesome_notifications_chat/awesome_notifications_chat.dart';
import 'package:awesome_notifications_chat/awesome_notifications_chat_web.dart';
import 'package:flutter/services.dart' show PlatformException;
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
  final Map<String, WebNotificationOptions> shown = {};
  final List<String> closed = [];
  late void Function(String buttonKey) click;

  @override
  bool show(String tag, WebNotificationOptions options,
      {required void Function(String buttonKey) onClick,
      required void Function() onClose}) {
    shown[tag] = options;
    click = onClick;
    return true;
  }

  @override
  void close(String tag) {
    shown.remove(tag);
    closed.add(tag);
  }

  @override
  Future<String?> requestPermission() async => permission;
  @override
  void focusPage() {}
  @override
  bool get pageVisible => true;
  @override
  String get localTimeZone => 'UTC';
  @override
  void setAppBadge(int count) {}
  @override
  String? read(String key) => null;
  @override
  void write(String key, String? value) {}
}

/// The conversation through the core's web `createNotification`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const me = NotificationPerson(key: 'me', name: 'Rafael');
  const ana = NotificationPerson(
      key: 'ana', name: 'Ana', avatar: 'asset://assets/ana.png');
  late FakeWebApi api;
  final created = <ReceivedNotification>[];

  setUp(() async {
    api = FakeWebApi();
    created.clear();
    AwesomeNotificationsWeb.engine =
        WebNotificationsEngine(api, assetUrl: (key) => 'assets/$key');
    AwesomeNotificationsPlatform.instance = AwesomeNotificationsWeb();
    AwesomeNotificationsChatWeb.registerWith();
    await AwesomeNotifications().initialize(null, [
      NotificationChannel(
          channelKey: 'chat', channelName: 'Chat', channelDescription: 'Chat')
    ]);
    await AwesomeNotifications().setListeners(
      onActionReceivedMethod: (_) async {},
      onNotificationCreatedMethod: (n) async => created.add(n),
    );
  });

  Future<bool> send(String text, {NotificationPerson sender = ana}) =>
      AwesomeNotifications().createNotification(
        content: NotificationContent(
            id: 7,
            channelKey: 'chat',
            notificationLayout: NotificationLayout.Messaging),
        extensions: [
          NotificationConversation(
            id: 'ana',
            me: me,
            message: NotificationMessage(sender: sender, text: text),
          ),
        ],
      );

  test('the browser shows the conversation, and the events report it',
      () async {
    expect(await send('Hi'), isTrue);
    expect(await send('Ok', sender: me), isTrue);
    final options = api.shown['awn.7']!;
    expect(options.title, 'Ana');
    expect(options.body, 'Ana: Hi\nRafael: Ok');
    expect(options.icon, 'assets/assets/ana.png');
    expect(created.first.title, 'Ana');
    expect(created.first.payload, {'conversationId': 'ana'});
    expect(AwesomeNotificationsChat.conversationIdOf(created.last), 'ana');

    final chat = AwesomeNotificationsChat();
    expect(await chat.listActiveConversations(), ['ana']);
    expect((await chat.capabilities()).reply, isFalse);
  });

  test('a click on it starts the conversation again', () async {
    await send('Hi');
    api.click('');
    await Future<void>.delayed(Duration.zero);
    await send('New');
    expect(api.shown['awn.7']!.body, 'New');
  });

  test('marking as read closes it, and so does the app', () async {
    await send('Hi');
    await AwesomeNotificationsChat().markAsRead('ana');
    expect(api.closed, ['awn.7']);
    await send('Again');
    await AwesomeNotifications().cancelAll();
    await send('Fresh');
    expect(api.shown['awn.7']!.body, 'Fresh');
  });

  test('a Messaging notification without a conversation is refused', () {
    expect(
        AwesomeNotifications().createNotification(
            content: NotificationContent(
                id: 8,
                channelKey: 'chat',
                title: 'T',
                notificationLayout: NotificationLayout.Messaging)),
        throwsA(isA<PlatformException>()
            .having((e) => e.code, 'code', 'INVALID_ARGUMENTS')));
  });
}
