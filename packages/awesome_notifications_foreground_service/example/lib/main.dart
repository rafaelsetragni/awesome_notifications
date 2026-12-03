// awesome_notifications_foreground_service example: a simulated download kept
// alive by an Android foreground service, with its progress in the notification.
import 'dart:async';
import 'dart:math' show max;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_foreground_service/awesome_notifications_foreground_service.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const String channelKey = 'services';
const int serviceId = 42;
const Color mainColor = Color(0xFF9D50DD);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationController.initializeLocalNotifications();
  runApp(const MyApp());
}

///  *********************************************
///     NOTIFICATION CONTROLLER
///  *********************************************
///
class NotificationController {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// The events received, the newest first.
  static final ValueNotifier<List<String>> events = ValueNotifier(const []);

  static Future<void> initializeLocalNotifications() async {
    await AwesomeNotifications().initialize(
      // The status bar icon: a white glyph on transparent.
      'resource://drawable/res_notification_icon',
      [
        NotificationChannel(
          channelKey: channelKey,
          channelName: 'Services',
          channelDescription: 'What the app does in background',
          defaultColor: mainColor,
          // Updated often: no sound, no heads-up.
          importance: NotificationImportance.Low,
        ),
      ],
      debug: true,
    );
    await AwesomeNotifications().setListeners(
      onActionReceivedMethod: onActionReceivedMethod,
      onNotificationCreatedMethod: onNotificationCreatedMethod,
      onNotificationDisplayedMethod: onNotificationDisplayedMethod,
      onDismissActionReceivedMethod: onDismissActionReceivedMethod,
    );
  }

  ///  *********************************************
  ///     EVENTS
  ///  *********************************************
  @pragma('vm:entry-point')
  static Future<void> onNotificationCreatedMethod(ReceivedNotification received) async =>
      _event('Created #${received.id}');

  @pragma('vm:entry-point')
  static Future<void> onNotificationDisplayedMethod(ReceivedNotification received) async =>
      _event('Displayed #${received.id}');

  @pragma('vm:entry-point')
  static Future<void> onActionReceivedMethod(ReceivedAction action) async {
    _event('Action #${action.id} ${action.buttonKeyPressed}');
    // The button dismisses the notification, which stops its service.
    if (action.buttonKeyPressed == 'STOP') Download.cancel();
    // A tap on the notification opens its details page.
    if (_isTap(action)) _openNotificationPage(action);
  }

  /// If the app was launched by tapping a notification (killed state), the tap
  /// is not delivered to [onActionReceivedMethod]: it is retrieved here instead.
  static Future<void> handleInitialAction() async {
    final ReceivedAction? action =
        await AwesomeNotifications().getInitialNotificationAction(removeFromActionEvents: true);
    if (action == null || !_isTap(action)) return;
    _openNotificationPage(action);
  }

  static bool _isTap(ReceivedAction action) =>
      action.actionType == ActionType.Default && action.buttonKeyPressed.isEmpty;

  static void _openNotificationPage(ReceivedAction action) {
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
      (route) => route.isFirst,
    );
  }

  @pragma('vm:entry-point')
  static Future<void> onDismissActionReceivedMethod(ReceivedAction action) async =>
      _event('Dismissed #${action.id}');

  static void _event(String text) => events.value = [text, ...events.value.take(19)];

  static void showMessage(String message, {Color color = mainColor}) {
    scaffoldMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  ///  *********************************************
  ///     REQUESTING PERMISSIONS
  ///  *********************************************
  /// Android 13+: without it the service runs, but its notification is hidden.
  static Future<bool> ensureAllowed() async {
    if (await AwesomeNotifications().isNotificationAllowed()) return true;
    final allowed = await AwesomeNotifications().requestPermissionToSendNotifications();
    if (!allowed) {
      showMessage('Notifications are blocked: allow them in the system settings', color: Colors.red);
    }
    return allowed;
  }

  ///  *********************************************
  ///     FOREGROUND SERVICE
  ///  *********************************************
  /// Starts the service or, with the same id, updates its notification.
  static Future<bool> startService({
    required String title,
    required String body,
    double? progress,
    ForegroundStartMode startMode = ForegroundStartMode.stick,
    String channel = channelKey,
  }) async {
    try {
      await AndroidForegroundService.startAndroidForegroundService(
        foregroundStartMode: startMode,
        foregroundServiceType: ForegroundServiceType.dataSync,
        content: NotificationContent(
          id: serviceId,
          channelKey: channel,
          title: title,
          body: body,
          category: NotificationCategory.Service,
          notificationLayout:
              progress == null ? NotificationLayout.Default : NotificationLayout.ProgressBar,
          progress: progress,
          locked: true,
          autoDismissible: false,
        ),
        actionButtons: [
          NotificationActionButton(
            key: 'STOP',
            label: 'Stop',
            actionType: ActionType.SilentAction,
            isDangerousOption: true,
          ),
        ],
      );
      return true;
    } on PlatformException catch (e) {
      showMessage('${e.code}\n${e.message}', color: Colors.red);
      return false;
    }
  }

  static Future<void> stopService() => AndroidForegroundService.stopForeground(serviceId);
}

