import 'dart:math' show max;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_fcm/awesome_notifications_fcm.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException, SystemUiOverlayStyle;

const String channelKey = 'push';
const Color mainColor = Color(0xFF9D50DD);

/// Single-file demo of awesome_notifications_fcm.
///
/// Prerequisites (Firebase is required for push):
///  * Android: add `android/app/google-services.json` and apply the
///    `com.google.gms.google-services` Gradle plugin.
///  * iOS: add `GoogleService-Info.plist`, enable Push Notifications +
///    Background Modes (Remote notifications) capabilities.
///
/// The FCM handlers MUST be top-level / static functions so the background
/// isolate can resolve them while the app is terminated.

/// The latest FCM token, for the page.
final ValueNotifier<String?> fcmToken = ValueNotifier(null);

/// The APNs token (iOS and macOS), for the page.
final ValueNotifier<String?> apnsToken = ValueNotifier(null);

/// Receives the Firebase Cloud Messaging token (and its refreshes).
Future<void> onFcmTokenReceived(String token) async {
  debugPrint('FCM token: $token');
  fcmToken.value = token;
}

/// Receives the raw native (APNs) token — iOS only.
Future<void> onNativeTokenReceived(String token) async {
  debugPrint('Native token: $token');
  apnsToken.value = token;
  // firebase_messaging's getToken can run now (iOS and macOS).
  FirebaseMessagingDemo.apnsTokenArrived();
}

/// Handles silent (data-only) pushes, even while the app is terminated.
@pragma('vm:entry-point')
Future<void> onSilentDataReceived(FcmSilentData silentData) async {
  debugPrint(
      'Silent data: ${silentData.data} (source: ${silentData.createdSource})');
}

/// The web app of your Firebase project (Project settings → Your apps → Web),
/// given when running: `flutter run -d web-server --dart-define=...` (see the
/// README). The other platforms read their config files.
const String _webApiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
const String _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
const String _webSenderId = String.fromEnvironment('FIREBASE_WEB_SENDER_ID');
const String _webProjectId = String.fromEnvironment('FIREBASE_WEB_PROJECT_ID');

/// The web push certificate's public key (Project settings → Cloud
/// Messaging → Web configuration).
const String _webVapidKey = String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: kIsWeb
          ? const FirebaseOptions(
              apiKey: _webApiKey,
              appId: _webAppId,
              messagingSenderId: _webSenderId,
              projectId: _webProjectId,
            )
          : null,
    );
  } catch (error) {
    // Firebase isn't configured for this platform: the app still runs, and
    // the token shows it.
    debugPrint('Firebase not initialized: $error');
  }

  await AwesomeNotifications().initialize(
    // The status bar icon: a white glyph on transparent (Android draws only
    // its alpha). Without it, the full-color app icon shows as a square.
    'resource://drawable/res_notification_icon',
    [
      NotificationChannel(
        channelKey: channelKey,
        channelName: 'Push notifications',
        channelDescription: 'Notifications delivered through Firebase',
        importance: NotificationImportance.High,
      ),
    ],
  );

  await AwesomeNotificationsFcm().initialize(
    onFcmTokenHandle: onFcmTokenReceived,
    onNativeTokenHandle: onNativeTokenReceived,
    onFcmSilentDataHandle: onSilentDataReceived,
    webVapidKey: _webVapidKey.isEmpty ? null : _webVapidKey,
    debug: true,
  );

  // Optional: firebase_messaging in the same app (not on the web).
  if (!kIsWeb) await FirebaseMessagingDemo.start();

  runApp(const FcmExampleApp());
}

///  *********************************************
///     FIREBASE_MESSAGING (OPTIONAL)
///  *********************************************
///
/// awesome_notifications_fcm works alone. An app may also use the official
/// firebase_messaging plugin: every push is still displayed by Awesome
/// Notifications, and firebase_messaging's events keep coming. Remove this
/// section (and the dependency) if you don't use it.

/// firebase_messaging's handler for pushes received in background.
@pragma('vm:entry-point')
Future<void> onFirebaseBackgroundMessage(RemoteMessage message) async {
  debugPrint('firebase_messaging onBackgroundMessage: ${message.messageId}');
}

class FirebaseMessagingDemo {
  /// The latest firebase_messaging events, newest first.
  static final ValueNotifier<List<String>> events = ValueNotifier([]);

  static void _log(String event) {
    debugPrint('firebase_messaging $event');
    events.value = [event, ...events.value.take(19)];
  }

