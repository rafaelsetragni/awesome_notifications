// Adapter: the compat suite over the 1.0 monorepo packages.
import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_foreground_service/awesome_notifications_foreground_service.dart';
import 'package:awesome_notifications_localizations/awesome_notifications_localizations.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:awn_compat_suite/awn_compat_suite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

@pragma('vm:entry-point')
Future<void> onAction(ReceivedAction action) async {}

@pragma('vm:entry-point')
Future<void> onDisplayed(ReceivedNotification received) async =>
    CompatEvents.displayed.add(received.toMap());

NotificationSchedule? _schedule(ScheduleSpec? spec) => switch (spec) {
      null => null,
      CalendarSpec s => NotificationCalendar(
          era: s.era,
          year: s.year,
          month: s.month,
          day: s.day,
          hour: s.hour,
          minute: s.minute,
          second: s.second,
          millisecond: s.millisecond,
          weekday: s.weekday,
          weekOfMonth: s.weekOfMonth,
          weekOfYear: s.weekOfYear,
          timeZone: s.timeZone,
          repeats: s.repeats),
      IntervalSpec s =>
        NotificationInterval(interval: s.interval, timeZone: s.timeZone, repeats: s.repeats),
    };

class V1Api implements CompatApi {
  final AwesomeNotifications _awn = AwesomeNotifications();
  final AwesomeNotificationsSchedules _schedules = AwesomeNotificationsSchedules();
  final AwesomeNotificationsLocalizations _localizations = AwesomeNotificationsLocalizations();

  @override
  String get name => 'awesome_notifications 1.0 (monorepo)';

  @override
  Future<void> initialize() async {
    await _awn.initialize(null, [
      NotificationChannel(
          channelKey: compatChannelKey,
          channelName: 'Compat',
          channelDescription: 'Black-box compat suite'),
    ]);
    await _awn.setListeners(
        onActionReceivedMethod: onAction, onNotificationDisplayedMethod: onDisplayed);
  }

  @override
  Future<bool> isNotificationAllowed() => _awn.isNotificationAllowed();

  @override
  Future<bool> requestPermission() => _awn.requestPermissionToSendNotifications();

  @override
  Future<bool> setLocalization(String? languageCode) =>
      _localizations.setLocalization(languageCode: languageCode);

  @override
  Future<String> getLocalization() => _localizations.getLocalization();

  @override
  Future<bool> createNotification(NotificationSpec spec) {
    final schedule = _schedule(spec.schedule);
    return _awn.createNotification(
      content: NotificationContent(
        id: spec.id,
        channelKey: compatChannelKey,
        title: spec.title,
        body: spec.body,
        summary: spec.summary,
        titleLocKey: spec.titleLocKey,
        titleLocArgs: spec.titleLocArgs,
        bodyLocKey: spec.bodyLocKey,
        bodyLocArgs: spec.bodyLocArgs,
        groupKey: spec.groupKey,
        duration: spec.duration,
        progress: spec.progress,
        playbackSpeed: spec.playbackSpeed,
        playState: spec.playState == null
            ? null
            : NotificationPlayState.values.byName(spec.playState!),
        notificationLayout: spec.layout == null
            ? NotificationLayout.Default
            : NotificationLayout.values.byName(spec.layout!),
        category: spec.category == null
            ? null
            : NotificationCategory.values.byName(spec.category!),
        fullScreenIntent: spec.fullScreenIntent ?? false,
        wakeUpScreen: spec.wakeUpScreen ?? false,
        locked: spec.locked ?? false,
      ),
      actionButtons: spec.buttons.isEmpty
          ? null
          : [
              for (final b in spec.buttons.entries)
                NotificationActionButton(
                    key: b.key,
                    label: b.value,
                    showInCompactView: spec.compactButtons.contains(b.key))
            ],
      extensions: [
        if (schedule != null) schedule,
        if (spec.localizations != null)
          NotificationLocalizations(spec.localizations!.map((code, l) => MapEntry(
              code,
              NotificationLocalization(
                  title: l.title,
                  body: l.body,
                  summary: l.summary,
                  buttonLabels: l.buttonLabels)))),
      ],
    );
  }

  @override
  Future<DateTime?> getNextDate(ScheduleSpec schedule, DateTime fixedDate) =>
      _schedules.getNextDate(_schedule(schedule)!, fixedDate: fixedDate);

  @override
  Future<List<Map<String, dynamic>>> listScheduledNotifications() async =>
      [for (final model in await _schedules.listScheduledNotifications()) model.toMap()];

  @override
  Future<void> cancelSchedule(int id) => _schedules.cancelSchedule(id);

  @override
  Future<void> cancelSchedulesByChannelKey(String channelKey) =>
      _schedules.cancelSchedulesByChannelKey(channelKey);

  @override
  Future<void> cancelAllSchedules() => _schedules.cancelAllSchedules();

  @override
  Future<void> cancelAll() => _awn.cancelAll();

