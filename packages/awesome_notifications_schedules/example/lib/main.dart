// Minimal, self-contained Awesome Notifications *scheduling* example.
//
// Copy this file into your app's `lib/main.dart`, add `awesome_notifications`
// and `awesome_notifications_schedules` to your pubspec.yaml and run. It covers
// the essentials: initialize, request permission, schedule a notification (by
// time interval or calendar date, one-shot or repeating), preview the next fire
// date, list/cancel schedules, and open a details page when the user taps a
// delivered notification.
//
// Scheduling is attached to a normal `createNotification` call through the
// `extensions:` slot — there is no separate scheduling entry point. The native
// scheduling decorator (installed automatically by this package) intercepts the
// build and registers the delayed delivery; the core stays scheduling-agnostic.
import 'dart:math' show max;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

const String channelKey = 'scheduled_channel';
const Color mainColor = Color(0xFF9D50DD);

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialize with at least one channel. Keep the Future so the UI can wait
  //    for it: creating a notification before initialize completes can fail.
  final Future<bool> awesomeNotificationsInitialization =
      NotificationController.initializeLocalNotifications();

  runApp(
    MyApp(
      awesomeNotificationsInitialization: awesomeNotificationsInitialization,
    ),
  );
}

///  *********************************************
///     NOTIFICATION CONTROLLER
///  *********************************************
///
/// Keeps all the Awesome Notifications calls in one place so the widgets stay
/// focused on the UI.
class NotificationController {
  // The scheduling decorator's management API (list / cancel / next-date).
  static final AwesomeNotificationsSchedules _schedules =
      AwesomeNotificationsSchedules();

  // Lets the (static) action listener open a page from anywhere.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  // Lets the (static) event listeners show snackbars from anywhere.
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  ///  *********************************************
  ///     INITIALIZATION
  ///  *********************************************
  static Future<bool> initializeLocalNotifications() {
    return AwesomeNotifications().initialize(
      // The status bar icon: a white glyph on transparent (Android draws only
      // its alpha). Without it, the full-color app icon shows as a square.
      'resource://drawable/res_notification_icon',
      [
        NotificationChannel(
          channelKey: channelKey,
          channelName: 'Scheduled notifications',
          channelDescription: 'Notifications delivered on a schedule',
          defaultColor: mainColor,
          ledColor: mainColor,
          importance: NotificationImportance.High,
        ),
      ],
      debug: true,
    );
  }

  ///  *********************************************
  ///     EVENT LISTENERS
  ///  *********************************************
  ///  Notification events are only delivered after this is called.
  static Future<void> startListeningNotificationEvents() {
    return AwesomeNotifications().setListeners(
      onActionReceivedMethod: onActionReceivedMethod,
      onNotificationCreatedMethod: onNotificationCreatedMethod,
      onNotificationDisplayedMethod: onNotificationDisplayedMethod,
      onDismissActionReceivedMethod: onDismissActionReceivedMethod,
    );
  }

  /// If the app was launched by tapping a notification (killed state), the tap
  /// is not delivered to [onActionReceivedMethod] (no listener existed yet):
  /// it is retrieved here instead, and opens the details page.
  static Future<void> handleInitialAction() async {
    final ReceivedAction? action = await AwesomeNotifications()
        .getInitialNotificationAction(removeFromActionEvents: true);
    debugPrint('getInitialNotificationAction -> '
        '${action == null ? 'null (no launch action)' : 'id=${action.id} '
            'channelKey=${action.channelKey} '
            'buttonKeyPressed=${action.buttonKeyPressed}'}');
    if (action == null) return;
    _openNotificationPage(action);
  }

