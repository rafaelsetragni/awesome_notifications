import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications/awesome_notifications_web.dart';

import 'awesome_notifications_chat.dart';
import 'src/web/web_chat_controller.dart';

/// The web implementation: the conversation is shown in the browser's
/// notification, built in Dart before the core shows it.
class AwesomeNotificationsChatWeb {
  /// Called by the generated plugin registrant (the registrar isn't needed:
  /// everything runs in Dart, without channels).
  static void registerWith([Object? registrar]) {
    final controller = WebChatController(
      isShown: (id) => AwesomeNotificationsWeb.engine.isActive(id),
      shownIds: () => AwesomeNotificationsWeb.engine.activeIds,
      dismiss: (id) => AwesomeNotifications().dismiss(id),
    );
    AwesomeNotificationsWeb.registerNotificationTransformer(
        controller.transform);
    AwesomeNotificationsWeb.registerRemovalListener(
        (removal) async => controller.onRemoved(removal.matches));
    AwesomeNotificationsChat.bridge = controller;
  }
}
