import 'dart:math' show max;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_localizations/awesome_notifications_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

const String channelKey = 'alerts';
const Color mainColor = Color(0xFF9D50DD);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
class NotificationController {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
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
          channelDescription: 'Localized notification tests',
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
    if (action == null) return;
    _openNotificationPage(action);
  }

  // Opens the details page for a tap on the notification or on one of its
  // translated buttons (the page shows which button was pressed).
  static void _openNotificationPage(ReceivedAction action) {
    if (action.actionType != ActionType.Default) return;
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => NotificationPage(action: action)),
      (route) => route.isFirst,
    );
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationCreatedMethod(
      ReceivedNotification received) async {
    _showEventSnackBar('Created #${received.id}', Colors.green);
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationDisplayedMethod(
      ReceivedNotification received) async {
    _showEventSnackBar('Displayed #${received.id}', Colors.blue);
  }

  @pragma('vm:entry-point')
  static Future<void> onActionReceivedMethod(ReceivedAction action) async {
    _showEventSnackBar('Action #${action.id}', Colors.orange);
    _openNotificationPage(action);
  }

  @pragma('vm:entry-point')
  static Future<void> onDismissActionReceivedMethod(
      ReceivedAction action) async {
    _showEventSnackBar('Dismissed #${action.id}', Colors.red);
  }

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

  ///  *********************************************
  ///     LOCALIZATION
  ///  *********************************************
  /// Sets the language the decorator translates notifications into.
  static Future<bool> setLanguage(String? languageCode) async {
    final changed = await AwesomeNotificationsLocalizations()
        .setLocalization(languageCode: languageCode);
    _showEventSnackBar(
      changed
          ? 'Language: ${languageCode ?? 'system default'}'
          : 'The language could not be changed',
      changed ? mainColor : Colors.orange,
    );
    return changed;
  }

  /// The same notification declared in every language: the decorator picks the
  /// content matching the current language at build time, translating the text,
  /// the images and the action button labels.
  static Future<void> showLocalizedNotification() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 1,
        channelKey: channelKey,
        title: 'This title is written in english',
        body: 'Now it is really easy to translate a notification content, '
            'including images and buttons!',
        summary: 'Awesome Notifications Translations',
        notificationLayout: NotificationLayout.BigPicture,
        bigPicture: 'asset://assets/images/awn-rocks-en.jpg',
        largeIcon: 'asset://assets/images/american.jpg',
        payload: {'uuid': 'user-profile-uuid'},
      ),
      actionButtons: [
        NotificationActionButton(key: 'AGREED1', label: 'I agree'),
        NotificationActionButton(key: 'AGREED2', label: 'I agree too'),
      ],
      extensions: [
        NotificationLocalizations({
        'pt-br': NotificationLocalization(
          title: 'Este título está escrito em português do Brasil!',
          body: 'Agora é muito fácil traduzir o conteúdo das notificações, '
              'incluindo imagens e botões!',
          summary: 'Traduções Awesome Notifications',
          bigPicture: 'asset://assets/images/awn-rocks-pt-br.jpg',
          largeIcon: 'asset://assets/images/brazilian.jpg',
          buttonLabels: {'AGREED1': 'Eu concordo!', 'AGREED2': 'Eu concordo também!'},
        ),
        'pt': NotificationLocalization(
          title: 'Este título está escrito em português de Portugal!',
          body: 'Agora é muito fácil traduzir o conteúdo das notificações, '
              'incluindo imagens e botões!',
          summary: 'Traduções Awesome Notifications',
          bigPicture: 'asset://assets/images/awn-rocks-pt.jpg',
          largeIcon: 'asset://assets/images/portuguese.jpg',
          buttonLabels: {'AGREED1': 'Eu concordo!', 'AGREED2': 'Eu concordo também!'},
        ),
        'es': NotificationLocalization(
          title: 'Este título está escrito en español!',
          body: 'Ahora es muy fácil traducir el contenido de las notificaciones, '
              'incluyendo imágenes y botones.',
          summary: 'Traducciones de Awesome Notifications',
          bigPicture: 'asset://assets/images/awn-rocks-es.jpg',
          largeIcon: 'asset://assets/images/spanish.jpg',
          buttonLabels: {
            'AGREED1': 'Estoy de acuerdo',
            'AGREED2': 'También estoy de acuerdo'
          },
        ),
        'zh': NotificationLocalization(
          title: '这个标题是用中文写的',
          body: '现在，轻松翻译通知内容，包括图像和按钮！',
          bigPicture: 'asset://assets/images/awn-rocks-zh.jpg',
          largeIcon: 'asset://assets/images/chinese.jpg',
          buttonLabels: {'AGREED1': '我同意', 'AGREED2': '我也同意'},
        ),
        'ko': NotificationLocalization(
          title: '이 타이틀은 한국어로 작성되었습니다',
          body: '이제 이미지 및 버튼을 포함한 알림 콘텐츠를 쉽게 번역할 수 있습니다!',
          bigPicture: 'asset://assets/images/awn-rocks-ko.jpg',
          largeIcon: 'asset://assets/images/korean.jpg',
          buttonLabels: {'AGREED1': '동의합니다', 'AGREED2': '저도 동의합니다'},
        ),
        'de': NotificationLocalization(
          title: 'Dieser Titel ist in Deutsch geschrieben',
          body: 'Jetzt ist es wirklich einfach, den Inhalt einer Benachrichtigung '
              'zu übersetzen, einschließlich Bilder und Schaltflächen!',
          bigPicture: 'asset://assets/images/awn-rocks-de.jpg',
          largeIcon: 'asset://assets/images/german.jpg',
          buttonLabels: {'AGREED1': 'Ich stimme zu', 'AGREED2': 'Ich stimme auch zu'},
        ),
        }),
      ],
    );
  }

  /// Same idea, but the title/body come from app string resources referenced by
  /// `titleLocKey`/`bodyLocKey` (resolved for the current language), while the
  /// images and button labels still come from the localizations block.
  static Future<void> showLocalizedWithKeys() async {
    if (!await _ensureAllowed()) return;
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 2,
        channelKey: channelKey,
        title: 'Original title in English',
        body: 'Original body in English',
        titleLocKey: 'not_loc_key',
        bodyLocKey: 'not_loc_key',
        titleLocArgs: ['title'],
        bodyLocArgs: ['body'],
        summary: 'Awesome Notifications Translations',
        notificationLayout: NotificationLayout.BigPicture,
        bigPicture: 'asset://assets/images/awn-rocks-en.jpg',
        largeIcon: 'asset://assets/images/american.jpg',
        payload: {'uuid': 'user-profile-uuid'},
      ),
      actionButtons: [
        NotificationActionButton(key: 'AGREED1', label: 'I agree'),
        NotificationActionButton(key: 'AGREED2', label: 'I agree too'),
      ],
      extensions: [
        NotificationLocalizations({
        'pt-br': NotificationLocalization(
          bigPicture: 'asset://assets/images/awn-rocks-pt-br.jpg',
          largeIcon: 'asset://assets/images/brazilian.jpg',
          buttonLabels: {'AGREED1': 'Eu concordo!', 'AGREED2': 'Eu concordo também!'},
        ),
        'pt': NotificationLocalization(
          bigPicture: 'asset://assets/images/awn-rocks-pt.jpg',
          largeIcon: 'asset://assets/images/portuguese.jpg',
          buttonLabels: {'AGREED1': 'Eu concordo!', 'AGREED2': 'Eu concordo também!'},
        ),
        'es': NotificationLocalization(
          bigPicture: 'asset://assets/images/awn-rocks-es.jpg',
          largeIcon: 'asset://assets/images/spanish.jpg',
          buttonLabels: {
            'AGREED1': 'Estoy de acuerdo',
            'AGREED2': 'También estoy de acuerdo'
          },
        ),
        'zh': NotificationLocalization(
          bigPicture: 'asset://assets/images/awn-rocks-zh.jpg',
          largeIcon: 'asset://assets/images/chinese.jpg',
          buttonLabels: {'AGREED1': '我同意', 'AGREED2': '我也同意'},
        ),
        'ko': NotificationLocalization(
          bigPicture: 'asset://assets/images/awn-rocks-ko.jpg',
          largeIcon: 'asset://assets/images/korean.jpg',
          buttonLabels: {'AGREED1': '동의합니다', 'AGREED2': '저도 동의합니다'},
        ),
        'de': NotificationLocalization(
          bigPicture: 'asset://assets/images/awn-rocks-de.jpg',
          largeIcon: 'asset://assets/images/german.jpg',
          buttonLabels: {'AGREED1': 'Ich stimme zu', 'AGREED2': 'Ich stimme auch zu'},
        ),
        }),
      ],
    );
  }

  ///  *********************************************
  ///     DISMISS / CANCEL
  ///  *********************************************
  static Future<void> dismissNotifications() {
    return AwesomeNotifications().dismissAllNotifications();
  }

  static Future<void> cancelNotifications() {
    return AwesomeNotifications().cancelAll();
  }
}