  // Opens the details page for a tap on the notification itself.
  static void _openNotificationPage(ReceivedAction action) {
    if (action.actionType != ActionType.Default ||
        action.buttonKeyPressed.isNotEmpty) {
      return;
    }
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
      (route) => route.isFirst,
    );
  }

  // Listeners must be static / top-level and annotated with vm:entry-point.

  @pragma('vm:entry-point')
  static Future<void> onNotificationCreatedMethod(
      ReceivedNotification received) async {
    debugPrint('onNotificationCreatedMethod -> id=${received.id} '
        'created=${received.createdLifeCycle?.name} '
        'displayed=${received.displayedLifeCycle?.name}');
    _showEventSnackBar('Created #${received.id}', Colors.green);
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationDisplayedMethod(
      ReceivedNotification received) async {
    debugPrint('onNotificationDisplayedMethod -> id=${received.id} '
        'created=${received.createdLifeCycle?.name} '
        'displayed=${received.displayedLifeCycle?.name}');
    _showEventSnackBar('Displayed #${received.id}', Colors.blue);
  }

  @pragma('vm:entry-point')
  static Future<void> onActionReceivedMethod(ReceivedAction action) async {
    debugPrint('onActionReceivedMethod -> id=${action.id} '
        'created=${action.createdLifeCycle?.name} '
        'displayed=${action.displayedLifeCycle?.name} '
        'button=${action.buttonKeyPressed} '
        'action=${action.actionLifeCycle?.name}');
    _showEventSnackBar('Action #${action.id}', Colors.orange);
    // Open the details page when the user taps the notification.
    _openNotificationPage(action);
  }

  @pragma('vm:entry-point')
  static Future<void> onDismissActionReceivedMethod(
      ReceivedAction action) async {
    debugPrint('onDismissActionReceivedMethod -> id=${action.id} '
        'created=${action.createdLifeCycle?.name} '
        'displayed=${action.displayedLifeCycle?.name} '
        'dismissed=${action.dismissedLifeCycle?.name}');
    _showEventSnackBar('Dismissed #${action.id}', Colors.red);
  }

  // Shows a notification event as a colored snackbar.
  static void _showEventSnackBar(String message, Color color) {
    scaffoldMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  /// Checks the permission before each notification (as the 0.12.1 example):
  /// asks for it, with the rationale first, when it isn't granted yet.
  static Future<bool> _ensureAllowed() async {
    if (await AwesomeNotifications().isNotificationAllowed()) return true;
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return false;
    return requestPermission(context);
  }

  ///  *********************************************
  ///     REQUESTING PERMISSIONS
  ///  *********************************************
  ///
  /// Shows a short rationale before the system permission prompt.
  static Future<bool> requestPermission(BuildContext context) async {
    final userAuthorized = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Get Notified!'),
        content: const Text(
          'Allow Awesome Notifications to send you beautiful notifications!',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Deny', style: TextStyle(color: Colors.red)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Allow', style: TextStyle(color: mainColor)),
          ),
        ],
      ),
    );

    if (userAuthorized != true) return false;
    final allowed =
        await AwesomeNotifications().requestPermissionToSendNotifications();
    if (!allowed) {
      _showEventSnackBar(
        'Notifications are blocked: allow them in the settings of the system '
        'or of the browser',
        Colors.red,
      );
    }
    return allowed;
  }

  // Precise schedules (preciseAlarm: true, the default) need the exact alarms
  // permission on Android 12 and later.
  static Future<bool> isPreciseAlarmAllowed() async {
    final allowed = await AwesomeNotifications().checkPermissionList(
      permissions: [NotificationPermission.PreciseAlarms],
    );
    return allowed.contains(NotificationPermission.PreciseAlarms);
  }

  static Future<bool> requestPreciseAlarm() {
    return AwesomeNotifications().requestPermissionToSendNotifications(
      permissions: [NotificationPermission.PreciseAlarms],
      openSettingsWhenDenied: true,
    );
  }

  ///  *********************************************
  ///     SCHEDULE — TIME INTERVAL
  ///  *********************************************
  // Fires once, a fixed number of seconds after being scheduled.
  static Future<void> scheduleInterval() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 101,
        channelKey: channelKey,
        title: 'Interval schedule',
        body: 'Delivered ~10 seconds after scheduling.',
        payload: {'uuid': 'interval-once'},
      ),
      extensions: [
        NotificationInterval(
          interval: const Duration(seconds: 10),
          allowWhileIdle: true,
        ),
      ],
    );
  }

  // Repeats every minute (60s is the platform minimum for a repeating interval).
  static Future<void> scheduleIntervalRepeating() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 102,
        channelKey: channelKey,
        title: 'Repeating interval',
        body: 'Repeats every 60 seconds.',
        payload: {'uuid': 'interval-repeat'},
      ),
      extensions: [
        NotificationInterval(
          interval: const Duration(seconds: 60),
          repeats: true,
          allowWhileIdle: true,
        ),
      ],
    );
  }

  ///  *********************************************
  ///     SCHEDULE — CALENDAR DATE
  ///  *********************************************
  // Fires once at a specific clock time (here, 15 seconds from now).
  static Future<void> scheduleCalendarOnce() async {
    if (!await _ensureAllowed()) return;
    final DateTime when = DateTime.now().add(const Duration(seconds: 15));
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 111,
        channelKey: channelKey,
        title: 'Calendar schedule',
        body: 'Delivered at '
            '${_two(when.hour)}:${_two(when.minute)}:${_two(when.second)}.',
        payload: {'uuid': 'calendar-once'},
      ),
      extensions: [
        NotificationCalendar(
          hour: when.hour,
          minute: when.minute,
          second: when.second,
          allowWhileIdle: true,
        ),
      ],
    );
  }

  // Repeats every day at 09:00:00.
  static Future<void> scheduleCalendarDaily() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 112,
        channelKey: channelKey,
        title: 'Daily reminder',
        body: 'Repeats every day at 09:00.',
        payload: {'uuid': 'calendar-daily'},
      ),
      extensions: [
        NotificationCalendar(
          hour: 9,
          minute: 0,
          second: 0,
          repeats: true,
          allowWhileIdle: true,
        ),
      ],
    );
  }

  ///  *********************************************
  ///     SCHEDULE — CRONTAB
  ///  *********************************************
  // Repeats every minute, at second 0 (a crontab expression).
  static Future<void> scheduleCrontabEveryMinute() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 121,
        channelKey: channelKey,
        title: 'Crontab schedule',
        body: 'Repeats every minute, at second 0.',
        payload: {'uuid': 'crontab-minutely'},
      ),
      extensions: [
        NotificationAndroidCrontab(
          crontabExpression: CronHelper().minutely(initialSecond: 0),
          repeats: true,
          allowWhileIdle: true,
        ),
      ],
    );
  }

  // Fires at two precise dates: 10 and 20 seconds from now (crontab dates
  // are UTC).
  static Future<void> scheduleCrontabPreciseDates() async {
    if (!await _ensureAllowed()) return;
    final DateTime now = DateTime.now().toUtc();
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 122,
        channelKey: channelKey,
        title: 'Precise dates',
        body: 'Delivered ~10 and ~20 seconds after scheduling.',
        payload: {'uuid': 'crontab-precise'},
      ),
      extensions: [
        NotificationAndroidCrontab(
          preciseSchedules: [
            now.add(const Duration(seconds: 10)),
            now.add(const Duration(seconds: 20)),
          ],
          repeats: true,
          allowWhileIdle: true,
        ),
      ],
    );
  }

  ///  *********************************************
  ///     SCHEDULE — WITH BIG PICTURE
  ///  *********************************************
  // A scheduled notification carrying a big picture + large icon, so tapping the
  // delivered notification opens the styled details page.
  static const String _networkImage =
      'https://media.wired.com/photos/598e35994ab8482c0d6946e0/master/w_2560%2Cc_limit/phonepicutres-TA.jpg';
  static const String _largeIcon =
      'https://image.freepik.com/vetores-gratis/modelo-de-logotipo-de-restaurante-retro_23-2148451519.jpg';

  static Future<void> scheduleWithBigPicture() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 121,
        channelKey: channelKey,
        title: 'Scheduled big picture',
        body: 'Delivered in 10 seconds — tap it to open the details page.',
        notificationLayout: NotificationLayout.BigPicture,
        bigPicture: _networkImage,
        largeIcon: _largeIcon,
        roundedLargeIcon: true,
        payload: {'uuid': 'calendar-bigpicture'},
      ),
      extensions: [
        NotificationInterval(
          interval: const Duration(seconds: 10),
          allowWhileIdle: true,
        ),
      ],
    );
  }

  ///  *********************************************
  ///     INSPECT SCHEDULES
  ///  *********************************************
  // Previews the next fire date of a schedule without creating a notification.
  static Future<void> previewNextDate() async {
    final DateTime? next = await _schedules.getNextDate(
      NotificationCalendar(hour: 9, minute: 0, second: 0, repeats: true),
    );
    _showEventSnackBar(
      next == null ? 'No upcoming date' : 'Next fire date: $next',
      mainColor,
    );
  }

  // Lists the currently pending scheduled notifications.
  static Future<void> listScheduled() async {
    final List<NotificationModel> scheduled =
        await _schedules.listScheduledNotifications();
    _showEventSnackBar('${scheduled.length} scheduled notification(s)', mainColor);
  }

  ///  *********************************************
  ///     DISMISS / CANCEL
  ///  *********************************************
  // Dismiss removes the notifications from the status bar (keeps any schedule).
  static Future<void> dismissNotifications() {
    return AwesomeNotifications().dismissAllNotifications();
  }

  // Cancels every pending schedule (leaves any already-displayed notification).
  static Future<void> cancelAllSchedules() {
    return _schedules.cancelAllSchedules();
  }

  // Cancel removes the notifications AND cancels their schedule.
  static Future<void> cancelNotifications() {
    return AwesomeNotifications().cancelAll();
  }

  // Zero-pads a clock component for display.
  static String _two(int value) => value.toString().padLeft(2, '0');
}

