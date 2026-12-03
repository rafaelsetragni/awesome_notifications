import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_wns/awesome_notifications_wns.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The Application (client) ID of your app registration in Microsoft Entra
/// ID (Azure), given when running:
/// `flutter run -d windows --dart-define=WNS_AZURE_APP_ID=<GUID>`.
const String azureAppId = String.fromEnvironment('WNS_AZURE_APP_ID');

const Color mainColor = Color(0xFF9D50DD);

/// The channel and the pushes, for the page.
final ValueNotifier<WnsChannel?> channel = ValueNotifier(null);
final ValueNotifier<List<String>> events = ValueNotifier([]);

void log(String event) => events.value = [event, ...events.value.take(19)];

@pragma('vm:entry-point')
Future<void> onChannel(WnsChannel newChannel) async {
  channel.value = newChannel;
  log('Channel until ${newChannel.expiration.toLocal()}');
}

@pragma('vm:entry-point')
Future<void> onRawData(WnsRawData data) async => log(
    'Raw data${data.launchedApp ? ' (started the app)' : ''}: ${data.payload}');

@pragma('vm:entry-point')
Future<void> onActionReceived(ReceivedAction action) async =>
    log('Action on #${action.id} ${action.buttonKeyPressed}');

@pragma('vm:entry-point')
Future<void> onNotificationCreated(ReceivedNotification notification) async =>
    log('Push shown: ${notification.title}');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'push',
      channelName: 'Push notifications',
      channelDescription: 'Notifications delivered through WNS',
      importance: NotificationImportance.High,
    ),
  ]);
  await AwesomeNotifications().setListeners(
    onActionReceivedMethod: onActionReceived,
    onNotificationCreatedMethod: onNotificationCreated,
  );
  if (azureAppId.isEmpty) {
    log('Run with --dart-define=WNS_AZURE_APP_ID=<your Azure app id>');
  } else {
    final started = await AwesomeNotificationsWns().initialize(
      azureAppId: azureAppId,
      onChannel: onChannel,
      onRawData: onRawData,
    );
    log(started ? 'WNS started' : 'WNS is not available here');
  }
  runApp(const WnsExampleApp());
}

class WnsExampleApp extends StatelessWidget {
  const WnsExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Awesome WNS',
        theme: ThemeData(colorSchemeSeed: mainColor, useMaterial3: true),
        home: const HomePage(),
      );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Windows push (WNS)'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Channel URI', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ValueListenableBuilder<WnsChannel?>(
            valueListenable: channel,
            builder: (context, value, _) => SelectableText(
              value?.uri ?? 'No channel yet',
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
                onPressed: () {
                  final uri = channel.value?.uri;
                  if (uri != null) Clipboard.setData(ClipboardData(text: uri));
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Request again'),
                onPressed: () async {
                  final requested =
                      await AwesomeNotificationsWns().requestChannel();
                  if (requested == null) log('No channel');
                },
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Events', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ValueListenableBuilder<List<String>>(
            valueListenable: events,
            builder: (context, list, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final event in list)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(event),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
