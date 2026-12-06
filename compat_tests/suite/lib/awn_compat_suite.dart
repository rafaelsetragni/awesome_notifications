/// Black-box compatibility suite.
///
/// The SAME tests run, unchanged, against the published awesome_notifications
/// 0.12 (the reference behavior) and against the 1.0 monorepo packages. Each
/// host app only provides a thin [CompatApi] adapter that maps these neutral
/// calls onto its library's public Dart API; the tests only see what an app
/// developer sees (return values, dates, events). Any difference is a breaking
/// change.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// Neutral input models
// ---------------------------------------------------------------------------

sealed class ScheduleSpec {
  const ScheduleSpec();
}

class CalendarSpec extends ScheduleSpec {
  final int? era, year, month, day, hour, minute, second, millisecond;
  final int? weekday, weekOfMonth, weekOfYear;
  final String? timeZone;
  final bool repeats;

  const CalendarSpec({
    this.era,
    this.year,
    this.month,
    this.day,
    this.hour,
    this.minute,
    this.second,
    this.millisecond,
    this.weekday,
    this.weekOfMonth,
    this.weekOfYear,
    this.timeZone,
    this.repeats = false,
  });
}

class IntervalSpec extends ScheduleSpec {
  final Duration interval;
  final String? timeZone;
  final bool repeats;

  const IntervalSpec(this.interval, {this.timeZone, this.repeats = false});
}

class LocalizationSpec {
  final String? title, body, summary;
  final Map<String, String>? buttonLabels;

  const LocalizationSpec({this.title, this.body, this.summary, this.buttonLabels});
}

class NotificationSpec {
  final int id;
  final String title, body;
  final String? summary;
  final Map<String, String> buttons; // key → label
  final String? titleLocKey, bodyLocKey;
  final List<String>? titleLocArgs, bodyLocArgs;
  final Map<String, LocalizationSpec>? localizations;
  final ScheduleSpec? schedule;

  /// `NotificationLayout` name (e.g. 'Messaging'); null = the default layout.
  final String? layout;
  final String? groupKey;

  /// Media player fields of the content.
  final Duration? duration;
  final double? progress, playbackSpeed;

  /// `NotificationPlayState` name (e.g. 'paused').
  final String? playState;

  /// Keys of [buttons] shown in the compact view (media player).
  final Set<String> compactButtons;

  /// `NotificationCategory` name (e.g. 'Call').
  final String? category;
  final bool? fullScreenIntent, wakeUpScreen, locked;

  const NotificationSpec({
    required this.id,
    this.title = 'Hello',
    this.body = 'World',
    this.summary,
    this.buttons = const {},
    this.titleLocKey,
    this.bodyLocKey,
    this.titleLocArgs,
    this.bodyLocArgs,
    this.localizations,
    this.schedule,
    this.layout,
    this.groupKey,
    this.duration,
    this.progress,
    this.playbackSpeed,
    this.playState,
    this.compactButtons = const {},
    this.category,
    this.fullScreenIntent,
    this.wakeUpScreen,
    this.locked,
  });
}

// ---------------------------------------------------------------------------
// Adapter contract
// ---------------------------------------------------------------------------

/// The channel every notification of the suite is created on.
const String compatChannelKey = 'compat_channel';

/// What each host app implements with its own library.
abstract class CompatApi {
  /// Label of the implementation under test (shown in failures).
  String get name;

  /// Initializes the plugin with [compatChannelKey] and wires the displayed
  /// listener to [CompatEvents.displayed].
  Future<void> initialize();

  Future<bool> isNotificationAllowed();

  /// Asks the user (used only where the runner can't pre-grant it: macOS).
  Future<bool> requestPermission();

  Future<bool> setLocalization(String? languageCode);
  Future<String> getLocalization();

  /// May throw; the suite records exceptions as part of the behavior.
  Future<bool> createNotification(NotificationSpec spec);

  Future<DateTime?> getNextDate(ScheduleSpec schedule, DateTime fixedDate);

  /// The scheduled notifications, as `NotificationModel.toMap()`.
  Future<List<Map<String, dynamic>>> listScheduledNotifications();

  Future<void> cancelSchedule(int id);
  Future<void> cancelSchedulesByChannelKey(String channelKey);
  Future<void> cancelAllSchedules();
  Future<void> cancelAll();
  Future<void> dismiss(int id);

  /// `isNotificationActiveOnStatusBar` / `getAllActiveNotificationIdsOnStatusBar`.
  Future<bool> isActiveOnStatusBar(int id);
  Future<List<int>> activeIdsOnStatusBar();

  /// `getPermissionStatusList` (0.12.1), as permission name → status name.
  Future<Map<String, String>> permissionStatuses(List<String> permissions);

