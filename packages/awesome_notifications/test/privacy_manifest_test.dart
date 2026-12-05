// The App Store refuses an app whose code uses a required reason API that no
// privacy manifest declares: every package ships one, saying what it really uses.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Apple's required reason APIs, by the category the manifest declares.
final apis = {
  'NSPrivacyAccessedAPICategoryUserDefaults': RegExp(r'\bUserDefaults\b'),
  'NSPrivacyAccessedAPICategoryFileTimestamp': RegExp(
      r'\b(creationDate|modificationDate|fileModificationDate|contentModificationDateKey|creationDateKey|getattrlist|fstat|lstat)\b'),
  'NSPrivacyAccessedAPICategorySystemBootTime':
      RegExp(r'\b(systemUptime|mach_absolute_time)\b'),
  'NSPrivacyAccessedAPICategoryDiskSpace': RegExp(
      r'\b(volumeAvailableCapacity\w*|systemFreeSize|systemSize|statfs|statvfs)\b'),
  'NSPrivacyAccessedAPICategoryActiveKeyboards':
      RegExp(r'\bactiveInputModes\b'),
};

/// The code, without its comments.
String code(Directory directory) => [
      for (final file in directory.listSync(recursive: true))
        if (file is File && file.path.endsWith('.swift'))
          file.readAsStringSync().replaceAll(RegExp(r'//.*'), ''),
    ].join('\n');

void main() {
  const both = ['ios', 'macos'];
  const iosOnly = ['ios'];
  // The target, its package and the platforms it ships on.
  final targets = <String, (String, List<String>)>{
    'IosAwnCore': ('awesome_notifications', both),
    for (final package in const [
      'awesome_notifications',
      'awesome_notifications_schedules',
      'awesome_notifications_localizations',
      'awesome_notifications_fcm',
      'awesome_notifications_chat',
      'awesome_notifications_media',
      'awesome_notifications_calls',
      'awesome_notifications_live_activities',
    ])
      package: (package, both),
    for (final (target, package) in const [
      ('awesome_notifications_onesignal', 'awesome_notifications_onesignal'),
      (
        'AwesomeNotificationsOneSignalExtension',
        'awesome_notifications_onesignal'
      ),
      ('awesome_notifications_braze', 'awesome_notifications_braze'),
      ('AwesomeNotificationsBrazeExtension', 'awesome_notifications_braze'),
      ('awesome_notifications_airship', 'awesome_notifications_airship'),
      ('AwesomeNotificationsAirshipLogic', 'awesome_notifications_airship'),
      ('AwesomeNotificationsAirshipExtension', 'awesome_notifications_airship'),
    ])
      target: (package, iosOnly),
  };

  for (final MapEntry(key: target, value: (package, platforms))
      in targets.entries) {
    for (final platform in platforms) {
      test('$target ($platform) declares the APIs it uses, and ships it', () {
        final root = '../$package/$platform/$package';
        final sources = Directory('$root/Sources/$target');
        // A Windows checkout (core.autocrlf) writes the manifest with CRLF.
        final manifest = File('${sources.path}/PrivacyInfo.xcprivacy')
            .readAsStringSync()
            .replaceAll('\r\n', '\n');
        final used = code(sources);
        for (final MapEntry(key: category, value: api) in apis.entries) {
          expect(manifest.contains(category), api.hasMatch(used),
              reason: category);
        }
        expect(manifest, contains('<key>NSPrivacyTracking</key>\n\t<false/>'));

        final packageSwift = File('$root/Package.swift').readAsStringSync();
        final declaration = packageSwift.substring(
            packageSwift.indexOf(RegExp('\\.target\\(\\s+name: "$target"')));
        final end = declaration.indexOf('.target(', 8);
        expect(end < 0 ? declaration : declaration.substring(0, end),
            contains('.process("PrivacyInfo.xcprivacy")'));
      });
    }
  }
}