///  *********************************************
///     MAIN WIDGET
///  *********************************************
///
class MyApp extends StatelessWidget {
  final Future<bool> awesomeNotificationsInitialization;

  const MyApp({super.key, required this.awesomeNotificationsInitialization});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Awesome Notifications - Schedules Example',
      navigatorKey: NotificationController.navigatorKey,
      scaffoldMessengerKey: NotificationController.scaffoldMessengerKey,
      theme: ThemeData(
        colorSchemeSeed: mainColor,
        useMaterial3: true,
      ),
      // Show a simple splash until the plugin finished initializing.
      home: FutureBuilder<bool>(
        future: awesomeNotificationsInitialization,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const _SplashScreen();
          }
          return const HomePage();
        },
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: mainColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule, size: 72, color: Colors.white),
            SizedBox(height: 24),
            CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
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
  bool _preciseAlarms = false;
  String? _timeZone;
  int? _scheduledCount;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationController.startListeningNotificationEvents();
    // Handle a notification tap that launched the app from a killed state.
    NotificationController.handleInitialAction();
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The permissions may change in the system settings while the app is away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  // Reads the permissions, the time zone and the pending schedules.
  Future<void> _refresh() async {
    final allowed = await AwesomeNotifications().isNotificationAllowed();
    final precise = await NotificationController.isPreciseAlarmAllowed();
    final timeZone = await AwesomeNotifications().getLocalTimeZoneIdentifier();
    final scheduled =
        await AwesomeNotificationsSchedules().listScheduledNotifications();
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _preciseAlarms = precise;
      _timeZone = timeZone;
      _scheduledCount = scheduled.length;
    });
  }

  // Runs [action], then refreshes the status card.
  VoidCallback _run(Future<void> Function() action) => () async {
        await action();
        await _refresh();
      };

  Future<void> _requestPermission() async {
    await NotificationController.requestPermission(context);
    await _refresh();
  }

  Future<void> _requestPreciseAlarm() async {
    await NotificationController.requestPreciseAlarm();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Awesome Schedules Example'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          const _SectionDivisor('Permission'),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _allowed
                    ? Icons.notifications_active
                    : Icons.notifications_off,
                color: mainColor,
              ),
              const SizedBox(width: 8),
              Text(_allowed
                  ? 'Notifications are allowed.'
                  : 'Notifications are not allowed yet.'),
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
          _StatusCard(
            notificationsAllowed: _allowed,
            preciseAlarms: _preciseAlarms,
            timeZone: _timeZone,
            scheduledCount: _scheduledCount,
            onAllowPreciseAlarms: _requestPreciseAlarm,
          ),
          const _SectionDivisor('Time interval'),
          _WideButton(
            'Schedule in 10 seconds',
            onPressed: _run(NotificationController.scheduleInterval),
          ),
          _WideButton(
            'Repeat every 60 seconds',
            onPressed: _run(NotificationController.scheduleIntervalRepeating),
          ),
          const _SectionDivisor('Calendar date'),
          _WideButton(
            'Schedule in 15 seconds',
            onPressed: _run(NotificationController.scheduleCalendarOnce),
          ),
          _WideButton(
            'Daily at 09:00',
            onPressed: _run(NotificationController.scheduleCalendarDaily),
          ),
          const _SectionDivisor('Crontab'),
          _WideButton(
            'Every minute (crontab)',
            onPressed: _run(NotificationController.scheduleCrontabEveryMinute),
          ),
          _WideButton(
            'Precise dates (10s and 20s)',
            onPressed: _run(NotificationController.scheduleCrontabPreciseDates),
          ),
          const _SectionDivisor('With big picture'),
          _WideButton(
            'Scheduled big picture (10s)',
            onPressed: _run(NotificationController.scheduleWithBigPicture),
          ),
          const _SectionDivisor('Inspect schedules'),
          _WideButton(
            'Preview next fire date',
            onPressed: _run(NotificationController.previewNextDate),
          ),
          _WideButton(
            'List scheduled notifications',
            onPressed: _run(NotificationController.listScheduled),
          ),
          const _SectionDivisor('Dismiss vs Cancel'),
          Text(
            'Dismiss only removes notifications from the status bar. '
            'Cancel schedules removes pending schedules. '
            'Cancel does both.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _WideButton(
            'Dismiss notifications',
            onPressed: _run(NotificationController.dismissNotifications),
          ),
          _WideButton(
            'Cancel all schedules',
            onPressed: _run(NotificationController.cancelAllSchedules),
          ),
          _WideButton(
            'Cancel notifications',
            onPressed: _run(NotificationController.cancelNotifications),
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
/// The schedules' status: the permissions they depend on, the device time zone
/// they use by default and how many are pending.
class _StatusCard extends StatelessWidget {
  final bool notificationsAllowed;
  final bool preciseAlarms;
  final String? timeZone;
  final int? scheduledCount;
  final VoidCallback onAllowPreciseAlarms;

  const _StatusCard({
    required this.notificationsAllowed,
    required this.preciseAlarms,
    required this.timeZone,
    required this.scheduledCount,
    required this.onAllowPreciseAlarms,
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
        gradient: LinearGradient(
          colors: [mainColor, Color.lerp(mainColor, Colors.black, 0.4)!],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Time zone: ${timeZone ?? '…'}',
            style: theme.textTheme.titleSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            '${scheduledCount ?? '…'} pending schedule(s)',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip('Notifications', notificationsAllowed),
              chip('Precise alarms', preciseAlarms),
            ],
          ),
          if (!preciseAlarms) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onAllowPreciseAlarms,
              child: const Text('Allow precise alarms'),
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
            color: enabled ? (labelColor ?? Colors.black87) : Colors.grey.shade500,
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