  // Every other core call of 0.12.1.
  Future<int> getBadge();
  Future<void> setBadge(int amount);
  Future<int> incrementBadge();
  Future<int> decrementBadge();
  Future<void> resetBadge();
  Future<String> lifeCycle();
  Future<List<String>> checkPermissions(List<String> permissions, {String? channelKey});
  Future<List<String>> shouldShowRationale(List<String> permissions);
  Future<void> setChannel(String key, {bool showBadge = false});
  Future<bool> removeChannel(String key);
  Future<bool> hasDrawable(String reference);
  Future<List<String>> timeZones();
  Future<bool> createSimple(int id,
      {String? title, String? body, String? channelKey, String? groupKey, int? badge,
      bool displayOnForeground = true});
  Future<bool> createFromJson(Map<String, dynamic> json);
  Future<String?> initialAction();

  // Android foreground service. The start isn't awaited: 0.12.1 never answers it.
  void startForegroundService(int id, {required String title, String? startMode});
  Future<void> stopForegroundService(int id);
  Future<void> cancel(int id);
  Future<void> dismissAll();
  Future<void> dismissByChannelKey(String key);
  Future<void> dismissByGroupKey(String key);
  Future<void> cancelByChannelKey(String key);
  Future<void> cancelByGroupKey(String key);
}

/// Events published by the adapters' static listeners.
class CompatEvents {
  /// `ReceivedNotification.toMap()` of every displayed notification.
  static final StreamController<Map<String, dynamic>> displayed =
      StreamController<Map<String, dynamic>>.broadcast();
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Everything an app sees of a returned DateTime: its wall clock AND whether
/// it is flagged UTC (both change how the app reads it).
String describeDate(DateTime? date) {
  if (date == null) return 'null';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}:${two(date.second)}'
      '${date.isUtc ? ' UTC' : ' local'}';
}

/// Every device runs the suite in this time zone (run_compat.sh pins it), so
/// local DateTimes are comparable across machines.
const String deviceTimeZone = 'America/Sao_Paulo';

/// The fixed "now" every date test starts from: a Sunday.
final DateTime fixedDate = DateTime.utc(2026, 7, 5, 8, 30);

Future<String> _outcome(Future<bool> Function() call) async {
  try {
    return (await call()).toString();
  } catch (e) {
    return 'exception';
  }
}

int _nextId = 1000;
int _id() => _nextId++;

Future<Map<String, dynamic>?> _createAndAwaitDisplayed(
    CompatApi api, NotificationSpec spec) async {
  final shown = CompatEvents.displayed.stream
      .firstWhere((event) => event['id'] == spec.id)
      .timeout(const Duration(seconds: 10), onTimeout: () => <String, dynamic>{});
  final created = await api.createNotification(spec);
  if (!created) return null;
  final event = await shown;
  return event.isEmpty ? null : event;
}

/// The id the notification was displayed with, matched by its (unique) body:
/// the messaging layouts may display it under another notification's id.
Future<int?> _displayedId(CompatApi api, NotificationSpec spec) async {
  final shown = CompatEvents.displayed.stream
      .firstWhere((event) => event['body'] == spec.body)
      .timeout(const Duration(seconds: 10), onTimeout: () => <String, dynamic>{});
  if (!await api.createNotification(spec)) return null;
  final event = await shown;
  return event.isEmpty ? null : event['id'] as int?;
}

/// The displayed event of a notification, matched by its (unique) body.
Future<Map<String, dynamic>?> _displayedEvent(CompatApi api, NotificationSpec spec) async {
  final shown = CompatEvents.displayed.stream
      .firstWhere((event) => event['body'] == spec.body)
      .timeout(const Duration(seconds: 10), onTimeout: () => <String, dynamic>{});
  if (!await api.createNotification(spec)) return null;
  final event = await shown;
  return event.isEmpty ? null : event;
}

// ---------------------------------------------------------------------------
// The suite
// ---------------------------------------------------------------------------