// The languages offered by the test buttons (label + flag + code, null = system).
const List<({String label, String? code})> _languages = [
  (label: 'System default', code: null),
  (label: 'English 🇺🇸', code: 'en'),
  (label: 'Brazilian Portuguese 🇧🇷', code: 'pt-br'),
  (label: 'Portuguese 🇵🇹', code: 'pt'),
  (label: 'Spanish 🇪🇸', code: 'es'),
  (label: 'Chinese 🇨🇳', code: 'zh'),
  (label: 'Korean 🇰🇷', code: 'ko'),
  (label: 'German 🇩🇪', code: 'de'),
];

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
      title: 'Awesome Notifications - Localizations',
      navigatorKey: NotificationController.navigatorKey,
      scaffoldMessengerKey: NotificationController.scaffoldMessengerKey,
      theme: ThemeData(colorSchemeSeed: mainColor, useMaterial3: true),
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
            Icon(Icons.translate, size: 72, color: Colors.white),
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
  String _language = 'en';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationController.startListeningNotificationEvents();
    // Handle a notification tap that launched the app from a killed state.
    NotificationController.handleInitialAction();
    _refreshAllowed();
    AwesomeNotificationsLocalizations().getLocalization().then(
      (code) => setState(() => _language = code),
    );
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

  Future<void> _requestPermission() async {
    final allowed = await NotificationController.requestPermission(context);
    setState(() => _allowed = allowed);
  }

  Future<void> _setLanguage(String? code) async {
    if (await NotificationController.setLanguage(code)) {
      final current = await AwesomeNotificationsLocalizations().getLocalization();
      setState(() => _language = current);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        title: const Text('Localizations decorator'),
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
          _StatusCard(language: _language),
          const _SectionDivisor('Localizations'),
          Text(
            'The same notification is declared in every language; the decorator '
            'translates the text, images and button labels to the language set '
            'below, before it is shown.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          _WideButton(
            'Show localized notification',
            backgroundColor: mainColor,
            labelColor: Colors.white,
            onPressed: NotificationController.showLocalizedNotification,
          ),
          _WideButton(
            'Show notification using localization Keys',
            onPressed: NotificationController.showLocalizedWithKeys,
          ),
          const _SectionDivisor('Set language'),
          for (final lang in _languages)
            _WideButton(
              lang.label,
              enabled: _language != (lang.code ?? _language) || lang.code == null,
              onPressed: () => _setLanguage(lang.code),
            ),
          const _SectionDivisor('Dismiss vs Cancel'),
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
///     REUSABLE WIDGETS (inlined to match the base example)
///  *********************************************
///
/// The language the decorator translates the notifications into, among the
/// languages the example's notifications declare.
class _StatusCard extends StatelessWidget {
  final String language;

  const _StatusCard({required this.language});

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
            'Notifications are translated to: $language',
            style: theme.textTheme.titleSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final lang in _languages)
                if (lang.code != null)
                  chip(lang.code!, lang.code!.toLowerCase() == language.toLowerCase()),
            ],
          ),
        ],
      ),
    );
  }
}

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
