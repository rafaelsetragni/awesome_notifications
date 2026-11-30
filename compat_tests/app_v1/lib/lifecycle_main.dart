import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Driven by lifecycle_android.sh / lifecycle_apple.sh over local HTTP: creates notifications
// in each app lifecycle and answers the events received. Same code in both apps.
final List<String> events = [];

void _log(String kind, ReceivedNotification n) {
  events.add('$kind ${n.id} ${n.createdLifeCycle?.name} ${n.displayedLifeCycle?.name}');
}

@pragma('vm:entry-point')
Future<void> onCreated(ReceivedNotification n) async => _log('created', n);
@pragma('vm:entry-point')
Future<void> onDisplayed(ReceivedNotification n) async => _log('displayed', n);
@pragma('vm:entry-point')
Future<void> onAction(ReceivedAction n) async {}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final awn = AwesomeNotifications();
  await awn.initialize(null, [
    NotificationChannel(
        channelKey: 'compat_channel', channelName: 'Compat', channelDescription: 'Lifecycle'),
  ]);
  await awn.setListeners(
      onActionReceivedMethod: onAction,
      onNotificationCreatedMethod: onCreated,
      onNotificationDisplayedMethod: onDisplayed);
  runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('lifecycle')))));

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8765, shared: true);
  server.listen((request) async {
    final q = request.uri.queryParameters;
    Object? answer;
    try {
      switch (request.uri.path) {
        case '/create':
          final seconds = int.tryParse(q['in'] ?? '');
          answer = await awn.createNotification(
            content: NotificationContent(
              id: int.parse(q['id']!),
              channelKey: 'compat_channel',
              title: 'n${q['id']}',
              body: 'body',
              displayOnForeground: q['fg'] != '0',
              displayOnBackground: q['bg'] != '0',
            ),
            extensions: [
              if (seconds != null)
                NotificationCalendar.fromDate(
                    date: DateTime.now().add(Duration(seconds: seconds)),
                    preciseAlarm: true,
                    allowWhileIdle: true),
            ],
          );
        case '/events':
          answer = events;
        case '/lifecycle':
          answer = (await awn.getAppLifeCycle()).name;
        case '/allowed':
          answer = await awn.isNotificationAllowed();
        case '/request':
          answer = await awn.requestPermissionToSendNotifications();
        case '/active':
          answer = await awn.getAllActiveNotificationIdsOnStatusBar();
        case '/delivered': // Apple: the system's own list
          answer = await const MethodChannel('delivered').invokeMethod<List>('ids');
        case '/hold': // iOS: keep running in background for a while
          await const MethodChannel('delivered').invokeMethod('hold');
        case '/show':
          await const MethodChannel('delivered').invokeMethod('show');
        case '/reset':
          await awn.cancelAll();
          events.clear();
        case '/finish':
          unawaited(SystemNavigator.pop());
      }
    } catch (e) {
      answer = 'error $e';
    }
    request.response.write(jsonEncode(answer));
    await request.response.close();
  });
}
