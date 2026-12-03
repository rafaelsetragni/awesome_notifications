// Awesome Live: the awesome_notifications_live_activities example.
//
// Three live activities, each one notification with a `liveActivity` block:
// a delivery (segmented progress, countdown, Track / Cancel), a match (two
// metrics, a running clock, goal buttons that update it from the Lock
// Screen) and a focus timer (countdown only). iOS shows them as Live
// Activities (Lock Screen, Dynamic Island), Android 16+ as Live Updates
// (status bar chip), and macOS, Windows, Linux and Web as their notification,
// updated in place.
//
// Each activity keeps its state in the notification's payload, so a button
// pressed with the app in the background still knows what to send next.
import 'dart:async';
import 'dart:math' show max;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_live_activities/awesome_notifications_live_activities.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

const _channel = 'live_activities';
const _purple = Color(0xFF7B0AC4);
const _pink = Color(0xFFC2188E);

const _deliveryId = 400;
const _matchId = 401;
const _focusId = 402;

/// What every screen shows at the bottom: actions, statuses and tokens.
final _log = ValueNotifier<List<String>>([]);

void _add(String line) {
  final time = TimeOfDay.now();
  final stamp = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  _log.value = ['$stamp  $line', ..._log.value].take(30).toList();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AwesomeNotifications().initialize('resource://drawable/res_notification_icon', [
    NotificationChannel(
      channelKey: _channel,
      channelName: 'Live activities',
      channelDescription: 'Deliveries, matches and timers that update in place',
      defaultColor: _purple,
      importance: NotificationImportance.High,
    ),
  ]);
  await AwesomeNotifications().setListeners(onActionReceivedMethod: onAction);
  runApp(const LiveApp());
}

/// Every press of an activity's button, and every tap on one.
@pragma('vm:entry-point')
Future<void> onAction(ReceivedAction action) async {
  final payload = action.payload ?? const {};
  final key = action.buttonKeyPressed;
  _add(
    'action ${key.isEmpty ? 'tap' : key} on ${AwesomeNotificationsLiveActivities.activityIdOf(action)}',
  );
  switch (payload['demo']) {
    case 'delivery':
      if (key == 'TRACK') await Delivery.advance(Delivery.stepOf(payload));
      if (key == 'CANCEL') await Delivery.cancel();
    case 'match':
      if (key == 'GOAL_HOME' || key == 'GOAL_AWAY') {
        await Match.goal(Match.fromPayload(payload), home: key == 'GOAL_HOME');
      }
    case 'focus':
      if (key == 'PLUS_5') await Focus.extend(Focus.endOf(payload));
      if (key == 'STOP') await Focus.stop();
  }
  // A tap on the notification (not on its buttons) opens its details page.
  if (_isTap(action)) _openNotificationPage(action);
}

bool _isTap(ReceivedAction action) => action.actionType == ActionType.Default && action.buttonKeyPressed.isEmpty;

void _openNotificationPage(ReceivedAction action) {
  LiveApp.navigatorKey.currentState?.pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
    (route) => route.isFirst,
  );
}

/// If the app was launched by tapping a notification (killed state), the tap
/// is not delivered to [onAction]: it is retrieved here instead.
Future<void> _handleInitialAction() async {
  final action = await AwesomeNotifications().getInitialNotificationAction(removeFromActionEvents: true);
  if (action == null || !_isTap(action)) return;
  _openNotificationPage(action);
}

// ---------------------------------------------------------------------------
// The three activities
// ---------------------------------------------------------------------------

/// A food delivery in five steps, on a three-part road: the store, the ride,
/// the door.
abstract final class Delivery {
  static const _steps = [
    ('Order received', 'The restaurant is preparing it', 8.0),
    ('Picked up', 'Your courier left the restaurant', 30.0),
    ('On the way', 'Riding to you', 60.0),
    ('Almost there', 'Your courier is around the corner', 88.0),
    ('Delivered', 'Enjoy your meal', 100.0),
  ];
  static const _minutesLeft = [25, 18, 10, 2, 0];

