// Minimal, self-contained Awesome Notifications example.
//
// Copy this file into your app's `lib/main.dart`, add `awesome_notifications`
// to your pubspec.yaml and run. It covers the essentials: initialize, request
// permission, create notifications (with every image source, big picture and
// large icon combination), dismiss them, and open a details page when the user
// taps one.
//
// Each add-on package (schedules, localizations, FCM, …) ships its own example
// showing how it combines with this core.
import 'dart:io';
import 'dart:math' show max;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

const String channelKey = 'alerts';
const String badgeChannelKey = 'badges';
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
          channelName: 'Alerts',
          channelDescription: 'Notification tests as alerts',
          defaultColor: mainColor,
          ledColor: mainColor,
          importance: NotificationImportance.High,
        ),
        // Every notification of this channel adds one to the app's badge.
        NotificationChannel(
          channelKey: badgeChannelKey,
          channelName: 'Badges',
          channelDescription: 'Notifications that add to the app badge',
          defaultColor: mainColor,
          importance: NotificationImportance.High,
          channelShowBadge: true,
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
  /// is retrieved here, and opens the details page. It also reaches
  /// [onActionReceivedMethod] once the listeners are set, unless
  /// `removeFromActionEvents: true` is asked before that.
  static Future<void> handleInitialAction() async {
    final ReceivedAction? action = await AwesomeNotifications()
        .getInitialNotificationAction(removeFromActionEvents: false);
    debugPrint(
      'getInitialNotificationAction -> '
      '${action == null ? 'null (no launch action)' : 'id=${action.id} '
                'channelKey=${action.channelKey} '
                'buttonKeyPressed=${action.buttonKeyPressed}'}',
    );
    if (action == null) return;
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
      (route) => route.isFirst,
    );
  }

  // Listeners must be static / top-level and annotated with vm:entry-point.

  @pragma('vm:entry-point')
  static Future<void> onNotificationCreatedMethod(
    ReceivedNotification received,
  ) async {
    _showEventSnackBar('Created #${received.id}', Colors.green);
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationDisplayedMethod(
    ReceivedNotification received,
  ) async {
    _showEventSnackBar('Displayed #${received.id}', Colors.blue);
  }

  @pragma('vm:entry-point')
  static Future<void> onActionReceivedMethod(ReceivedAction action) async {
    debugPrint(
      'onActionReceivedMethod -> id=${action.id} '
      'buttonKeyPressed=${action.buttonKeyPressed} '
      'actionType=${action.actionType?.name} '
      'actionLifeCycle=${action.actionLifeCycle?.name}',
    );
    _showEventSnackBar('Action #${action.id}', Colors.orange);
    // Open the details page when the user taps the notification.
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
      (route) => route.isFirst,
    );
  }

  @pragma('vm:entry-point')
  static Future<void> onDismissActionReceivedMethod(
    ReceivedAction action,
  ) async {
    debugPrint(
      'onDismissActionReceivedMethod -> id=${action.id} '
      'dismissedLifeCycle=${action.dismissedLifeCycle?.name}',
    );
    _showEventSnackBar('Dismissed #${action.id}', Colors.red);
  }

  // Shows a notification event as a colored snackbar.
  static void _showEventSnackBar(
    String message,
    Color color, {
    SnackBarAction? action,
  }) {
    scaffoldMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: action == null ? 2 : 4),
          action: action,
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
  /// Shows a short rationale before the system permission prompt. With
  /// [openSettingsWhenDenied], a permission the user already denied takes
  /// them to the app's notification settings.
  static Future<bool> requestPermission(
    BuildContext context, {
    bool openSettingsWhenDenied = false,
  }) async {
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
    final allowed = await AwesomeNotifications()
        .requestPermissionToSendNotifications(
          openSettingsWhenDenied: openSettingsWhenDenied,
        );
    if (!allowed) {
      _showEventSnackBar(
        'Notifications are blocked: allow them in the settings of the system '
        'or of the browser',
        Colors.red,
        action: kIsWeb
            ? null
            : SnackBarAction(
                label: 'Settings',
                textColor: Colors.white,
                onPressed: openNotificationPage,
              ),
      );
    }
    return allowed;
  }

  ///  *********************************************
  ///     CREATE — BASIC (text only)
  ///  *********************************************
  // Title + body.
  static Future<void> createTitleAndBody() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 1,
        channelKey: channelKey,
        title: 'Simple notification',
        body: 'Notification with a title and a body.',
        payload: {'uuid': 'uuid-test'},
      ),
    );
  }

  // Title only.
  static Future<void> createTitleOnly() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 2,
        channelKey: channelKey,
        title: 'Notification with a title only',
        payload: {'uuid': 'uuid-test'},
      ),
    );
  }

  // Body only.
  static Future<void> createBodyOnly() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 3,
        channelKey: channelKey,
        body: 'Notification with a body only.',
        payload: {'uuid': 'uuid-test'},
      ),
    );
  }

  // Neither title nor body (only a payload).
  static Future<void> createWithoutTitleAndBody() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 4,
        channelKey: channelKey,
        payload: {'uuid': 'uuid-test'},
      ),
    );
  }

  ///  *********************************************
  ///     CREATE — IMAGES
  ///  *********************************************
  // Every image source (network, asset, file and resource) and the big picture
  // and large icon combinations. The picture is the "Awesome Notifications
  // rocks" image; the large icon is the app's own icon.
  // The network image is pinned to a commit of the plugin repository, so it
  // never expires; the asset is the same image, bundled in assets/images.
  static const String _networkImage =
      'https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/'
      '2f5a5346f36cfea0b8d221062b32a54ae309339f/example/assets/images/awn-rocks-en.jpg';
  static const String _assetImage = 'asset://assets/images/awn-rocks.jpg';
  // resource:// (Android drawable, iOS/macOS asset catalog image).
  static const String _appIconResource = 'resource://drawable/res_app_icon';
  // Only Android, iOS and macOS have resources.
  static bool get hasResources =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);
  // The app's icon: a native resource where there are resources; the web app
  // serves its own; Windows and Linux bundle it as an asset.
  static String get _appIcon => kIsWeb
      ? Uri.base.resolve('icons/Icon-192.png').toString()
      : hasResources
      ? _appIconResource
      : 'asset://assets/images/app_icon.png';

  static const String _longText =
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod '
      'tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim '
      'veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea '
      'commodo consequat.';

  static Future<void> _createBigPicture(
    int id,
    String title,
    String? bigPicture, {
    String body = '$_longText\n\n$_longText',
    String? summary,
    String? largeIcon,
    bool roundedLargeIcon = false,
    bool hideLargeIconOnExpand = false,
    NotificationCategory? category,
    Color? color,
    List<NotificationActionButton>? actionButtons,
  }) async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channelKey,
        title: title,
        body: body,
        summary: summary,
        category: category,
        color: color,
        notificationLayout: NotificationLayout.BigPicture,
        bigPicture: bigPicture,
        largeIcon: largeIcon,
        roundedLargeIcon: roundedLargeIcon,
        hideLargeIconOnExpand: hideLargeIconOnExpand,
        payload: {'uuid': 'uuid-test'},
      ),
      actionButtons: actionButtons,
    );
  }

  // Network image (https://).
  static Future<void> createImageFromNetwork() =>
      _createBigPicture(11, 'Big picture (Network)', _networkImage);

  // Asset image (asset://), bundled with the app (pubspec.yaml assets).
  static Future<void> createImageFromAsset() =>
      _createBigPicture(12, 'Big picture (Asset)', _assetImage);

  // Local file (file://) — download an image to a temp file first, using only
  // dart:io (no extra dependencies), then show it from disk.
  static Future<void> createImageFromFile() async {
    // A browser has no file system: a page can't save the image nor read a
    // file:// path.
    if (kIsWeb) {
      _showEventSnackBar(
        'Files on disk aren\'t available on the web',
        Colors.grey,
      );
      return;
    }
    if (!await _ensureAllowed()) return;
    final filePath = '${Directory.systemTemp.path}/awesome_bigpicture.jpg';
    final request = await HttpClient().getUrl(Uri.parse(_networkImage));
    final response = await request.close();
    final bytes = await response.fold<List<int>>(
      <int>[],
      (buffer, chunk) => buffer..addAll(chunk),
    );
    await File(filePath).writeAsBytes(bytes);
    await _createBigPicture(13, 'Big picture (File)', 'file://$filePath');
  }

  // Resource image (resource://), from the app's native resources: the app's
  // icon, the one image every platform with resources has.
  static Future<void> createImageFromResource() =>
      _createBigPicture(14, 'Big picture (Resource)', _appIconResource);

  // Only a large icon (the app's icon), rounded, beside the text.
  static Future<void> createWithLogo() => _createBigPicture(
    21,
    'Large icon',
    null,
    largeIcon: _appIcon,
    roundedLargeIcon: true,
  );

  // Big picture and large icon, with HTML in the title, summary and body.
  static Future<void> createBigPictureAndLargeIcon() => _createBigPicture(
    22,
    'Big <b>BIG</b> picture title',
    _networkImage,
    summary: 'Summary <i>text</i>',
    body: '$_longText<br><br>$_longText',
    largeIcon: _appIcon,
  );

  // Big picture and large icon, colored, with action buttons.
  static Future<void> createBigPictureWithActionButtons() => _createBigPicture(
    23,
    'Big <b>BIG</b> picture title',
    _networkImage,
    summary: 'Summary <i>text</i>',
    body: '$_longText<br><br>$_longText',
    largeIcon: _appIcon,
    color: Colors.indigoAccent,
    actionButtons: [
      NotificationActionButton(key: 'READ', label: 'Mark as read'),
      NotificationActionButton(
        key: 'REMEMBER',
        label: 'Remember-me later',
        autoDismissible: false,
      ),
    ],
  );

  // A promotion: big picture and large icon, with a reply and a button.
  static Future<void> createBigPictureWithReply() => _createBigPicture(
    24,
    'Big <b>BIG</b> picture title',
    _networkImage,
    summary: 'Summary <i>text</i>',
    body: '$_longText<br><br>$_longText',
    largeIcon: _appIcon,
    category: NotificationCategory.Promo,
    color: Colors.indigoAccent,
    actionButtons: [
      NotificationActionButton(
        key: 'REPLY',
        label: 'Reply',
        requireInputText: true,
      ),
      NotificationActionButton(key: 'REMEMBER', label: 'Remember-me later'),
    ],
  );

  // The large icon leaves once the notification is expanded.
  static Future<void> createBigPictureHidingLargeIcon() => _createBigPicture(
    25,
    'Big <b>BIG</b> picture title',
    _networkImage,
    summary: 'Summary <i>text</i>',
    body: '$_longText<br><br>$_longText',
    largeIcon: _appIcon,
    hideLargeIconOnExpand: true,
    category: NotificationCategory.Promo,
    color: Colors.indigoAccent,
  );

  ///  *********************************************
  ///     CREATE — ACTION BUTTONS
  ///  *********************************************
  // Buttons rendered under the notification. The pressed key (and any typed
  // reply) arrives in the ReceivedAction handled by onActionReceivedMethod.
  static Future<void> createWithActionButtons() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 31,
        channelKey: channelKey,
        title: 'Action buttons',
        body: 'Tap a button below.',
        payload: {'uuid': 'uuid-test'},
      ),
      actionButtons: [
        NotificationActionButton(key: 'ACCEPT', label: 'Accept'),
        NotificationActionButton(
          key: 'REPLY',
          label: 'Reply',
          requireInputText: true,
        ),
        NotificationActionButton(
          key: 'DISMISS',
          label: 'Dismiss',
          actionType: ActionType.DismissAction,
          isDangerousOption: true,
        ),
      ],
    );
  }

  ///  *********************************************
  ///     CREATE — LAYOUTS, ACTION TYPES AND DISPLAY RULES
  ///  *********************************************
  static Future<void> _create(
    int id,
    String title,
    String body, {
    String channel = channelKey,
    NotificationLayout layout = NotificationLayout.Default,
    ActionType actionType = ActionType.Default,
    String? summary,
    String? groupKey,
    double? progress,
    int? badge,
    bool locked = false,
    bool autoDismissible = true,
    bool displayOnForeground = true,
    bool displayOnBackground = true,
  }) async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channel,
        title: title,
        body: body,
        summary: summary,
        groupKey: groupKey,
        notificationLayout: layout,
        actionType: actionType,
        progress: progress,
        badge: badge,
        locked: locked,
        autoDismissible: autoDismissible,
        displayOnForeground: displayOnForeground,
        displayOnBackground: displayOnBackground,
        payload: {'uuid': 'uuid-test'},
      ),
    );
  }

  static Future<void> createBigText() => _create(
    41,
    'Big <b>text</b>',
    'Rock &amp; roll!<br>' +
        ('A <b>long</b> text that the notification shows in <i>full</i> '
                'when expanded. ') *
            4,
    summary: '<i>Summary</i>',
    layout: NotificationLayout.BigText,
  );

  static Future<void> createInbox() => _create(
    42,
    'Inbox',
    'First message\nSecond message\nThird message',
    summary: '3 messages',
    layout: NotificationLayout.Inbox,
  );

  // The same id updates the notification on screen.
  static Future<void> createProgressBar() async {
    for (var progress = 0; progress <= 100; progress += 20) {
      await _create(
        43,
        progress < 100 ? 'Downloading' : 'Download complete',
        'awn-rocks.jpg',
        layout: NotificationLayout.ProgressBar,
        progress: progress.toDouble(),
        locked: progress < 100,
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  // Messages of the same group are shown together in one notification, under
  // the summary as the conversation's title.
  static Future<void> createMessaging() async {
    const messages = [
      ('Ann', 'Did you see the new notifications?'),
      ('Bob', 'Yes, <b>awesome</b>!'),
      ('Ann', 'Rock &amp; roll'),
    ];
    for (var i = 0; i < messages.length; i++) {
      await _create(
        44 + i,
        messages[i].$1,
        messages[i].$2,
        summary: 'Awesome chat',
        groupKey: 'awesome_chat',
        layout: NotificationLayout.MessagingGroup,
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  static Future<void> createSilentAction() => _create(
    51,
    'Silent action',
    'A tap runs the action without opening the app.',
    actionType: ActionType.SilentAction,
  );

  static Future<void> createKeepOnTop() => _create(
    52,
    'Keep on top',
    'A tap fires the action and the notification stays.',
    actionType: ActionType.KeepOnTop,
    autoDismissible: false,
  );

  static Future<void> createDismissAction() => _create(
    53,
    'Dismiss action',
    'A tap dismisses it, as a swipe does.',
    actionType: ActionType.DismissAction,
  );

  static Future<void> createLocked() => _create(
    54,
    'Locked',
    'The user can\'t swipe it away: dismiss it from the app.',
    locked: true,
    autoDismissible: false,
  );

  // Not shown now; its created and displayed events still arrive.
  static Future<void> createOnlyInBackground() => _create(
    61,
    'Only in background',
    'Never shown while the app is open.',
    displayOnForeground: false,
  );

  static Future<void> createOnlyInForeground() => _create(
    62,
    'Only in foreground',
    'Shown because the app is open.',
    displayOnBackground: false,
  );

  ///  *********************************************
  ///     BADGE
  ///  *********************************************
  static int _badgeId = 100;

  // Its channel has channelShowBadge: adds one to the badge.
  static Future<void> createAddingToBadge() => _create(
    _badgeId++,
    'New notification',
    'This channel adds one to the app badge.',
    channel: badgeChannelKey,
  );

  // The content's badge replaces the counter.
  static Future<void> createSettingBadge() =>
      _create(71, 'Badge 10', 'This notification sets the badge.', badge: 10);

  ///  *********************************************
  ///     PERMISSIONS, SETTINGS, CHANNELS AND STATE
  ///  *********************************************
  static void _show(String message) =>
      _showEventSnackBar(message, Colors.black87);

  static Future<void> checkPermissions() async {
    final allowed = await AwesomeNotifications().checkPermissionList();
    _show('Allowed: ${allowed.map((p) => p.name).join(', ')}');
  }

  static Future<void> checkRationale() async {
    final missing = await AwesomeNotifications().shouldShowRationaleToRequest();
    _show('To ask again: ${missing.map((p) => p.name).join(', ')}');
  }

  static Future<void> checkStatuses() async {
    final statuses = await AwesomeNotifications().getPermissionStatusList();
    _show(
      statuses.entries.map((e) => '${e.key.name}: ${e.value.name}').join('\n'),
    );
  }

  static Future<void> openNotificationPage() =>
      AwesomeNotifications().showNotificationConfigPage();

  static Future<void> openChannelPage() =>
      AwesomeNotifications().showNotificationConfigPage(channelKey: channelKey);

  static Future<void> openAlarmPage() => AwesomeNotifications().showAlarmPage();

  static Future<void> openDndPage() =>
      AwesomeNotifications().showGlobalDndOverridePage();

  static Future<void> createChannel() async {
    await AwesomeNotifications().setChannel(
      NotificationChannel(
        channelKey: 'temporary',
        channelName: 'Temporary',
        channelDescription: 'A channel created and removed by the app',
      ),
    );
    _show('Channel created');
  }

  static Future<void> removeChannel() async {
    final removed = await AwesomeNotifications().removeChannel('temporary');
    _show(removed ? 'Channel removed' : 'No such channel');
  }

  static Future<void> showActiveNotifications() async {
    final ids = await AwesomeNotifications()
        .getAllActiveNotificationIdsOnStatusBar();
    _show('On the status bar: $ids');
  }

  static Future<void> showLifeCycle() async {
    final lifeCycle = await AwesomeNotifications().getAppLifeCycle();
    _show('Life cycle: ${lifeCycle.name}');
  }

  static Future<void> showTimeZones() async {
    final local = await AwesomeNotifications().getLocalTimeZoneIdentifier();
    final utc = await AwesomeNotifications().getUtcTimeZoneIdentifier();
    _show('Local: $local, UTC: $utc');
  }

  ///  *********************************************
  ///     DISMISS / CANCEL
  ///  *********************************************
  // Dismiss removes the notifications from the status bar (keeps any schedule).
  static Future<void> dismissNotifications() {
    return AwesomeNotifications().dismissAllNotifications();
  }

  // Cancel removes the notifications AND cancels their schedule.
  static Future<void> cancelNotifications() {
    return AwesomeNotifications().cancelAll();
  }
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
      title: 'Awesome Notifications - Simple Example',
      navigatorKey: NotificationController.navigatorKey,
      scaffoldMessengerKey: NotificationController.scaffoldMessengerKey,
      theme: ThemeData(colorSchemeSeed: mainColor, useMaterial3: true),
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
            Icon(Icons.notifications_active, size: 72, color: Colors.white),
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationController.startListeningNotificationEvents();
    // Handle a notification tap that launched the app from a killed state.
    NotificationController.handleInitialAction();
    _refreshAllowed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The permission may change in the system settings while the app is away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAllowed();
  }

  Future<void> _refreshAllowed() async {
    final allowed = await AwesomeNotifications().isNotificationAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _requestPermission({bool openSettingsWhenDenied = false}) async {
    final allowed = await NotificationController.requestPermission(
      context,
      openSettingsWhenDenied: openSettingsWhenDenied,
    );
    setState(() => _allowed = allowed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Awesome Notifications Example'),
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
          _WideButton(
            'Allow, or open the settings',
            enabled: !_allowed,
            onPressed: () => _requestPermission(openSettingsWhenDenied: true),
          ),
          _WideButton(
            'Notification settings',
            onPressed: NotificationController.openNotificationPage,
          ),
          const _SectionDivisor('Basic notifications'),
          _WideButton(
            'Title and body',
            onPressed: NotificationController.createTitleAndBody,
          ),
          _WideButton(
            'Title only',
            onPressed: NotificationController.createTitleOnly,
          ),
          _WideButton(
            'Body only',
            onPressed: NotificationController.createBodyOnly,
          ),
          _WideButton(
            'Without title and body',
            onPressed: NotificationController.createWithoutTitleAndBody,
          ),
          const _SectionDivisor('Images'),
          _WideButton(
            'Big picture from network',
            onPressed: NotificationController.createImageFromNetwork,
          ),
          _WideButton(
            'Big picture from asset',
            onPressed: NotificationController.createImageFromAsset,
          ),
          _WideButton(
            'Big picture from file',
            onPressed: NotificationController.createImageFromFile,
          ),
          if (NotificationController.hasResources)
            _WideButton(
              'Big picture from resource',
              onPressed: NotificationController.createImageFromResource,
            ),
          _WideButton(
            'Large icon (app icon)',
            onPressed: NotificationController.createWithLogo,
          ),
          _WideButton(
            'Big picture and large icon',
            onPressed: NotificationController.createBigPictureAndLargeIcon,
          ),
          _WideButton(
            'Big picture with action buttons',
            onPressed: NotificationController.createBigPictureWithActionButtons,
          ),
          _WideButton(
            'Big picture with reply',
            onPressed: NotificationController.createBigPictureWithReply,
          ),
          _WideButton(
            'Big picture hiding the large icon on expand',
            onPressed: NotificationController.createBigPictureHidingLargeIcon,
          ),
          const _SectionDivisor('Action buttons'),
          _WideButton(
            'Notification with action buttons',
            onPressed: NotificationController.createWithActionButtons,
          ),
          const _SectionDivisor('Badge'),
          const _BadgeCounter(),
          const _SectionDivisor('Layouts'),
          _WideButton(
            'Big text',
            onPressed: NotificationController.createBigText,
          ),
          _WideButton('Inbox', onPressed: NotificationController.createInbox),
          _WideButton(
            'Progress bar',
            onPressed: NotificationController.createProgressBar,
          ),
          _WideButton(
            'Messaging (group chat)',
            onPressed: NotificationController.createMessaging,
          ),
          const _SectionDivisor('Action types'),
          _WideButton(
            'Silent action',
            onPressed: NotificationController.createSilentAction,
          ),
          _WideButton(
            'Keep on top',
            onPressed: NotificationController.createKeepOnTop,
          ),
          _WideButton(
            'Dismiss action',
            onPressed: NotificationController.createDismissAction,
          ),
          _WideButton('Locked', onPressed: NotificationController.createLocked),
          const _SectionDivisor('Display rules'),
          _WideButton(
            'Only in background',
            onPressed: NotificationController.createOnlyInBackground,
          ),
          _WideButton(
            'Only in foreground',
            onPressed: NotificationController.createOnlyInForeground,
          ),
          const _SectionDivisor('Permissions and settings'),
          _WideButton(
            'Check permissions',
            onPressed: NotificationController.checkPermissions,
          ),
          _WideButton(
            'Permissions to ask again',
            onPressed: NotificationController.checkRationale,
          ),
          _WideButton(
            'Permission statuses',
            onPressed: NotificationController.checkStatuses,
          ),
          _WideButton(
            'App notification settings',
            onPressed: NotificationController.openNotificationPage,
          ),
          _WideButton(
            'Channel settings',
            onPressed: NotificationController.openChannelPage,
          ),
          _WideButton(
            'Alarm settings',
            onPressed: NotificationController.openAlarmPage,
          ),
          _WideButton(
            'Do Not Disturb settings',
            onPressed: NotificationController.openDndPage,
          ),
          const _SectionDivisor('Channels and state'),
          _WideButton(
            'Create a channel',
            onPressed: NotificationController.createChannel,
          ),
          _WideButton(
            'Remove the channel',
            onPressed: NotificationController.removeChannel,
          ),
          _WideButton(
            'Notifications on the status bar',
            onPressed: NotificationController.showActiveNotifications,
          ),
          _WideButton(
            'App life cycle',
            onPressed: NotificationController.showLifeCycle,
          ),
          _WideButton(
            'Time zones',
            onPressed: NotificationController.showTimeZones,
          ),
          const _SectionDivisor('Dismiss vs Cancel'),
          Text(
            'Dismiss only removes the notification from the status bar. '
            'Cancel does the same AND cancels its schedule.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _WideButton(
            'Dismiss notifications',
            onPressed: NotificationController.dismissNotifications,
          ),
          _WideButton(
            'Cancel notifications',
            onPressed: NotificationController.cancelNotifications,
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
/// The app's badge counter and the calls that move it.
class _BadgeCounter extends StatefulWidget {
  const _BadgeCounter();

  @override
  State<_BadgeCounter> createState() => _BadgeCounterState();
}

class _BadgeCounterState extends State<_BadgeCounter> {
  int? _badge;

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  // Runs [change], then reads the counter back from the platform.
  Future<void> _run(Future<void> Function() change) async {
    await change();
    final badge = await AwesomeNotifications().getGlobalBadgeCounter();
    if (mounted) setState(() => _badge = badge);
  }

  @override
  Widget build(BuildContext context) {
    final plugin = AwesomeNotifications();
    return Column(
      children: [
        Text(
          'Current badge: ${_badge ?? '…'}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        _WideButton('Read', onPressed: () => _run(() async {})),
        _WideButton(
          'Set to 5',
          onPressed: () => _run(() => plugin.setGlobalBadgeCounter(5)),
        ),
        _WideButton(
          'Increment',
          onPressed: () => _run(plugin.incrementGlobalBadgeCounter),
        ),
        _WideButton(
          'Decrement',
          onPressed: () => _run(plugin.decrementGlobalBadgeCounter),
        ),
        _WideButton('Reset', onPressed: () => _run(plugin.resetGlobalBadge)),
        _WideButton(
          'Notification that adds one',
          onPressed: () => _run(NotificationController.createAddingToBadge),
        ),
        _WideButton(
          'Notification that sets 10',
          onPressed: () => _run(NotificationController.createSettingBadge),
        ),
      ],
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
