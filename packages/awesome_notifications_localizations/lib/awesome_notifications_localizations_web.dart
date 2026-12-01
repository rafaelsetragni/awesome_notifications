import 'dart:ui' show PlatformDispatcher;

import 'package:awesome_notifications/awesome_notifications_web.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;

import 'awesome_notifications_localizations.dart';
import 'src/web/localized_strings.dart';
import 'src/web/web_localization_controller.dart';

/// The web implementation: translates each notification in Dart, before the
/// browser (or another add-on) shows it.
class AwesomeNotificationsLocalizationsWeb {
  /// Called by the generated plugin registrant (the registrar isn't needed:
  /// everything runs in Dart, without channels).
  static void registerWith([Object? registrar]) {
    final controller = WebLocalizationController(
      read: (key) => AwesomeNotificationsWeb.engine.api.read(key),
      write: (key, value) =>
          AwesomeNotificationsWeb.engine.api.write(key, value),
      systemLanguage: () => PlatformDispatcher.instance.locale.toLanguageTag(),
      strings: LocalizedStrings(_asset),
    );
    AwesomeNotificationsWeb.registerNotificationTransformer(
        controller.transform);
    AwesomeNotificationsLocalizations.bridge = controller;
  }

  /// An asset's text, or null when the app doesn't have it (asking the
  /// manifest first: a request for a missing file shows as a console error).
  static Future<String?> _asset(String key) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    if (!manifest.listAssets().contains(key)) return null;
    return rootBundle.loadString(key, cache: false);
  }
}