  /// The stage, in a few characters: the clock already tells the time.
  static const _stages = ['Cooking', 'Picked up', 'On way', 'Nearby', 'Here!'];

  static int stepOf(Map<String, String?> payload) => int.tryParse(payload['step'] ?? '') ?? 0;

  static Future<void> start() => _post(0);

  /// The next step; the last one ends the activity.
  static Future<void> advance(int step) => _post((step + 1).clamp(0, _steps.length - 1));

  static Future<void> cancel() => _post(-1);

  static Future<void> _post(int step) async {
    final cancelled = step < 0;
    final last = step == _steps.length - 1;
    final (title, body, progress) = cancelled
        ? ('Order cancelled', 'No charge was made', 0.0)
        : _steps[step];
    final minutes = cancelled ? 0 : _minutesLeft[step];
    await _postActivity(
      content: NotificationContent(
        id: _deliveryId,
        channelKey: _channel,
        title: title,
        body: body,
        progress: progress,
        largeIcon: 'https://picsum.photos/id/1080/256/256',
        payload: {'demo': 'delivery', 'step': '$step'},
      ),
      actionButtons: cancelled || last
          ? null
          : [
              NotificationActionButton(
                key: 'TRACK',
                label: 'Next step',
                actionType: ActionType.SilentAction,
                autoDismissible: false,
              ),
              NotificationActionButton(
                key: 'CANCEL',
                label: 'Cancel order',
                actionType: ActionType.SilentAction,
                isDangerousOption: true,
                autoDismissible: false,
              ),
            ],
      activity: NotificationLiveActivity(
        activityId: 'delivery',
        state: cancelled || last ? LiveActivityState.ended : LiveActivityState.active,
        shortText: cancelled ? 'Cancelled' : _stages[step],
        accentColor: _pink,
        progress: const LiveActivityProgress(
          segments: [
            LiveActivitySegment(25, color: Color(0xFFFFB300)),
            LiveActivitySegment(60, color: _pink),
            LiveActivitySegment(15, color: Color(0xFF43A047)),
          ],
          points: [
            LiveActivityPoint(25, color: Color(0xFFFFB300)),
            LiveActivityPoint(85, color: Color(0xFF43A047)),
          ],
        ),
        timer: cancelled || last
            ? null
            : LiveActivityTimer.countDown(end: DateTime.now().add(Duration(minutes: minutes))),
        // Delivered: a minute on the Lock Screen, then gone.
        dismissal: last
            ? LiveActivityDismissal.at(DateTime.now().add(const Duration(minutes: 1)))
            : LiveActivityDismissal.immediate,
        alert: last,
      ),
    );
    _add(cancelled ? 'delivery cancelled' : 'delivery: $title');
  }
}

/// A match, drawn as a scoreboard (the versus layout): each team's logo,
/// name and score, the half and the clock running by itself between them,
/// the latest play below. Goals come from the app or straight from the
/// activity's buttons.
class Match {
  final int home, away;
  final DateTime kickOff;

  const Match(this.home, this.away, this.kickOff);

  static Match fromPayload(Map<String, String?> payload) => Match(
    int.tryParse(payload['home'] ?? '') ?? 0,
    int.tryParse(payload['away'] ?? '') ?? 0,
    DateTime.fromMillisecondsSinceEpoch(int.tryParse(payload['kickOff'] ?? '') ?? 0),
  );

  static Future<void> start() => _post(Match(0, 0, DateTime.now()));

  static Future<void> goal(Match match, {required bool home}) => _post(
    Match(match.home + (home ? 1 : 0), match.away + (home ? 0 : 1), match.kickOff),
    alert: true,
    play: home ? 'Goal! The Lions finish a quick counterattack' : 'Goal! The Eagles head in a corner',
  );

  static Future<void> finish(Match match) => _post(match, ended: true);

