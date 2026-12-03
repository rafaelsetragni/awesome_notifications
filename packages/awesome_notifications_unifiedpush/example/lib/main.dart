import 'dart:async';
import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_unifiedpush/awesome_notifications_unifiedpush.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Your server's VAPID public key, when your distributor requires one:
/// `flutter run -d linux --dart-define=UNIFIEDPUSH_VAPID=<key>`.
const String vapid = String.fromEnvironment('UNIFIEDPUSH_VAPID');

const Color mainColor = Color(0xFF9D50DD);

/// The endpoint and the pushes, for the page.
final ValueNotifier<UnifiedPushEndpoint?> endpoint = ValueNotifier(null);
final ValueNotifier<List<String>> events = ValueNotifier([]);

void log(String event) => events.value = [event, ...events.value.take(19)];

@pragma('vm:entry-point')
Future<void> onNewEndpoint(UnifiedPushEndpoint newEndpoint) async {
  endpoint.value = newEndpoint;
  log('New endpoint');
}

@pragma('vm:entry-point')
Future<void> onMessage(UnifiedPushMessage message) async =>
    log('Data: ${message.text}');

@pragma('vm:entry-point')
Future<void> onUnregistered() async {
  endpoint.value = null;
  log('Unregistered by the distributor');
}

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
      channelDescription: 'Notifications delivered through UnifiedPush',
      importance: NotificationImportance.High,
    ),
  ]);
  await AwesomeNotifications().setListeners(
    onActionReceivedMethod: onActionReceived,
    onNotificationCreatedMethod: onNotificationCreated,
  );
  final push = AwesomeNotificationsUnifiedPush();
  final started = await push.initialize(
    onNewEndpoint: onNewEndpoint,
    onMessage: onMessage,
    onUnregistered: onUnregistered,
    vapid: vapid.isEmpty ? null : vapid,
    description: 'Awesome UnifiedPush example',
  );
  endpoint.value = push.endpoint;
  log(started ? 'Connector started' : 'UnifiedPush is not available here');
  if (started) unawaited(register());
  runApp(const UnifiedPushExampleApp());
}

/// Registers with the distributor already chosen, or the only one.
Future<void> register([String? distributor]) async {
  final result = await AwesomeNotificationsUnifiedPush()
      .register(distributor: distributor);
  log(result.succeeded
      ? 'Registered with ${result.distributor}'
      : 'Not registered: ${result.failure!.name}');
}

class UnifiedPushExampleApp extends StatelessWidget {
  const UnifiedPushExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Awesome UnifiedPush',
        theme: ThemeData(colorSchemeSeed: mainColor, useMaterial3: true),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<String> _distributors = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final list = await AwesomeNotificationsUnifiedPush().distributors();
    if (mounted) setState(() => _distributors = list);
  }

  @override
  Widget build(BuildContext context) {
    final push = AwesomeNotificationsUnifiedPush();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Linux push (UnifiedPush)'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Distributors', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_distributors.isEmpty)
            const Text(
                'None installed: install one (KUnifiedPush on KDE Plasma).'),
          for (final name in _distributors)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                name == push.distributor
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: mainColor,
              ),
              title: Text(name),
              onTap: () async {
                await register(name);
                await _refresh();
              },
            ),
          const SizedBox(height: 24),
          Text('Subscription', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ValueListenableBuilder<UnifiedPushEndpoint?>(
            valueListenable: endpoint,
            builder: (context, value, _) => SelectableText(
              value == null
                  ? 'No endpoint yet'
                  : const JsonEncoder.withIndent('  ')
                      .convert(value.toSubscription()),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
                onPressed: () {
                  final value = endpoint.value;
                  if (value == null) return;
                  Clipboard.setData(
                      ClipboardData(text: jsonEncode(value.toSubscription())));
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.power_settings_new),
                label: const Text('Start the app for pushes'),
                onPressed: () async => log(await push.enableAppActivation()
                    ? 'D-Bus activation enabled'
                    : 'Could not write the D-Bus service file'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.link_off),
                label: const Text('Unregister'),
                onPressed: () async {
                  await push.unregister();
                  endpoint.value = null;
                  log('Unregistered');
                  await _refresh();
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
