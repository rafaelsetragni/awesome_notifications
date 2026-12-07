import 'dart:ui_web' as ui_web;

import 'package:awesome_notifications/awesome_notifications_web.dart';
import 'package:firebase_core_web/firebase_core_web.dart';

import 'awesome_notifications_fcm.dart';
import 'src/web/js_fcm_api.dart';
import 'src/web/web_fcm_controller.dart';

/// The web implementation: Firebase Cloud Messaging for the web, with the
/// pushes received by the core's service worker.
class AwesomeNotificationsFcmWeb {
  /// Called by the generated plugin registrant.
  static void registerWith([Object? registrar]) {
    // firebase_core loads the Firebase Messaging SDK with the app's Firebase.
    FirebaseCoreWeb.registerService('messaging');
    AwesomeNotificationsFcm.bridge = WebFcmController(
      JsFcmApi(ui_web.assetManager
          .getAssetUrl(AwesomeNotificationsWeb.serviceWorkerAsset)),
      create: AwesomeNotificationsWeb.createNotificationFromModel,
      notifyShown: AwesomeNotificationsWeb.engine.notifyShown,
      channelKeys: () => AwesomeNotificationsWeb.engine.channelKeys,
    );
  }
}