  static Future<void> _post(Match m, {bool alert = false, bool ended = false, String? play}) async {
    await _postActivity(
      content: NotificationContent(
        id: _matchId,
        channelKey: _channel,
        title: ended ? 'Full time' : 'Lions vs Eagles',
        body: ended
            ? (m.home == m.away ? 'A draw' : '${m.home > m.away ? 'Lions' : 'Eagles'} win')
            : play ?? 'Kick off! The Lions start with the ball',
        // The player of the latest play.
        largeIcon: 'https://picsum.photos/id/64/128/128',
        payload: {
          'demo': 'match',
          'home': '${m.home}',
          'away': '${m.away}',
          'kickOff': '${m.kickOff.millisecondsSinceEpoch}',
        },
      ),
      actionButtons: ended
          ? null
          : [
              NotificationActionButton(
                key: 'GOAL_HOME',
                label: 'Goal Lions',
                actionType: ActionType.SilentAction,
                autoDismissible: false,
              ),
              NotificationActionButton(
                key: 'GOAL_AWAY',
                label: 'Goal Eagles',
                actionType: ActionType.SilentAction,
                autoDismissible: false,
              ),
            ],
      activity: NotificationLiveActivity(
        activityId: 'match',
        state: ended ? LiveActivityState.ended : LiveActivityState.active,
        layout: LiveActivityLayout.versus,
        // Android 16+: the scoreboard (the package's own layout) instead of a
        // Live Update, which draws only the system's styles (no scoreboard).
        androidLiveUpdate: false,
        metrics: [
          LiveActivityMetric(
            label: 'LIO',
            value: '${m.home}',
            image: 'https://picsum.photos/id/1074/128/128',
          ),
          LiveActivityMetric(
            label: 'EAG',
            value: '${m.away}',
            image: 'https://picsum.photos/id/1024/128/128',
          ),
        ],
        shortText: ended ? 'Final' : '2nd half',
        accentColor: _purple,
        timer: ended ? null : LiveActivityTimer.elapsed(start: m.kickOff),
        alert: alert,
      ),
    );
    _add(ended ? 'match over ${m.home}–${m.away}' : 'match ${m.home}–${m.away}');
  }
}

/// A focus timer: a countdown the system runs, no progress bar.
abstract final class Focus {
  static DateTime endOf(Map<String, String?> payload) =>
      DateTime.fromMillisecondsSinceEpoch(int.tryParse(payload['end'] ?? '') ?? 0);

  static Future<void> start() => _post(DateTime.now().add(const Duration(minutes: 25)));

  static Future<void> extend(DateTime end) =>
      _post((end.isBefore(DateTime.now()) ? DateTime.now() : end).add(const Duration(minutes: 5)));

  static Future<void> stop() async {
    await AwesomeNotificationsLiveActivities().end(
      'focus',
      dismissal: LiveActivityDismissal.immediate,
    );
    _add('focus stopped');
  }

  static Future<void> _post(DateTime end) async {
    final start = DateTime.now();
    await _postActivity(
      content: NotificationContent(
        id: _focusId,
        channelKey: _channel,
        title: 'Deep work',
        body:
            'Focus until ${TimeOfDay.fromDateTime(end).hour.toString().padLeft(2, '0')}:'
            '${TimeOfDay.fromDateTime(end).minute.toString().padLeft(2, '0')}',
        payload: {'demo': 'focus', 'end': '${end.millisecondsSinceEpoch}'},
      ),
      actionButtons: [
        NotificationActionButton(
          key: 'PLUS_5',
          label: '+5 min',
          actionType: ActionType.SilentAction,
          autoDismissible: false,
        ),
        NotificationActionButton(
          key: 'STOP',
          label: 'Stop',
          actionType: ActionType.SilentAction,
          autoDismissible: false,
        ),
      ],
      activity: NotificationLiveActivity(
        activityId: 'focus',
        // The app's own layout: android/app/src/main/res/layout/focus_timer.xml
        // and, on iOS, FocusTimerView in ios/LiveActivityWidget.
        customLayout: 'focus_timer',
        shortText: 'Focus',
        accentColor: const Color(0xFF1E88E5),
        timer: LiveActivityTimer.countDown(start: start, end: end),
        staleAt: end,
      ),
    );
    _add('focus until ${TimeOfDay.fromDateTime(end).format24()}');
  }
}