  @override
  Future<void> dismiss(int id) => _awn.dismiss(id);

  @override
  Future<bool> isActiveOnStatusBar(int id) => _awn.isNotificationActiveOnStatusBar(id: id);

  @override
  Future<List<int>> activeIdsOnStatusBar() => _awn.getAllActiveNotificationIdsOnStatusBar();

  @override
  Future<Map<String, String>> permissionStatuses(List<String> permissions) async {
    final statuses = await _awn.getPermissionStatusList(
        channelKey: compatChannelKey,
        permissions: [for (final p in permissions) NotificationPermission.values.byName(p)]);
    return {for (final e in statuses.entries) e.key.name: e.value.name};
  }

  @override
  Future<int> getBadge() => _awn.getGlobalBadgeCounter();
  @override
  Future<void> setBadge(int amount) => _awn.setGlobalBadgeCounter(amount);
  @override
  Future<int> incrementBadge() => _awn.incrementGlobalBadgeCounter();
  @override
  Future<int> decrementBadge() => _awn.decrementGlobalBadgeCounter();
  @override
  Future<void> resetBadge() => _awn.resetGlobalBadge();
  @override
  Future<String> lifeCycle() async => (await _awn.getAppLifeCycle()).name;
  @override
  Future<List<String>> checkPermissions(List<String> permissions, {String? channelKey}) async => [
        for (final p in await _awn.checkPermissionList(
            channelKey: channelKey,
            permissions: [for (final p in permissions) NotificationPermission.values.byName(p)]))
          p.name
      ];
  @override
  Future<List<String>> shouldShowRationale(List<String> permissions) async => [
        for (final p in await _awn.shouldShowRationaleToRequest(
            permissions: [for (final p in permissions) NotificationPermission.values.byName(p)]))
          p.name
      ];
  @override
  Future<void> setChannel(String key, {bool showBadge = false}) =>
      _awn.setChannel(NotificationChannel(
          channelKey: key,
          channelName: key,
          channelDescription: key,
          channelShowBadge: showBadge));
  @override
  Future<bool> removeChannel(String key) => _awn.removeChannel(key);
  @override
  Future<bool> hasDrawable(String reference) async =>
      await _awn.getDrawableData(reference) != null;
  @override
  Future<List<String>> timeZones() async =>
      [await _awn.getLocalTimeZoneIdentifier(), await _awn.getUtcTimeZoneIdentifier()];
  @override
  Future<bool> createSimple(int id,
          {String? title,
          String? body,
          String? channelKey,
          String? groupKey,
          int? badge,
          bool displayOnForeground = true}) =>
      _awn.createNotification(
          content: NotificationContent(
              id: id,
              channelKey: channelKey ?? compatChannelKey,
              title: title,
              body: body,
              groupKey: groupKey,
              badge: badge,
              displayOnForeground: displayOnForeground));
  @override
  Future<bool> createFromJson(Map<String, dynamic> json) =>
      _awn.createNotificationFromJsonData(json);
  @override
  void startForegroundService(int id, {required String title, String? startMode}) {
    AndroidForegroundService.startAndroidForegroundService(
        foregroundStartMode: ForegroundStartMode.values.byName(startMode ?? 'stick'),
        foregroundServiceType: ForegroundServiceType.dataSync,
        content: NotificationContent(id: id, channelKey: compatChannelKey, title: title));
  }

  @override
  Future<void> stopForegroundService(int id) => AndroidForegroundService.stopForeground(id);
  @override
  Future<String?> initialAction() async =>
      (await _awn.getInitialNotificationAction())?.id?.toString();
  @override
  Future<void> cancel(int id) => _awn.cancel(id);
  @override
  Future<void> dismissAll() => _awn.dismissAllNotifications();
  @override
  Future<void> dismissByChannelKey(String key) => _awn.dismissNotificationsByChannelKey(key);
  @override
  Future<void> dismissByGroupKey(String key) => _awn.dismissNotificationsByGroupKey(key);
  @override
  Future<void> cancelByChannelKey(String key) => _awn.cancelNotificationsByChannelKey(key);
  @override
  Future<void> cancelByGroupKey(String key) => _awn.cancelNotificationsByGroupKey(key);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // The Linux runner shows its window only once Flutter draws a frame (the
  // Windows runner forces one): the suite pumps no widget, so the window would
  // never appear and the app would never be in the foreground. Draws one and
  // waits for the window to take the focus (resumed), as the lifecycle test
  // expects; past the timeout the suite goes on and that test tells.
  setUpAll(() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) return;
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
    runApp(const SizedBox.shrink());
    await binding.waitUntilFirstFrameRasterized;
    if (binding.lifecycleState == AppLifecycleState.resumed) return;
    final focused = Completer<void>();
    final listener = AppLifecycleListener(onResume: focused.complete);
    await focused.future.timeout(const Duration(seconds: 10), onTimeout: () {});
    listener.dispose();
  });
  defineCompatTests(V1Api());
}