  static Future<void> start() async {
    if (Firebase.apps.isEmpty) return;
    FirebaseMessaging.onBackgroundMessage(onFirebaseBackgroundMessage);
    FirebaseMessaging.onMessage
        .listen((message) => _log('onMessage: ${message.messageId}'));
    FirebaseMessaging.onMessageOpenedApp
        .listen((message) => _log('onMessageOpenedApp: ${message.messageId}'));
    final messaging = FirebaseMessaging.instance;
    // Only with firebase_messaging_installation_id_enabled in the manifest.
    messaging.onRegistered.listen((fid) => _log('onRegistered: $fid'));
    // ignore: deprecated_member_use
    messaging.onTokenRefresh.listen((token) => _log('onTokenRefresh: $token'));
    _started = true;
    try {
      final initial = await messaging.getInitialMessage();
      _log('getInitialMessage: ${initial?.messageId}');
    } catch (error) {
      _log('error: $error');
    }
    // On iOS and macOS, firebase_messaging's getToken fails until the APNs
    // token arrives: asked now if it already did, else by
    // onNativeTokenReceived when it comes.
    final apple = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (!apple || await messaging.getAPNSToken() != null) await _logToken();
  }

  static bool _started = false;
  static bool _tokenLogged = false;

  /// Called when the APNs token arrives.
  static void apnsTokenArrived() {
    if (_started) _logToken();
  }

  static Future<void> _logToken() async {
    if (_tokenLogged) return;
    _tokenLogged = true;
    try {
      // ignore: deprecated_member_use
      _log('getToken: ${await FirebaseMessaging.instance.getToken()}');
    } catch (error) {
      _log('error: $error');
    }
  }
}

///  *********************************************
///     NOTIFICATION CONTROLLER
///  *********************************************
///
/// Tapping a push (or one of its buttons) arrives here like any local
/// notification action, and opens the details page.
class NotificationController {
  // Lets the (static) action listener open a page from anywhere.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  // Lets the (static) event listeners show snackbars from anywhere.
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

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
    _openDetails(action);
  }

  /// Opens the details page, unless the action runs without opening the app.
  static void _openDetails(ReceivedAction action) {
    switch (action.actionType) {
      case ActionType.SilentAction:
      case ActionType.SilentBackgroundAction:
      case ActionType.DismissAction:
        return;
      default:
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
          (route) => route.isFirst,
        );
    }
  }

  // Listeners must be static / top-level and annotated with vm:entry-point.

  @pragma('vm:entry-point')
  static Future<void> onNotificationCreatedMethod(
      ReceivedNotification received) async {
    _showEventSnackBar('Created #${received.id}', Colors.green);
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationDisplayedMethod(
      ReceivedNotification received) async {
    debugPrint('onNotificationDisplayed: id=${received.id}');
    _showEventSnackBar('Displayed #${received.id}', Colors.blue);
  }

  @pragma('vm:entry-point')
  static Future<void> onActionReceivedMethod(ReceivedAction action) async {
    debugPrint('onActionReceived: id=${action.id}');
    _showEventSnackBar('Action #${action.id}', Colors.orange);
    // Open the details page when the user taps the notification.
    _openDetails(action);
  }

  @pragma('vm:entry-point')
  static Future<void> onDismissActionReceivedMethod(
      ReceivedAction action) async {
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

  ///  *********************************************
  ///     LOCAL TEST
  ///  *********************************************
  // Only Android, iOS and macOS have resources (the app's icon).
  static bool get hasResources =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// A local notification on the push channel: tap it to try the details
  /// page without sending a push.
  static Future<void> createTestNotification() async {
    if (!await AwesomeNotifications().isNotificationAllowed()) {
      _showEventSnackBar('Allow notifications first', Colors.red);
      return;
    }
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 1,
        channelKey: channelKey,
        title: 'Local test',
        body: 'Tap it to open the details page, as a push does.',
        largeIcon: hasResources ? 'resource://drawable/res_app_icon' : null,
        payload: {'uuid': 'uuid-test'},
      ),
    );
  }

  static Future<void> dismissAll() =>
      AwesomeNotifications().dismissAllNotifications();
}

class FcmExampleApp extends StatelessWidget {
  const FcmExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Awesome Notifications FCM - Simple Example',
      navigatorKey: NotificationController.navigatorKey,
      scaffoldMessengerKey: NotificationController.scaffoldMessengerKey,
      theme: ThemeData(colorSchemeSeed: mainColor, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  bool _allowed = false;
  bool _firebaseAvailable = false;
  final _topicController = TextEditingController(text: 'news');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Handle a push tap that launched the app from a killed state, then listen:
    // asked first, the launch action isn't delivered to the listener too.
    NotificationController.handleInitialAction()
        .whenComplete(NotificationController.startListeningNotificationEvents);
    _refreshPermission();
    AwesomeNotificationsFcm().isFirebaseAvailable.then(
          (available) {
            if (mounted) setState(() => _firebaseAvailable = available);
          },
        );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _topicController.dispose();
    super.dispose();
  }

  // The user may allow notifications in the settings, outside of the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    final allowed = await AwesomeNotifications().isNotificationAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  /// Pushes are displayed as local notifications, so they need the permission.
  /// Shows a short rationale before the system permission prompt.
  Future<void> _requestPermission() async {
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
    if (userAuthorized != true) return;
    final allowed =
        await AwesomeNotifications().requestPermissionToSendNotifications();
    setState(() => _allowed = allowed);
    if (!allowed) {
      NotificationController._showEventSnackBar(
        'Notifications are blocked: allow them in the settings of the system '
        'or of the browser',
        Colors.red,
      );
    }
  }