///  *********************************************
///     SIMULATED DOWNLOAD
///  *********************************************
///
class Download {
  static final ValueNotifier<double?> progress = ValueNotifier(null);
  static Timer? _timer;

  static Future<void> start() async {
    if (!await NotificationController.ensureAllowed()) return;
    cancel();
    if (!await _show(0)) return;
    progress.value = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final next = (progress.value ?? 0) + 4;
      if (next >= 100) {
        cancel();
        await NotificationController.stopService();
        await AwesomeNotifications().createNotification(
          content: NotificationContent(
            id: serviceId + 1,
            channelKey: channelKey,
            title: 'Download finished',
            body: 'The service stopped by itself',
          ),
        );
        return;
      }
      progress.value = next;
      await _show(next);
    });
  }

  static Future<bool> _show(double value) => NotificationController.startService(
        title: 'Downloading',
        body: '${value.round()}%',
        progress: value,
      );

  static void cancel() {
    _timer?.cancel();
    _timer = null;
    progress.value = null;
  }
}

///  *********************************************
///     APP
///  *********************************************
///
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Awesome Service',
      navigatorKey: NotificationController.navigatorKey,
      scaffoldMessengerKey: NotificationController.scaffoldMessengerKey,
      theme: ThemeData(colorSchemeSeed: mainColor, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

///  *********************************************
///     HOME PAGE
///  *********************************************
///
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  bool _allowed = false;

  /// Foreground services exist only on Android: elsewhere every call does nothing.
  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Handle a notification tap that launched the app from a killed state.
    NotificationController.handleInitialAction();
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final allowed = await AwesomeNotifications().isNotificationAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _requestPermission() async {
    final allowed = await NotificationController.ensureAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Foreground service'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          const _SectionDivisor('Permission'),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _allowed ? Icons.notifications_active : Icons.notifications_off,
                color: mainColor,
              ),
              const SizedBox(width: 8),
              Text(
                _allowed
                    ? 'Notifications are allowed.'
                    : 'Notifications are not allowed yet.',
              ),
            ],
          ),
          const SizedBox(height: 8),
          _WideButton(
            'Allow notifications',
            enabled: !_allowed,
            backgroundColor: mainColor,
            labelColor: Colors.white,
            onPressed: _requestPermission,
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder<double?>(
            valueListenable: Download.progress,
            builder: (_, value, _) => _StatusCard(
              android: _isAndroid,
              allowed: _allowed,
              downloading: value != null,
            ),
          ),
          const _SectionDivisor('Download'),
          ValueListenableBuilder<double?>(
            valueListenable: Download.progress,
            builder: (_, value, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(value: (value ?? 0) / 100),
                const SizedBox(height: 4),
                Text(value == null ? 'Stopped' : '${value.round()}%', textAlign: TextAlign.center),
                const SizedBox(height: 8),
              ],
            ),
          ),
          const _WideButton('Start the download', onPressed: Download.start),
          _WideButton('Stop the download', onPressed: () async {
            Download.cancel();
            await NotificationController.stopService();
          }),
          const _SectionDivisor('Service'),
          for (final mode in ForegroundStartMode.values)
            _WideButton('Start: ${mode.name}', onPressed: () async {
              if (!await NotificationController.ensureAllowed()) return;
              if (await NotificationController.startService(
                  title: 'Service is running', body: mode.name, startMode: mode)) {
                NotificationController.showMessage('Started: ${mode.name}');
              }
            }),
          const _WideButton('Stop', onPressed: NotificationController.stopService),
          const _SectionDivisor('Refused requests'),
          Text(
            'Wrong on purpose: the service never starts, and the error reaches the '
            'app instead of closing it.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _WideButton(
              'Unknown channel',
              onPressed: () => NotificationController.startService(
                  title: 'Service', body: 'Never shown', channel: 'unknown')),
          _WideButton('No title nor body',
              onPressed: () => NotificationController.startService(title: '', body: '')),
          const _SectionDivisor('Events'),
          ValueListenableBuilder<List<String>>(
            valueListenable: NotificationController.events,
            builder: (_, events, _) => Text(
              events.isEmpty ? 'None yet' : events.join('\n'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

///  *********************************************
///     REUSABLE WIDGETS (inlined to keep this a single-file example)
///  *********************************************
///
/// What the service needs here: Android, and the notification permission
/// (Android 13+ hides the service's notification without it). The service's
/// own permissions (FOREGROUND_SERVICE and the one of its type) are declared in
/// the manifest: the system grants them at install.
class _StatusCard extends StatelessWidget {
  final bool android, allowed, downloading;

  const _StatusCard({
    required this.android,
    required this.allowed,
    required this.downloading,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chip(String label, bool on) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: on ? 0.24 : 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            on ? Icons.check_circle : Icons.remove_circle_outline,
            size: 16,
            color: Colors.white.withValues(alpha: on ? 1 : 0.6),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: Colors.white.withValues(alpha: on ? 1 : 0.6),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(colors: [mainColor, Color(0xFFC2188E)]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            android
                ? 'Android keeps the download alive with a foreground service'
                : 'Foreground services exist only on Android: here every call does nothing',
            style: theme.textTheme.titleSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip('Foreground service', android),
              chip('Data sync type', android),
              chip('Visible notification', android && allowed),
              chip('Downloading', downloading),
            ],
          ),
          if (android && !allowed) ...[
            const SizedBox(height: 12),
            Text(
              'Without the notification permission the service runs, but Android 13+ hides '
              'its notification.',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white),
            ),
          ],
        ],
      ),
    );
  }
}