void defineCompatTests(CompatApi api) {
  setUpAll(() async {
    expect(DateTime(2026, 7, 5).timeZoneOffset, const Duration(hours: -3),
        reason: 'run the suite with the device in $deviceTimeZone (run_compat.sh)');
    await api.initialize();
    // The runner script grants the notification permission right after the
    // app is installed; wait for it instead of prompting. macOS and a real
    // iPhone can't be pre-granted: ask once (the answer persists for the app).
    if ((Platform.isMacOS || Platform.isIOS) && !await api.isNotificationAllowed()) {
      await api.requestPermission();
    }
    for (var i = 0; i < 60 && !await api.isNotificationAllowed(); i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    expect(await api.isNotificationAllowed(), isTrue,
        reason: 'notification permission must be granted for ${api.name}');
  });

  tearDown(() async {
    await api.cancelAll();
    await api.setLocalization(null);
  });

  group('localization language', () {
    test('defaults to the system language, lowercase', () async {
      await api.setLocalization(null);
      final language = await api.getLocalization();
      expect(language, isNotEmpty);
      expect(language, language.toLowerCase());
    });

    test('stores the given code lowercased', () async {
      expect(await api.setLocalization('PT-BR'), isTrue);
      expect(await api.getLocalization(), 'pt-br');
    });

    test('an empty code', () async {
      final system = await () async {
        await api.setLocalization(null);
        return api.getLocalization();
      }();
      expect(await api.setLocalization(''), isTrue);
      final language = await api.getLocalization();
      expect(language == system ? 'system' : 'stored "$language"', 'stored ""');
    });
  });

  group('localizations block', () {
    Future<Map<String, dynamic>?> show(String language,
        Map<String, LocalizationSpec> localizations,
        {String? titleLocKey, List<String>? titleLocArgs}) async {
      await api.setLocalization(language);
      return _createAndAwaitDisplayed(
          api,
          NotificationSpec(
            id: _id(),
            summary: 'Summary',
            buttons: const {'YES': 'Yes'},
            localizations: localizations,
            titleLocKey: titleLocKey,
            titleLocArgs: titleLocArgs,
          ));
    }

    test('translates title, body and summary', () async {
      final shown = await show('pt-br', {
        'pt-br': const LocalizationSpec(title: 'Olá', body: 'Mundo', summary: 'Resumo'),
      });
      expect([shown?['title'], shown?['body'], shown?['summary']],
          ['Olá', 'Mundo', 'Resumo']);
    });

    test('empty translations keep the original', () async {
      final shown = await show('pt-br', {'pt-br': const LocalizationSpec(title: '')});
      expect(shown?['title'], 'Hello');
    });

    test('language without a translation keeps the original', () async {
      final shown = await show('fr', {'pt-br': const LocalizationSpec(title: 'Olá')});
      expect(shown?['title'], 'Hello');
    });

    for (final (language, key) in [
      ('pt-br', 'pt'),
      ('pt', 'pt-br'),
      ('pt-br', 'pt_BR'),
      ('pt-br', 'PT-BR'),
      ('PT_BR', 'pt-br'),
      ('pt-br', 'pt-pt'),
      ('en', 'english'),
    ]) {
      test('language "$language" with key "$key"', () async {
        final shown = await show(language, {key: const LocalizationSpec(title: 'Translated')});
        expect(shown?['title'], _matchTable['$language|$key']);
      });
    }

    test('picks among several candidates', () async {
      final shown = await show('pt', {
        'pt-pt': const LocalizationSpec(title: 'PT'),
        'pt-br': const LocalizationSpec(title: 'BR'),
      });
      expect(shown?['title'], 'BR');
    });
  });

  group('localization keys', () {
    Future<Map<String, dynamic>?> show(String language, NotificationSpec spec) async {
      await api.setLocalization(language);
      return _createAndAwaitDisplayed(api, spec);
    }

    test('title and body keys with one argument', () async {
      final shown = await show(
          'pt-br',
          NotificationSpec(
            id: _id(),
            titleLocKey: 'compat_greeting',
            titleLocArgs: const ['Ana'],
            bodyLocKey: 'compat_plain',
          ));
      expect([shown?['title'], shown?['body']], ['Olá, Ana!', 'Texto simples']);
    });

    test('follows the chosen language, not the device one', () async {
      final shown = await show(
          'es',
          NotificationSpec(
              id: _id(), titleLocKey: 'compat_greeting', titleLocArgs: const ['Ana']));
      expect(shown?['title'], '¡Hola, Ana!');
    });

    test('a key with two arguments', () async {
      final shown = await show(
          'pt-br',
          NotificationSpec(
              id: _id(), titleLocKey: 'compat_news', titleLocArgs: const ['Ana', '3']));
      expect(shown?['title'], _locKeyTable['two-args']);
    });

    test('an unknown key', () async {
      final shown = await show('pt-br', NotificationSpec(id: _id(), titleLocKey: 'compat_missing'));
      expect(shown?['title'], _locKeyTable['unknown']);
    });

    test('the localizations block wins over the key', () async {
      final shown = await show(
          'pt-br',
          NotificationSpec(
            id: _id(),
            titleLocKey: 'compat_greeting',
            titleLocArgs: const ['Ana'],
            bodyLocKey: 'compat_plain',
            localizations: const {'pt-br': LocalizationSpec(title: 'Do bloco')},
          ));
      expect([shown?['title'], shown?['body']], ['Do bloco', 'Texto simples']);
    });
  });

  group('messaging layouts', () {
    NotificationSpec message(int id,
            {String layout = 'Messaging',
            String? groupKey = 'compat_chat',
            String title = 'Ana',
            String? summary}) =>
        NotificationSpec(
            id: id,
            title: title,
            body: 'message $id',
            summary: summary,
            layout: layout,
            groupKey: groupKey);

    test('messages of a group are shown under the first one\'s id', () async {
      final a = _id(), b = _id();
      final first = await _displayedId(api, message(a));
      final second = await _displayedId(api, message(b));
      // 0.12 Android stacks the conversation in one notification; iOS only
      // threads the messages, each under its own id.
      expect('$first $second', p(android: '$a $a', ios: '$a $b'));
    });

    test('a MessagingGroup message joins the same group', () async {
      final a = _id(), b = _id();
      await _displayedId(api, message(a));
      final group = await _displayedId(
          api, message(b, layout: 'MessagingGroup', summary: 'Family'));
      expect('$group', p(android: '$a', ios: '$b'));
    });

    test('without a groupKey every message keeps its id', () async {
      final a = _id(), b = _id();
      final first = await _displayedId(api, message(a, groupKey: null));
      final second = await _displayedId(api, message(b, groupKey: null));
      expect('$first $second', '$a $b');
    });

    test('without a title the message keeps its id', () async {
      final a = _id(), b = _id();
      await _displayedId(api, message(a));
      expect(await _displayedId(api, message(b, title: '')), b);
    });

    test('once the group left the screen a message keeps its id', () async {
      final a = _id(), b = _id();
      await _displayedId(api, message(a));
      await api.dismiss(a);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(await _displayedId(api, message(b)), b);
    });
  });

  group('call notifications', () {
    String fields(Map<String, dynamic>? shown) => [
          for (final key in ['category', 'fullScreenIntent', 'wakeUpScreen', 'locked'])
            '$key=${shown?[key]}'
        ].join(' ');

    test('a Call category is displayed with its fields', () async {
      final shown = await _displayedEvent(
          api,
          NotificationSpec(
              id: _id(),
              body: 'call ${_nextId}',
              category: 'Call',
              fullScreenIntent: true,
              wakeUpScreen: true,
              locked: true,
              buttons: const {'ACCEPT': 'Accept', 'REJECT': 'Reject'}));
      // 0.12 events never carry `locked`; iOS events don't carry the
      // category either, and its full screen / wake up read false.
      expect(
          fields(shown),
          p(
              android: 'category=Call fullScreenIntent=true wakeUpScreen=true locked=null',
              ios: 'category=null fullScreenIntent=false wakeUpScreen=false locked=null'));
    });

    test('an Alarm category', () async {
      final shown = await _displayedEvent(
          api, NotificationSpec(id: _id(), body: 'alarm ${_nextId}', category: 'Alarm'));
      expect(
          fields(shown),
          p(
              android: 'category=Alarm fullScreenIntent=false wakeUpScreen=false locked=null',
              ios: 'category=null fullScreenIntent=false wakeUpScreen=false locked=null'));
    });

    test('a locked notification is still dismissed by its id', () async {
      final id = _id();
      await _displayedEvent(api, NotificationSpec(id: id, body: 'locked $id', locked: true));
      await api.dismiss(id);
      // Nothing to observe but that dismiss completes without an exception.
      expect(true, isTrue);
    });
  });

  group('status bar', () {
    test('a displayed notification is active until dismissed', () async {
      final id = _id();
      await _displayedEvent(api, NotificationSpec(id: id, body: 'status bar $id'));
      final shown = await _outcome(() => api.isActiveOnStatusBar(id));
      final listed = await _outcome(() async => (await api.activeIdsOnStatusBar()).contains(id));
      await api.dismiss(id);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final gone = await _outcome(() => api.isActiveOnStatusBar(id));
      // 0.12 always threw: Android hit a NullPointerException in its
      // StatusBarManager (a null Context) and iOS had no native method. 1.0
      // answers on every platform: a deliberate fix, approved 2026-11-28.
      expect('$shown $listed $gone',
          api.name.contains('0.12') ? 'exception exception exception' : 'true true false');
    });
  });

  group('core calls (0.12.1)', () {
    Future<Set<int>> displayedOf(Future<void> Function() action,
        {Duration wait = const Duration(seconds: 4)}) async {
      final ids = <int>{};
      final sub = CompatEvents.displayed.stream.listen((e) => ids.add(e['id'] as int));
      await action();
      await Future<void>.delayed(wait);
      await sub.cancel();
      return ids;
    }

    Future<String> outcome(Future<Object?> Function() call) async {
      try {
        return '${await call()}';
      } catch (_) {
        return 'exception';
      }
    }

    test('getGlobalBadgeCounter / setGlobalBadgeCounter', () async {
      await api.setBadge(5);
      expect(await api.getBadge(), 5);
    });

    test('incrementGlobalBadgeCounter', () async {
      await api.setBadge(5);
      expect(await api.incrementBadge(), 6);
      expect(await api.getBadge(), 6);
    });

    test('decrementGlobalBadgeCounter never goes below zero', () async {
      await api.setBadge(1);
      expect(await api.decrementBadge(), 0);
      expect(await api.decrementBadge(), 0);
    });

    test('resetGlobalBadge', () async {
      await api.setBadge(5);
      await api.resetBadge();
      expect(await api.getBadge(), 0);
    });

    test('every increment and decrement in a row counts', () async {
      await api.setBadge(5);
      expect([for (var i = 0; i < 10; i++) await api.incrementBadge()],
          [for (var i = 6; i <= 15; i++) i]);
      expect([for (var i = 0; i < 5; i++) await api.decrementBadge()],
          [for (var i = 14; i >= 10; i--) i]);
      await api.resetBadge();
      expect(await api.getBadge(), 0);
      await api.setBadge(3);
      expect(await api.getBadge(), 3);
      await api.resetBadge();
    });

    test('a negative badge', () async {
      expect(await outcome(() => api.setBadge(-1)), p(android: 'exception', ios: 'null'));
      await api.resetBadge();
    });

    test('a channel showing badges adds one per notification', () async {
      await api.setChannel('compat_badge', showBadge: true);
      await api.resetBadge();
      await displayedOf(() => api.createSimple(_id(), title: 'b', channelKey: 'compat_badge'));
      expect(await api.getBadge(), 1);
      await api.resetBadge();
    });

    test('the content badge sets the counter', () async {
      await api.resetBadge();
      await displayedOf(() => api.createSimple(_id(), title: 'b', badge: 7));
      expect(await api.getBadge(), 7);
      await api.resetBadge();
    });

    test('getAppLifeCycle', () async {
      // iOS 0.12.1 had no native handler for it (always threw); 1.0.0 answers.
      expect(await outcome(api.lifeCycle),
          api.name.contains('0.12') ? p(android: 'Foreground', ios: 'exception') : 'Foreground');
    });

    test('checkPermissionList', () async {
      final allowed = await api.checkPermissions(const ['Alert', 'Sound', 'Vibration']);
      expect(allowed, const ['Alert', 'Sound', 'Vibration']);
    });

    test('checkPermissionList of an unknown channel', () async {
      expect(
          await outcome(() => api.checkPermissions(const ['Alert'], channelKey: 'compat_none')),
          p(android: 'exception', ios: '[]'));
    });

    test('shouldShowRationaleToRequest', () async {
      expect(await api.shouldShowRationale(const ['Alert', 'Sound', 'Vibration']), isEmpty);
    });

    test('setChannel and removeChannel', () async {
      await api.setChannel('compat_gone');
      expect(await api.removeChannel('compat_gone'), isTrue);
      // 0.12.1 answers true even when there was nothing to remove.
      expect(await api.removeChannel('compat_gone'), isTrue);
      expect(await outcome(() => api.removeChannel('')), p(android: 'exception', ios: 'false'));
    });

    test('getDrawableData', () async {
      expect(await outcome(() => api.hasDrawable('resource://drawable/compat_none')),
          p(android: 'exception', ios: 'false'));
    });

    test('getLocalTimeZoneIdentifier and getUtcTimeZoneIdentifier', () async {
      expect(await api.timeZones(), [deviceTimeZone, 'GMT']);
    });

    test('createNotification with a title only and a body only', () async {
      final a = _id(), b = _id();
      final ids = await displayedOf(() async {
        expect(await api.createSimple(a, title: 'only'), isTrue);
        expect(await api.createSimple(b, body: 'only'), isTrue);
      });
      expect(ids, {a, b});
    });

    test('createNotification without title and body', () async {
      final id = _id();
      late String created;
      final ids = await displayedOf(() async => created = await outcome(() => api.createSimple(id)));
      // iOS 0.12.1 emits its displayed event all the same.
      expect('$created $ids', p(android: 'true {}', ios: 'true {$id}'));
    });

    test('displayOnForeground: false', () async {
      final id = _id();
      late String created;
      final ids = await displayedOf(() async => created =
          await outcome(() => api.createSimple(id, title: 'hidden', displayOnForeground: false)));
      expect('$created ${ids.contains(id)}', 'true true');
    });

    test('createNotificationFromJsonData', () async {
      final id = _id();
      final ids = await displayedOf(() async => expect(
          await api.createFromJson({
            'content': '{"id":$id,"channelKey":"$compatChannelKey","title":"json"}'
          }),
          isTrue));
      expect(ids, contains(id));
    });

    test('createNotificationFromJsonData without content', () async {
      expect(await outcome(() => api.createFromJson({'nothing': 'here'})), 'false');
    });

    test('createNotification on an unknown channel', () async {
      expect(await outcome(() => api.createSimple(_id(), title: 't', channelKey: 'compat_none')),
          'exception');
    });

    test('getInitialNotificationAction of a normal launch', () async {
      expect(await api.initialAction(), isNull);
    });

    test('cancel, dismissAll, and by channel and group', () async {
      await api.createSimple(_id(), title: 'x', groupKey: 'g');
      await api.cancel(_nextId - 1);
      await api.dismissByChannelKey(compatChannelKey);
      await api.dismissByGroupKey('g');
      await api.cancelByChannelKey(compatChannelKey);
      await api.cancelByGroupKey('g');
      await api.dismissAll();
    });
  });

  group('foreground service (0.12.1)', skip: !Platform.isAndroid, () {
    Future<List<Map>> displayedOf(int id, void Function() action) async {
      final events = <Map>[];
      final sub = CompatEvents.displayed.stream.listen((e) {
        if (e['id'] == id) events.add(e);
      });
      action();
      await Future<void>.delayed(const Duration(seconds: 4));
      await sub.cancel();
      return events;
    }

    test('startAndroidForegroundService shows its notification', () async {
      final id = _id();
      final events = await displayedOf(id, () => api.startForegroundService(id, title: 'service'));
      expect([for (final e in events) e['title']], ['service']);
      await api.stopForegroundService(id);
    });

    test('every start mode 0.12.1 accepts', () async {
      for (final mode in const ['stick', 'stickCompatibility', 'notStick']) {
        final id = _id();
        final events = await displayedOf(
            id, () => api.startForegroundService(id, title: mode, startMode: mode));
        expect(events, hasLength(1), reason: mode);
        await api.stopForegroundService(id);
      }
    });

    test('stopForeground of a service that is not running', () async {
      await api.stopForegroundService(_id());
    });
  });

  group('permission statuses (0.12.1)', () {
    test('the granted notification permissions and critical alerts', () async {
      final statuses = await api.permissionStatuses(
          const ['Alert', 'Sound', 'Badge', 'Vibration', 'Light', 'CriticalAlert']);
      expect(
          ([for (final e in statuses.entries) '${e.key}=${e.value}']..sort()).join(' '),
          // Android 0.12.1, with the permission granted by `pm grant` (never
          // requested in the app): the requested-once permissions read as
          // not determined.
          //
          // The one documented exception to the Android reference: Windows
          // and Linux allow the same permissions on this channel, but have no
          // permission to request, so the ones the channel doesn't allow
          // read as denied, never as not determined.
          Platform.isWindows || Platform.isLinux
              ? 'Alert=denied Badge=denied CriticalAlert=denied '
                  'Light=granted Sound=granted Vibration=granted'
              : p(
                  android: 'Alert=notDetermined Badge=notDetermined CriticalAlert=notDetermined '
                      'Light=granted Sound=granted Vibration=granted',
                  ios: 'Alert=granted Badge=granted CriticalAlert=notDetermined '
                      'Light=granted Sound=granted Vibration=granted'));
    });
  });

  group('media player layout', () {
    NotificationSpec media(int id,
            {String? groupKey = 'compat_media',
            Duration? duration,
            double? progress,
            double? playbackSpeed,
            String? playState,
            Map<String, String> buttons = const {},
            Set<String> compactButtons = const {}}) =>
        NotificationSpec(
            id: id,
            title: 'Bright Sharp',
            body: 'track $id',
            layout: 'MediaPlayer',
            groupKey: groupKey,
            duration: duration,
            progress: progress,
            playbackSpeed: playbackSpeed,
            playState: playState,
            buttons: buttons,
            compactButtons: compactButtons);

    String fields(Map<String, dynamic>? shown) => [
          for (final key in ['duration', 'progress', 'playState', 'playbackSpeed'])
            '$key=${shown?[key]}'
        ].join(' ');

    test('is displayed with its media fields', () async {
      final shown = await _displayedEvent(
          api,
          media(_id(),
              duration: const Duration(minutes: 4, seconds: 21),
              progress: 25,
              playbackSpeed: 1,
              playState: 'paused'));
      // 0.12 never carries the media fields in its events, even when sent.
      expect(fields(shown), 'duration=null progress=null playState=null playbackSpeed=null');
    });

    test('without media fields', () async {
      expect(fields(await _displayedEvent(api, media(_id()))),
          'duration=null progress=null playState=null playbackSpeed=null');
    });

    test('media of a group are shown under the first one\'s id', () async {
      final a = _id(), b = _id();
      final first = await _displayedEvent(api, media(a));
      final second = await _displayedEvent(api, media(b));
      // 0.12 Android shows the group's player in one notification; iOS shows
      // each one under its own id.
      expect('${first?['id']} ${second?['id']}', p(android: '$a $a', ios: '$a $b'));
    });

    test('without a groupKey each keeps its id', () async {
      final a = _id(), b = _id();
      final first = await _displayedEvent(api, media(a, groupKey: null));
      final second = await _displayedEvent(api, media(b, groupKey: null));
      expect('${first?['id']} ${second?['id']}', '$a $b');
    });

    test('with compact view buttons', () async {
      final shown = await _displayedEvent(
          api,
          media(_id(),
              buttons: {'MEDIA_PREV': 'Previous', 'MEDIA_PLAY': 'Play', 'MEDIA_NEXT': 'Next'},
              compactButtons: {'MEDIA_PLAY', 'MEDIA_NEXT'}));
      expect(shown != null, isTrue);
    });
  });

  group('getNextDate', () {
    for (final entry in _nextDateTable.entries) {
      test(entry.key, () async {
        final (schedule, expected) = entry.value;
        expect(describeDate(await api.getNextDate(schedule, fixedDate)), expected);
      });
    }
  });

  group('scheduling', () {
    for (final entry in _createTable.entries) {
      test('create: ${entry.key}', () async {
        final (schedule, expected) = entry.value;
        final id = _id();
        final created = await _outcome(
            () => api.createNotification(NotificationSpec(id: id, schedule: schedule)));
        final listed = (await api.listScheduledNotifications())
            .any((model) => (model['content'] as Map?)?['id'] == id);
        expect('$created, listed=$listed', expected);
      });
    }

    test('lists the schedule as it was given', () async {
      final id = _id();
      await api.createNotification(NotificationSpec(
          id: id,
          schedule: const CalendarSpec(
              hour: 9, minute: 15, second: 0, timeZone: 'UTC', repeats: true)));
      final model = (await api.listScheduledNotifications())
          .firstWhere((m) => (m['content'] as Map?)?['id'] == id);
      final schedule = Map<String, dynamic>.from(model['schedule'] as Map);
      expect([
        schedule['hour'],
        schedule['minute'],
        schedule['second'],
        schedule['timeZone'],
        schedule['repeats'],
      // 0.12 iOS lists the device time zone instead of the given one.
      ], [9, 15, 0, p(android: 'UTC', ios: 'America/Sao_Paulo'), true]);
    });

    test('a calendar schedule keeps its ISO weekday when listed', () async {
      final id = _id();
      await api.createNotification(NotificationSpec(
          id: id, schedule: const CalendarSpec(weekday: 1, hour: 10, timeZone: 'UTC')));
      final model = (await api.listScheduledNotifications())
          .firstWhere((m) => (m['content'] as Map?)?['id'] == id);
      expect((model['schedule'] as Map)['weekday'], 1);
    });

    test('cancelSchedulesByChannelKey removes the channel schedules', () async {
      const schedule = IntervalSpec(Duration(hours: 1), repeats: true);
      await api.createNotification(NotificationSpec(id: _id(), schedule: schedule));
      await api.cancelSchedulesByChannelKey(compatChannelKey);
      expect(await api.listScheduledNotifications(), isEmpty);
    });

    test('cancelAllSchedules removes every schedule', () async {
      const schedule = IntervalSpec(Duration(hours: 1), repeats: true);
      await api.createNotification(NotificationSpec(id: _id(), schedule: schedule));
      await api.createNotification(NotificationSpec(id: _id(), schedule: schedule));
      await api.cancelAllSchedules();
      expect(await api.listScheduledNotifications(), isEmpty);
    });

    test('cancelSchedule removes only that schedule', () async {
      final a = _id(), b = _id();
      const schedule = IntervalSpec(Duration(hours: 1), repeats: true);
      await api.createNotification(NotificationSpec(id: a, schedule: schedule));
      await api.createNotification(NotificationSpec(id: b, schedule: schedule));
      await api.cancelSchedule(a);
      final ids = (await api.listScheduledNotifications())
          .map((m) => (m['content'] as Map?)?['id'])
          .toList();
      expect([ids.contains(a), ids.contains(b)], [false, true]);
    });
  });
}

// ---------------------------------------------------------------------------
// Expected behavior (the 0.12 reference)
// ---------------------------------------------------------------------------
//
// Recorded from awesome_notifications 0.12 itself. 0.12 did not always behave
// the same on Android and iOS; where it differed, [p] keeps each platform's
// own reference, because what matters is that an app sees no change when it
// moves from 0.12 to 1.0 on the platform it runs on.

/// The reference value for the current platform.
///
/// 0.12 had no macOS implementation; macOS runs the same Apple code as iOS, so
/// it is held to the 0.12 iOS reference.
String p({required String android, required String ios}) =>
    Platform.isIOS || Platform.isMacOS ? ios : android;

/// language|key → displayed title ('Hello' = not translated).
final Map<String, String> _matchTable = {
  'pt-br|pt': 'Translated',
  'pt|pt-br': 'Translated',
  'pt-br|pt_BR': p(android: 'Translated', ios: 'Hello'),
  'pt-br|PT-BR': 'Translated',
  'PT_BR|pt-br': 'Translated',
  'pt-br|pt-pt': 'Hello',
  'en|english': 'Hello',
};

final Map<String, String> _locKeyTable = {
  // 0.12 Android formats one argument at a time, so two placeholders fail
  // and the original title is kept.
  'two-args': p(android: 'Hello', ios: 'Ana tem 3 novidades'),
  // 0.12 iOS shows NSLocalizedString's answer for a missing key: the key.
  'unknown': p(android: 'Hello', ios: 'compat_missing'),
};

/// name → (schedule, describeDate(result)) from [fixedDate] (Sunday
/// 2026-07-05 08:30:00 UTC).
final Map<String, (ScheduleSpec, String)> _nextDateTable = {
  'interval of 90 s': (
    const IntervalSpec(Duration(seconds: 90), timeZone: 'UTC'),
    p(android: '2026-07-05 08:31:30 local', ios: '2026-07-05 05:31:30 local')
  ),
  'calendar 09:00:00 UTC': (
    const CalendarSpec(hour: 9, minute: 0, second: 0, timeZone: 'UTC'),
    '2026-07-05 09:00:00 local'
  ),
  'calendar 09:00:00 São Paulo': (
    const CalendarSpec(hour: 9, minute: 0, second: 0, timeZone: 'America/Sao_Paulo'),
    // 0.12 answers the wall clock of the schedule's time zone.
    p(android: '2026-07-05 09:00:00 local', ios: '2026-07-05 09:00:00 local')
  ),
  'only hour': (const CalendarSpec(hour: 9, timeZone: 'UTC'), '2026-07-05 09:00:00 local'),
  // 0.12 Android: the second is free, so 08:30:00 + 1 s still matches.
  'only minute': (
    const CalendarSpec(minute: 30, timeZone: 'UTC'),
    p(android: '2026-07-05 08:30:01 local', ios: '2026-07-05 06:30:00 local')
  ),
  'only second': (
    const CalendarSpec(second: 15, timeZone: 'UTC'),
    p(android: '2026-07-05 08:30:15 local', ios: '2026-07-05 05:30:15 local')
  ),
  'only day': (const CalendarSpec(day: 10, timeZone: 'UTC'), '2026-07-10 00:00:00 local'),
  'weekday 1': (
    const CalendarSpec(weekday: 1, hour: 10, timeZone: 'UTC'),
    '2026-07-06 10:00:00 local'
  ),
  'weekday 7': (
    const CalendarSpec(weekday: 7, hour: 10, timeZone: 'UTC'),
    '2026-07-05 10:00:00 local'
  ),
  'week of year 28': (
    const CalendarSpec(weekOfYear: 28, weekday: 3, timeZone: 'UTC'),
    '2026-07-08 00:00:00 local'
  ),
  'February 29': (
    const CalendarSpec(month: 2, day: 29, hour: 12, timeZone: 'UTC'),
    p(android: '2028-02-29 12:00:00 local', ios: '2027-03-01 00:00:00 local')
  ),
  'past date': (
    const CalendarSpec(year: 2020, month: 1, day: 1, hour: 0, timeZone: 'UTC'),
    'null'
  ),
  'future date': (
    const CalendarSpec(year: 2027, month: 2, day: 1, hour: 8, timeZone: 'UTC'),
    '2027-02-01 08:00:00 local'
  ),
  'repeating interval of 90 s': (
    const IntervalSpec(Duration(seconds: 90), timeZone: 'UTC', repeats: true),
    p(android: '2026-07-05 08:31:30 local', ios: '2026-07-05 05:31:30 local')
  ),
  'interval in São Paulo': (
    const IntervalSpec(Duration(seconds: 90), timeZone: 'America/Sao_Paulo'),
    p(android: '2026-07-05 08:31:30 local', ios: '2026-07-05 05:31:30 local')
  ),
  'hour and minute only': (
    const CalendarSpec(hour: 9, minute: 15, timeZone: 'UTC'),
    '2026-07-05 09:15:00 local'
  ),
  'month only': (const CalendarSpec(month: 9, timeZone: 'UTC'), '2026-09-01 00:00:00 local'),
  'same minute already passed': (
    const CalendarSpec(hour: 8, minute: 30, second: 0, timeZone: 'UTC'),
    p(android: '2026-07-06 08:30:00 local', ios: '2026-07-05 08:30:00 local')
  ),
  'New York across DST': (
    const CalendarSpec(hour: 9, minute: 0, second: 0, timeZone: 'America/New_York'),
    p(android: '2026-07-05 09:00:00 local', ios: '2026-07-05 09:00:00 local')
  ),
};

/// name → (schedule, "createNotification result, listed=...").
final Map<String, (ScheduleSpec, String)> _createTable = {
  // 0.12 Android answers false for a scheduled notification, yet schedules it.
  'interval 1 h': (
    const IntervalSpec(Duration(hours: 1)),
    p(android: 'false, listed=true', ios: 'true, listed=true')
  ),
  'repeating interval of 30 s': (
    const IntervalSpec(Duration(seconds: 30), repeats: true),
    'exception, listed=false'
  ),
  'interval of 0 s': (const IntervalSpec(Duration.zero), 'exception, listed=false'),
  'calendar in the past': (
    const CalendarSpec(year: 2020, month: 1, day: 1, hour: 0),
    'false, listed=false'
  ),
  'invalid hour 24': (const CalendarSpec(hour: 24), 'exception, listed=false'),
  'empty calendar': (const CalendarSpec(), 'exception, listed=false'),
  'repeating interval of 60 s': (
    const IntervalSpec(Duration(seconds: 60), repeats: true),
    p(android: 'false, listed=true', ios: 'true, listed=true')
  ),
  'repeating calendar': (
    const CalendarSpec(second: 0, repeats: true),
    p(android: 'false, listed=true', ios: 'true, listed=true')
  ),
};