extension on TimeOfDay {
  String format24() => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

// ---------------------------------------------------------------------------
// UI
// ---------------------------------------------------------------------------

class LiveApp extends StatelessWidget {
  const LiveApp({super.key});

  /// Lets the (top-level) action listener open a page from anywhere.
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Awesome Live',
    navigatorKey: navigatorKey,
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: _purple, useMaterial3: true),
    darkTheme: ThemeData(colorSchemeSeed: _purple, useMaterial3: true, brightness: Brightness.dark),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _live = AwesomeNotificationsLiveActivities();
  final _subscriptions = <StreamSubscription<Object>>[];
  LiveActivityCapabilities? _capabilities;
  bool _allowed = false, _enabled = false;
  List<ActiveLiveActivity> _activities = const [];
  String? _pushToStartToken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscriptions.addAll([
      _live.onStatusChanged.listen((a) {
        _add('${a.activityId} is ${a.status.name}');
        _refresh();
      }),
      _live.onPushToken.listen((t) => _add('push token of ${t.activityId}: ${_short(t.token)}')),
      _live.onPushToStartToken.listen((t) {
        _add('push-to-start token: ${_short(t)}');
        setState(() => _pushToStartToken = t);
      }),
    ]);
    _log.addListener(_refresh);
    // Handle a notification tap that launched the app from a killed state.
    _handleInitialAction();
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _log.removeListener(_refresh);
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  static String _short(String token) => token.length <= 12 ? token : '${token.substring(0, 12)}…';

