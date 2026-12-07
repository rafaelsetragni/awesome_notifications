// Every channel method of 0.12.1 must be answered by every native engine: the
// ones the core owns by the core, the ones an add-on took over by that add-on.
// The inventory is the Dart definitions (unchanged since 0.12.1), so a method
// without a native handler fails here instead of in an app.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Not calls an app makes: callbacks, and what 0.12.1 itself never answered.
const notCalls = {
  'notificationCreated',
  'clearStoredActions',
  'newTokenReceived',
  'getFirebaseToken',
  'isFirebaseAvailable',
  'isolateShutdown',
  'isolateCallbackReference',
  'silentCallbackReference',
  'dartCallbackReference',
  'pushNext',
  'notificationAtLaunch',
};

/// Moved to a feature package.
const schedules = {
  'cancelAllSchedules',
  'cancelSchedule',
  'cancelSchedulesByChannelKey',
  'cancelSchedulesByGroupKey',
  'getNextDate',
  'listAllSchedules',
};
const localizations = {'setLocalization', 'getLocalization'};
const foregroundService = {'startForeground', 'stopForeground'};

String sources(List<String> roots, List<String> extensions) => [
      for (final root in roots)
        if (Directory(root).existsSync())
          for (final file in Directory(root).listSync(recursive: true))
            if (file is File &&
                extensions.any(file.path.endsWith) &&
                !RegExp(r'/(build|example|tests?|ephemeral)/')
                    .hasMatch(file.path))
              file.readAsStringSync(),
    ].join('\n');

void main() {
  final methods = RegExp(r'''const CHANNEL_METHOD_\w+\s*=\s*['"](\w+)['"]''')
      .allMatches(File('lib/src/definitions.dart').readAsStringSync())
      .map((m) => m.group(1)!)
      .toSet()
      .difference(notCalls);

  Map<String, String> engines(String package) => {
        'Android': sources(['../$package/android/src/main'], ['.kt', '.java']),
        'Apple': sources(['../$package/ios'], ['.swift']),
        'Desktop': sources(
            ['../$package/desktop', '../$package/windows', '../$package/linux'],
            ['.cpp', '.cc', '.h']),
      };

  final core = engines('awesome_notifications');
  final bySchedules = engines('awesome_notifications_schedules');
  final byLocalizations = engines('awesome_notifications_localizations');
  // Android only, as in 0.12.1.
  final byForegroundService = {
    'Android': engines('awesome_notifications_foreground_service')['Android']!
  };

  test('the inventory is there', () => expect(methods.length, greaterThan(30)));

  for (final method in methods) {
    final owner = schedules.contains(method)
        ? bySchedules
        : localizations.contains(method)
            ? byLocalizations
            : foregroundService.contains(method)
                ? byForegroundService
                : core;
    for (final entry in owner.entries) {
      test('$method is answered on ${entry.key}', () {
        expect(entry.value.contains('"$method"'), isTrue,
            reason: 'no native handler for $method on ${entry.key}');
      });
    }
  }
}