  // Copies the token, to paste it in the Firebase console's "Send test
  // message".
  Future<void> _copyToken() async {
    final token = fcmToken.value;
    if (token == null || token.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: token));
    NotificationController._showEventSnackBar('Token copied', Colors.green);
  }

  // Deletes the token: Firebase stops delivering to it. The next one comes
  // through onFcmTokenHandle, or with "Get token".
  Future<void> _deleteToken() async {
    final deleted = await AwesomeNotificationsFcm().deleteToken();
    if (deleted) fcmToken.value = null;
    NotificationController._showEventSnackBar(
      deleted ? 'Token deleted' : 'The token was not deleted',
      deleted ? Colors.green : Colors.red,
    );
  }

  Future<void> _getToken() async {
    final available = await AwesomeNotificationsFcm().isFirebaseAvailable;
    if (mounted) setState(() => _firebaseAvailable = available);
    if (!available) {
      NotificationController._showEventSnackBar(
          'Firebase not configured', Colors.red);
      return;
    }
    try {
      fcmToken.value =
          await AwesomeNotificationsFcm().requestFirebaseAppToken();
    } on PlatformException catch (error) {
      // iOS and macOS: the APNs registration failed.
      NotificationController._showEventSnackBar(
          'No token: ${error.message}', Colors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final isApple = isIos ||
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Awesome Notifications FCM'),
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
          const _SectionDivisor('Firebase Cloud Messaging'),
          ListenableBuilder(
            listenable: Listenable.merge([fcmToken, apnsToken]),
            builder: (context, _) {
              final token = fcmToken.value;
              final hasToken = token?.isNotEmpty ?? false;
              final apns = apnsToken.value;
              return _StatusCard(
                title: !AwesomeNotificationsFcm.isPlatformSupported
                    ? 'Firebase Cloud Messaging isn\'t available here'
                    : hasToken
                        ? 'This device receives pushes from Firebase'
                        : _firebaseAvailable
                            ? 'Firebase is ready: get the token'
                            : 'Firebase isn\'t configured for this app yet',
                chips: {
                  'Platform': AwesomeNotificationsFcm.isPlatformSupported,
                  'Firebase': _firebaseAvailable,
                  if (isApple) 'APNs token': apns != null,
                  'Token': hasToken,
                },
                children: [
                  if (apns != null) _CardText('APNs token: $apns'),
                  if (hasToken) _CardText('FCM token: $token'),
                  if (isIos)
                    const _CardText(
                      'iOS: pushes are built by the Notification Service '
                      'Extension, a required setup step (see the README).',
                    ),
                  if (AwesomeNotificationsFcm.isPlatformSupported)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonal(
                          onPressed: _getToken,
                          child: Text(
                              hasToken ? 'Get the token again' : 'Get token'),
                        ),
                        FilledButton.tonal(
                          onPressed: hasToken ? _copyToken : null,
                          child: const Text('Copy token'),
                        ),
                        FilledButton.tonal(
                          onPressed: hasToken ? _deleteToken : null,
                          child: const Text('Delete token'),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
          const _SectionDivisor('Topics'),
          TextField(
            controller: _topicController,
            decoration: const InputDecoration(labelText: 'Topic'),
          ),
          const SizedBox(height: 8),
          _WideButton(
            'Subscribe',
            onPressed: () => AwesomeNotificationsFcm()
                .subscribeToTopic(_topicController.text),
          ),
          _WideButton(
            'Unsubscribe',
            onPressed: () => AwesomeNotificationsFcm()
                .unsubscribeToTopic(_topicController.text),
          ),
          const _SectionDivisor('Local test'),
          Text(
            'A local notification on the push channel: tap it to see the '
            'details page without sending a push.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _WideButton(
            'Test notification',
            onPressed: NotificationController.createTestNotification,
          ),
          _WideButton(
            'Dismiss all',
            onPressed: NotificationController.dismissAll,
          ),
          if (!kIsWeb) ...[
            const _SectionDivisor('firebase_messaging'),
            ValueListenableBuilder<List<String>>(
              valueListenable: FirebaseMessagingDemo.events,
              builder: (context, events, _) => SelectableText(
                events.isEmpty ? '(no events yet)' : events.join('\n\n'),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// The push state: a gradient card with a chip per state, the values to copy
/// and what can be requested.
class _StatusCard extends StatelessWidget {
  final String title;
  final Map<String, bool> chips;
  final List<Widget> children;

  const _StatusCard({
    required this.title,
    required this.chips,
    this.children = const [],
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
            title,
            style: theme.textTheme.titleSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in chips.entries) chip(entry.key, entry.value),
            ],
          ),
          for (final child in children) ...[
            const SizedBox(height: 12),
            child,
          ],
        ],
      ),
    );
  }
}

/// A value of the status card the user can select and copy.
class _CardText extends StatelessWidget {
  final String text;

  const _CardText(this.text);

  @override
  Widget build(BuildContext context) {
    return SelectableText(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Colors.white,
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