/// A section title between two divider lines.
class _SectionDivisor extends StatelessWidget {
  final String title;

  const _SectionDivisor(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          const Expanded(child: Divider(thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          const Expanded(child: Divider(thickness: 1)),
        ],
      ),
    );
  }
}

/// A full-width button matching the example's style.
class _WideButton extends StatelessWidget {
  final String label;
  final Color? backgroundColor;
  final Color? labelColor;
  final bool enabled;
  final VoidCallback? onPressed;

  const _WideButton(
    this.label, {
    this.backgroundColor,
    this.labelColor,
    this.enabled = true,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor ?? Colors.grey.shade200,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        onPressed: enabled ? onPressed : null,
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: enabled
                ? (labelColor ?? Colors.black87)
                : Colors.grey.shade500,
          ),
        ),
      ),
    );
  }
}

///  *********************************************
///     NOTIFICATION DETAILS PAGE
///  *********************************************
///
/// Opened when a notification is tapped, as in the original complete example: the
/// big picture faded at the top, the large icon in a yellow ring, the title with
/// the date, the body and, at the base, the payload and the received action.
class NotificationPage extends StatelessWidget {
  final ReceivedAction action;

  const NotificationPage({super.key, required this.action});

  @override
  Widget build(BuildContext context) {
    final mediaQueryData = MediaQuery.of(context);
    final themeData = Theme.of(context);

    ImageProvider? largeIcon = action.largeIconImage;
    final ImageProvider? bigPicture = action.bigPictureImage;
    if (largeIcon == bigPicture) largeIcon = null;

    final double maxSize = max(
      mediaQueryData.size.width,
      mediaQueryData.size.height,
    );

    final DateTime? date = action.displayedDate ?? action.createdDate;
    final String? dateText = date == null
        ? null
        : AwesomeDateUtils.parseDateToString(
            // The plugin's dates hold UTC time.
            AwesomeDateUtils.utcToLocal(date),
            format: 'dd/MM/yyyy HH:mm',
          );

    final Map<String, String?> payload = action.payload ?? {};
    final TextStyle? onSurface = themeData.textTheme.bodyMedium?.copyWith(
      color: themeData.colorScheme.onSurface,
    );

    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: bigPicture == null
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: Stack(
          children: <Widget>[
            ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                Stack(
                  children: <Widget>[
                    // The big picture fading out, or a soft shade.
                    if (bigPicture == null)
                      Container(
                        height: mediaQueryData.padding.top + 120,
                        width: mediaQueryData.size.width,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.black12, Colors.transparent],
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        height: maxSize * 0.4 + mediaQueryData.padding.top,
                        width: mediaQueryData.size.width,
                        child: ShaderMask(
                          shaderCallback: (rect) =>
                              const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black,
                                  Colors.black,
                                  Colors.transparent,
                                ],
                                stops: [0.0, 0.75, 0.98],
                              ).createShader(
                                Rect.fromLTRB(0, 0, rect.width, rect.height),
                              ),
                          blendMode: BlendMode.dstIn,
                          child: Image(
                            image: bigPicture,
                            width: mediaQueryData.size.width,
                            // 4 pixels short: no seam under the mask while
                            // the page slides.
                            height:
                                maxSize * 0.4 + mediaQueryData.padding.top - 4,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) =>
                                const SizedBox(),
                          ),
                        ),
                      ),

                    // The large icon in its yellow ring.
                    if (largeIcon != null)
                      Positioned(
                        left: bigPicture == null
                            ? mediaQueryData.size.width / 2 - maxSize * 0.08
                            : 20,
                        top:
                            mediaQueryData.padding.top +
                            (bigPicture == null ? 32 : maxSize * 0.25),
                        child: CircleAvatar(
                          radius: maxSize * 0.08,
                          backgroundColor: const Color(0xffFDCF09),
                          child: CircleAvatar(
                            radius: maxSize * 0.075,
                            backgroundColor: Colors.white,
                            backgroundImage: largeIcon,
                          ),
                        ),
                      ),

                    // The title and when it was shown.
                    Container(
                      width: mediaQueryData.size.width,
                      padding: EdgeInsets.only(
                        left: 20,
                        right: 20,
                        bottom: 12,
                        top: bigPicture == null
                            ? (largeIcon == null
                                  ? mediaQueryData.padding.top + 72
                                  : mediaQueryData.padding.top +
                                        maxSize * 0.16 +
                                        52)
                            : maxSize * 0.48,
                      ),
                      child: RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  action.titleWithoutHtml ??
                                  (action.bodyWithoutHtml ?? ''),
                              style: TextStyle(
                                fontSize: (action.title?.isEmpty ?? true)
                                    ? 24
                                    : 32,
                                height: 1.2,
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (dateText != null)
                              TextSpan(
                                text: '\n$dateText',
                                style: themeData.textTheme.titleSmall?.copyWith(
                                  color: Colors.black26,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                // The body, when the title took the top.
                if (!(action.title?.isEmpty ?? true) &&
                    !(action.body?.isEmpty ?? true))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    child: Text(
                      action.bodyWithoutHtml ?? '',
                      style: themeData.textTheme.bodyMedium,
                    ),
                  ),

                // The payload and everything the action received.
                Container(
                  width: mediaQueryData.size.width,
                  color: themeData.disabledColor,
                  padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (action.buttonKeyPressed.isNotEmpty) ...[
                        Text(
                          'Button pressed:',
                          style: themeData.textTheme.titleMedium?.copyWith(
                            color: themeData.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          action.buttonKeyInput.isEmpty
                              ? action.buttonKeyPressed
                              : '${action.buttonKeyPressed}: '
                                    '${action.buttonKeyInput}',
                          style: onSurface,
                        ),
                        const SizedBox(height: 24),
                      ],
                      Text(
                        'Payload:',
                        style: themeData.textTheme.titleMedium?.copyWith(
                          color: themeData.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        payload.isEmpty
                            ? '(empty)'
                            : payload.entries
                                  .map((e) => '${e.key}: ${e.value}')
                                  .join('\n'),
                        style: onSurface,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'ReceivedAction details:',
                        style: themeData.textTheme.titleMedium?.copyWith(
                          color: themeData.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        action.toString(),
                        style: themeData.textTheme.bodySmall?.copyWith(
                          color: themeData.colorScheme.onSurface,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // The rounded back button.
            Positioned(
              top: mediaQueryData.padding.top + 12,
              left: 12,
              child: Container(
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black26,
                      spreadRadius: 4,
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: IconButton(
                  alignment: Alignment.center,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