  Future<void> _refresh() async {
    final capabilities = await _live.capabilities();
    final allowed = await AwesomeNotifications().isNotificationAllowed();
    final enabled = await _live.areEnabled();
    final activities = await _live.activities();
    final token = await _live.pushToStartToken();
    if (!mounted) return;
    setState(() {
      _capabilities = capabilities;
      _allowed = allowed;
      _enabled = enabled;
      _activities = activities;
      _pushToStartToken = token ?? _pushToStartToken;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_allowed &&
        !await AwesomeNotifications().requestPermissionToSendNotifications()) {
      _add('Notifications are blocked: allow them in the settings of the system or of the browser');
    }
    try {
      await action();
    } on Exception catch (e) {
      _add('refused: $e');
    }
    await _refresh();
  }

  ActiveLiveActivity? _activity(String id) =>
      _activities.where((a) => a.activityId == id).firstOrNull;

  Future<void> _requestPermission() async {
    final allowed = await AwesomeNotifications().requestPermissionToSendNotifications();
    if (!allowed) {
      _add('Notifications are blocked: allow them in the settings of the system or of the browser');
    }
    await _refresh();
  }

  /// A demo's description and, while it lives, its activity's status.
  Widget _info(String subtitle, ActiveLiveActivity? activity) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Text(subtitle, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          if (activity != null) ...[
            const SizedBox(height: 4),
            Text(
              activity.status.name,
              style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final delivery = _activity('delivery');
    final match = _activity('match');
    final focus = _activity('focus');
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _purple,
        foregroundColor: Colors.white,
        title: const Text('Awesome Live'),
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
                color: _purple,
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
            backgroundColor: _purple,
            labelColor: Colors.white,
            onPressed: _requestPermission,
          ),
          const SizedBox(height: 16),
          _StatusCard(
            capabilities: _capabilities,
            allowed: _allowed,
            enabled: _enabled,
            pushToStartToken: _pushToStartToken,
            onAllow: () => _run(() async {
              if (!await _live.areEnabled()) await _live.requestPermission();
            }),
          ),
          const _SectionDivisor('Delivery'),
          _info('Segmented progress, countdown, Next step and Cancel buttons', delivery),
          _WideButton(
            delivery == null ? 'Order' : 'Order again',
            onPressed: () => _run(Delivery.start),
          ),
          _WideButton(
            'Next step',
            enabled: delivery?.status == LiveActivityStatus.active,
            onPressed: () => _run(() async => Delivery.advance(await _deliveryStep())),
          ),
          const _SectionDivisor('Match'),
          _info('A scoreboard (versus layout), a running clock, goals from the Lock Screen', match),
          _WideButton('Kick off', onPressed: () => _run(Match.start)),
          _WideButton(
            'Goal Lions',
            enabled: match?.status == LiveActivityStatus.active,
            onPressed: () => _run(() async => Match.goal(await _match(), home: true)),
          ),
          _WideButton(
            'Full time',
            enabled: match?.status == LiveActivityStatus.active,
            onPressed: () => _run(() async => Match.finish(await _match())),
          ),
          const _SectionDivisor('Focus timer'),
          _info('The app\'s own layout (customLayout): a 25 minute countdown', focus),
          _WideButton('Start', onPressed: () => _run(Focus.start)),
          _WideButton(
            'Stop',
            enabled: focus != null,
            onPressed: () => _run(Focus.stop),
          ),
          const _SectionDivisor('All activities'),
          _WideButton(
            'End everything (core cancelAll)',
            onPressed: () => _run(() => AwesomeNotifications().cancelAll()),
          ),
          const _SectionDivisor('Events'),
          for (final line in _log.value)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(line, style: theme.textTheme.bodySmall),
            ),
          if (_log.value.isEmpty)
            Text(
              'Start an activity, then press its buttons from the notification.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<Map<String, String?>> _payloadOf(int id) async => _lastPayload[id] ?? const {};

  Future<int> _deliveryStep() async => Delivery.stepOf(await _payloadOf(_deliveryId));
  Future<Match> _match() async => Match.fromPayload(await _payloadOf(_matchId));
}

/// The last payload posted for each demo, for the app's own buttons. (The
/// activity's buttons read theirs from the action, so they also work when the
/// app was killed.)
final Map<int, Map<String, String?>> _lastPayload = {};

/// Posts an activity and remembers its payload.
Future<bool> _postActivity({
  required NotificationContent content,
  List<NotificationActionButton>? actionButtons,
  required NotificationLiveActivity activity,
}) {
  _lastPayload[content.id!] = content.payload ?? const {};
  return AwesomeNotifications().createNotification(
    content: content,
    actionButtons: actionButtons,
    extensions: [activity],
  );
}

class _StatusCard extends StatelessWidget {
  final LiveActivityCapabilities? capabilities;
  final bool allowed, enabled;
  final String? pushToStartToken;
  final VoidCallback onAllow;

  const _StatusCard({
    required this.capabilities,
    required this.allowed,
    required this.enabled,
    required this.pushToStartToken,
    required this.onAllow,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = capabilities;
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
        gradient: const LinearGradient(colors: [_purple, _pink]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            c?.systemSurface == true
                ? 'This device shows live activities on its own surface'
                : 'This device shows live activities as a notification updated in place',
            style: theme.textTheme.titleSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip('System surface', c?.systemSurface == true),
              chip('Segments', c?.progressSegments == true),
              chip('Metrics', c?.metrics == true),
              chip('Buttons', c?.buttons == true),
              chip('Push', c?.push == true),
            ],
          ),
          // The notification permission has its own button, above the card.
          if (allowed && !enabled) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onAllow,
              child: const Text('Allow live activities'),
            ),
          ],
          if (pushToStartToken != null) ...[
            const SizedBox(height: 12),
            SelectableText(
              'Push-to-start token: $pushToStartToken',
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
