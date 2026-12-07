import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications/src/web/web_notifications_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class ShownNotification {
  ShownNotification(this.options, this.onClick, this.onClose);
  final WebNotificationOptions options;
  final void Function(String buttonKey) onClick;
  final void Function() onClose;
}

class FakeWebApi implements WebNotificationApi {
  @override
  String? permission = 'granted';
  String? grantOnRequest = 'granted';
  int requests = 0;
  bool refuse = false;
  @override
  bool pageVisible = true;
  int focused = 0;
  final Map<String, ShownNotification> shown = {};
  final List<String> closed = [];
  final List<int> badges = [];
  final Map<String, String> storage = {};
  @override
  bool hasActions = false;
  String? preparedWith;
  List<Map<String, dynamic>> stillShown = [];
  WebNotificationEvent? launch;
  void Function(WebNotificationEvent event)? eventHandler;

  @override
  Future<void> prepare(String serviceWorkerUrl) async =>
      preparedWith = serviceWorkerUrl;

  @override
  String get pageUrl => 'https://app.example/#/home';

  @override
  Future<List<Map<String, dynamic>>> shownModels() async => stillShown;

  @override
  WebNotificationEvent? takeLaunchEvent() {
    final event = launch;
    launch = null;
    return event;
  }

  @override
  set onEvent(void Function(WebNotificationEvent event)? handler) =>
      eventHandler = handler;

  @override
  Future<String?> requestPermission() async {
    requests++;
    if (permission != null) permission = grantOnRequest;
    return permission;
  }

  @override
  bool show(String tag, WebNotificationOptions options,
      {required void Function(String buttonKey) onClick,
      required void Function() onClose}) {
    if (refuse) return false;
    shown[tag] = ShownNotification(options, onClick, onClose);
    return true;
  }

  @override
  void close(String tag) {
    shown.remove(tag);
    closed.add(tag);
  }

  @override
  void focusPage() => focused++;

  @override
  String get localTimeZone => 'America/Sao_Paulo';

  @override
  void setAppBadge(int count) => badges.add(count);

  @override
  String? read(String key) => storage[key];

  @override
  void write(String key, String? value) =>
      value == null ? storage.remove(key) : storage[key] = value;

  /// The user clicks the body of the notification of [id].
  void click(int id, [String buttonKey = '']) =>
      shown[WebNotificationsEngine.tagOf(id)]!.onClick(buttonKey);

  /// The user closes the notification of [id].
  void userClose(int id) =>
      shown.remove(WebNotificationsEngine.tagOf(id))!.onClose();
}

Map<String, dynamic> model(Map<String, dynamic> content) => {
      NOTIFICATION_CONTENT: {
        NOTIFICATION_ID: 1,
        NOTIFICATION_CHANNEL_KEY: 'basic',
        NOTIFICATION_TITLE: 'Title',
        NOTIFICATION_BODY: 'Body',
        ...content,
      },
    };

void main() {
  late FakeWebApi api;
  late WebNotificationsEngine engine;
  late List<ReceivedNotification> created, displayed;
  late List<ReceivedAction> actions, dismissed;

  setUp(() {
    api = FakeWebApi();
    engine = WebNotificationsEngine(api,
        assetUrl: (key) => 'assets/$key',
        now: () => DateTime.utc(2026, 11, 29, 12));
    engine.setChannel({NOTIFICATION_CHANNEL_KEY: 'basic'});
    engine.setChannel({NOTIFICATION_CHANNEL_KEY: 'other'});
    created = [];
    displayed = [];
    actions = [];
    dismissed = [];
    engine
      ..createdHandler = (n) async {
        created.add(n);
      }
      ..displayedHandler = (n) async {
        displayed.add(n);
      }
      ..actionHandler = (a) async {
        actions.add(a);
      }
      ..dismissedHandler = (a) async {
        dismissed.add(a);
      };
  });

  group('channels', () {
    test('initialize keeps the channels by key', () {
      expect(
          engine.initialize([
            {NOTIFICATION_CHANNEL_KEY: 'basic', NOTIFICATION_PLAY_SOUND: false},
            {NOTIFICATION_CHANNEL_NAME: 'no key'},
          ]),
          isTrue);
      expect(engine.channel('basic')?[NOTIFICATION_PLAY_SOUND], isFalse);
      expect(engine.channel(null), isNull);
    });

    test('removeChannel answers whether it existed', () {
      engine.setChannel({NOTIFICATION_CHANNEL_KEY: 'basic'});
      engine.setChannel({NOTIFICATION_CHANNEL_KEY: 'other'});
      expect(engine.channelKeys, ['basic', 'other']);
      expect(engine.removeChannel('basic'), isTrue);
      expect(engine.channelKeys, ['other']);
      expect(engine.removeChannel('basic'), isFalse);
    });
  });

  group('permissions', () {
    test('a granted permission covers Alert and Sound only', () {
      expect(engine.isAllowed, isTrue);
      expect(engine.checkPermissions(['Alert', 'Sound', 'Badge', 'Light']),
          ['Alert', 'Sound']);
      expect(engine.permissionStatuses(['Alert', 'Badge']),
          {'Alert': 'granted', 'Badge': 'notSupported'});
    });

    test('without the permission nothing is granted', () {
      api.permission = 'default';
      expect(engine.isAllowed, isFalse);
      expect(engine.checkPermissions(['Alert']), isEmpty);
      expect(engine.permissionStatuses(['Sound']), {'Sound': 'denied'});
    });

    test('a request asks the browser and answers what is missing', () async {
      api.permission = 'default';
      expect(await engine.requestPermissions(['Alert', 'Badge']), isEmpty);
      expect(api.requests, 1);
    });

    test('a request the user refuses keeps every permission missing', () async {
      api
        ..permission = 'default'
        ..grantOnRequest = 'denied';
      expect(await engine.requestPermissions(['Alert']), ['Alert']);
    });

    test('a denied permission is not asked again', () async {
      api.permission = 'denied';
      expect(await engine.requestPermissions(['Alert']), ['Alert']);
      expect(api.requests, 0);
    });

    test('a granted permission is not asked again', () async {
      expect(await engine.requestPermissions(['Alert']), isEmpty);
      expect(api.requests, 0);
    });

    test('a browser without notifications grants nothing', () async {
      api.permission = null;
      expect(await engine.requestPermissions(['Alert']), ['Alert']);
      expect(api.requests, 0);
    });
  });

  group('create', () {
    test('shows it and emits created and displayed with the content', () async {
      expect(
          await engine.present(model({
            NOTIFICATION_PAYLOAD: {'key': 'value'}
          })),
          isTrue);
      expect(api.shown.keys, ['awn.1']);
      expect(api.shown['awn.1']!.options.title, 'Title');
      expect(api.shown['awn.1']!.options.body, 'Body');

      expect(created.single.id, 1);
      expect(created.single.payload, {'key': 'value'});
      expect(created.single.createdLifeCycle, NotificationLifeCycle.Foreground);
      expect(created.single.createdSource, NotificationSource.Local);
      expect(created.single.createdDate, isNotNull);
      expect(displayed.single.displayedLifeCycle,
          NotificationLifeCycle.Foreground);
      expect(displayed.single.displayedDate, isNotNull);
      expect(engine.activeIds, [1]);
      expect(engine.isActive(1), isTrue);
    });

    test('a hidden page creates it in Background', () async {
      api.pageVisible = false;
      await engine.present(model({}));
      expect(created.single.createdLifeCycle, NotificationLifeCycle.Background);
      expect(displayed.single.displayedLifeCycle,
          NotificationLifeCycle.Background);
    });

    test('keeps what a decorator stamped', () async {
      await engine.present(model({
        NOTIFICATION_CREATED_SOURCE: NotificationSource.Firebase.name,
        NOTIFICATION_CREATED_LIFECYCLE: NotificationLifeCycle.Terminated.name,
      }));
      expect(created.single.createdSource, NotificationSource.Firebase);
      expect(created.single.createdLifeCycle, NotificationLifeCycle.Terminated);
    });

    Future<String?> rejection(Map<String, dynamic> content) async {
      try {
        await engine.present(model(content));
      } on PlatformException catch (e) {
        return '${e.code} ${e.details}';
      }
      return null;
    }

    test('is rejected as in 0.12.1, with no event', () async {
      expect(await rejection({NOTIFICATION_CHANNEL_KEY: 'none'}),
          'INVALID_ARGUMENTS arguments.invalid.notificationContent.none');
      engine.setChannel({
        NOTIFICATION_CHANNEL_KEY: 'off',
        NOTIFICATION_IMPORTANCE: NotificationImportance.None.name,
      });
      expect(
          await rejection({NOTIFICATION_CHANNEL_KEY: 'off'}),
          'INSUFFICIENT_PERMISSIONS '
          'insufficientPermissions.channel.disabled.off');
      api.permission = 'denied';
      expect(await rejection({}),
          'INSUFFICIENT_PERMISSIONS insufficientPermissions.global');
      expect(api.shown, isEmpty);
      expect(created, isEmpty);
      expect(displayed, isEmpty);
    });

    test('displayOnForeground / displayOnBackground hide it, not its events',
        () async {
      expect(
          await engine
              .present(model({NOTIFICATION_DISPLAY_ON_FOREGROUND: false})),
          isTrue);
      expect(api.shown, isEmpty);
      expect(created, hasLength(1));
      expect(displayed, hasLength(1));
      api.pageVisible = false;
      expect(
          await engine
              .present(model({NOTIFICATION_DISPLAY_ON_BACKGROUND: false})),
          isTrue);
      expect(api.shown, isEmpty);
      await engine.present(model({NOTIFICATION_DISPLAY_ON_FOREGROUND: false}));
      expect(api.shown, hasLength(1));
    });

    test('without title and body it is created but never shown', () async {
      expect(
          await engine.present(
              model({NOTIFICATION_TITLE: null, NOTIFICATION_BODY: ''})),
          isTrue);
      expect(api.shown, isEmpty);
      expect(created, hasLength(1));
      expect(displayed, isEmpty);
    });

    test('a refused notification answers false', () async {
      api.refuse = true;
      expect(await engine.present(model({})), isFalse);
      expect(created, isEmpty);
      expect(engine.activeIds, isEmpty);
    });

    test('without an id it answers false', () async {
      expect(await engine.present({NOTIFICATION_CONTENT: {}}), isFalse);
      expect(await engine.present({}), isFalse);
    });

    test('a schedule is never shown immediately: answers false', () async {
      final scheduled = {
        ...model({}),
        NOTIFICATION_SCHEDULE: {'interval': 3600},
      };
      expect(await engine.present(scheduled), isFalse);
      expect(api.shown, isEmpty);
      expect(created, isEmpty);
      expect(displayed, isEmpty);
      expect(engine.activeIds, isEmpty);
    });

    test('an empty schedule entry is no schedule', () async {
      expect(await engine.present({...model({}), NOTIFICATION_SCHEDULE: null}),
          isTrue);
    });

    test('the same id replaces it', () async {
      await engine.present(model({}));
      await engine.present(model({NOTIFICATION_TITLE: 'New'}));
      expect(api.shown.length, 1);
      expect(api.shown['awn.1']!.options.title, 'New');
      expect(engine.activeIds, [1]);
    });
  });

  group('options', () {
    WebNotificationOptions optionsOf(Map<String, dynamic> content,
            [Map<String, dynamic>? channel]) =>
        engine.optionsOf(content, channel);

    test('HTML is shown as plain text', () {
      final options = optionsOf({
        NOTIFICATION_TITLE: '<b>Hi</b> &amp; welcome',
        NOTIFICATION_BODY: 'Line<br>Next &lt;tag&gt; &quot;q&quot; &#39;s&#39;',
      });
      expect(options.title, 'Hi & welcome');
      expect(options.body, 'Line\nNext <tag> "q" \'s\'');
      expect(WebNotificationsEngine.plainText(null), '');
      expect(WebNotificationsEngine.plainText('a</p>b &apos;c&apos; 2 < 3'),
          "a\nb 'c' 2 < 3");
    });

    test('the large icon is the icon; the big picture only on its layout', () {
      final content = {
        NOTIFICATION_LARGE_ICON: 'asset://assets/icon.png',
        NOTIFICATION_BIG_PICTURE: 'https://example.com/a.jpg',
      };
      expect(optionsOf(content).icon, 'assets/assets/icon.png');
      expect(optionsOf(content).image, isNull);
      expect(
          optionsOf({
            ...content,
            NOTIFICATION_LAYOUT: NotificationLayout.BigPicture.name
          }).image,
          'https://example.com/a.jpg');
    });

    test('a big picture without a large icon is also the large icon', () {
      final bigPicture = {
        NOTIFICATION_LAYOUT: NotificationLayout.BigPicture.name,
        NOTIFICATION_BIG_PICTURE: 'https://example.com/a.jpg',
      };
      expect(optionsOf(bigPicture).icon, 'https://example.com/a.jpg');
      expect(optionsOf(bigPicture).image, 'https://example.com/a.jpg');
      // Its own large icon stays the thumbnail.
      expect(
          optionsOf({
            ...bigPicture,
            NOTIFICATION_LARGE_ICON: 'https://example.com/icon.png'
          }).icon,
          'https://example.com/icon.png');
      // Only on the big picture layout.
      expect(
          optionsOf({NOTIFICATION_BIG_PICTURE: 'https://example.com/a.jpg'})
              .icon,
          isNull);
    });

    test('a page loads http(s) and asset images, not the native ones', () {
      expect(engine.imageUrlOf('http://a/b.png'), 'http://a/b.png');
      expect(engine.imageUrlOf('resource://drawable/icon'), isNull);
      expect(engine.imageUrlOf('file:///tmp/a.png'), isNull);
      expect(engine.imageUrlOf(''), isNull);
      expect(engine.imageUrlOf(null), isNull);
    });

    test('a progress bar is written into the body', () {
      final options = optionsOf({
        NOTIFICATION_BODY: 'Downloading',
        NOTIFICATION_LAYOUT: NotificationLayout.ProgressBar.name,
        NOTIFICATION_PROGRESS: 42,
      });
      expect(options.body, 'Downloading\n▰▰▰▰▱▱▱▱▱▱ 42%');
    });

    test('a silent channel: no sound, or a low importance', () {
      expect(optionsOf({}).silent, isFalse);
      expect(optionsOf({}, {NOTIFICATION_PLAY_SOUND: false}).silent, isTrue);
      for (final importance in ['None', 'Min', 'Low']) {
        expect(optionsOf({}, {NOTIFICATION_IMPORTANCE: importance}).silent,
            isTrue);
      }
      expect(optionsOf({}, {NOTIFICATION_IMPORTANCE: 'High'}).silent, isFalse);
    });

    test('a locked notification stays; onlyAlertOnce does not alert again', () {
      expect(optionsOf({NOTIFICATION_LOCKED: true}).requireInteraction, isTrue);
      expect(optionsOf({}).requireInteraction, isFalse);
      expect(optionsOf({}).renotify, isTrue);
      expect(optionsOf({}, {NOTIFICATION_ONLY_ALERT_ONCE: true}).renotify,
          isFalse);
    });

    test('the channel of the content decides when creating', () async {
      engine.setChannel(
          {NOTIFICATION_CHANNEL_KEY: 'basic', NOTIFICATION_PLAY_SOUND: false});
      await engine.present(model({}));
      expect(api.shown['awn.1']!.options.silent, isTrue);
    });
  });

  group('click', () {
    test('opens the app: closes it, focuses the page, emits the action',
        () async {
      await engine.present(model({}));
      api.pageVisible = false;
      api.click(1);
      await pumpEventQueue();

      expect(api.closed, ['awn.1']);
      expect(api.focused, 1);
      expect(engine.activeIds, isEmpty);
      final action = actions.single;
      expect(action.id, 1);
      expect(action.buttonKeyPressed, '');
      expect(action.actionType, ActionType.Default);
      // The lifecycle the click found the app in.
      expect(action.actionLifeCycle, NotificationLifeCycle.Background);
      expect(action.actionDate, isNotNull);
      expect(action.displayedLifeCycle, NotificationLifeCycle.Foreground);
      expect(dismissed, isEmpty);
    });

    test('KeepOnTop: stays on screen and the page stays behind', () async {
      await engine.present(
          model({NOTIFICATION_ACTION_TYPE: ActionType.KeepOnTop.name}));
      api.click(1);
      await pumpEventQueue();
      expect(api.closed, isEmpty);
      expect(api.focused, 0);
      expect(engine.isActive(1), isTrue);
      expect(actions.single.actionType, ActionType.KeepOnTop);
    });

    test('not autoDismissible: stays on screen', () async {
      await engine.present(model({NOTIFICATION_AUTO_DISMISSIBLE: false}));
      api.click(1);
      await pumpEventQueue();
      expect(api.closed, isEmpty);
      expect(api.focused, 1);
      expect(actions, hasLength(1));
    });

    test('a silent action runs without bringing the page forward', () async {
      await engine.present(
          model({NOTIFICATION_ACTION_TYPE: ActionType.SilentAction.name}));
      api.click(1);
      await pumpEventQueue();
      expect(api.focused, 0);
      expect(api.closed, ['awn.1']);
      expect(actions.single.actionType, ActionType.SilentAction);
    });

    test('a DismissAction is a dismissal, not an action', () async {
      await engine.present(
          model({NOTIFICATION_ACTION_TYPE: ActionType.DismissAction.name}));
      api.click(1);
      await pumpEventQueue();
      expect(api.closed, ['awn.1']);
      expect(actions, isEmpty);
      expect(dismissed.single.id, 1);
      expect(dismissed.single.dismissedLifeCycle,
          NotificationLifeCycle.Foreground);
    });

    test('without an action listener it still leaves the screen', () async {
      engine.actionHandler = null;
      await engine.present(model({}));
      api.click(1);
      await pumpEventQueue();
      expect(api.closed, ['awn.1']);
    });
  });

  group('dismiss', () {
    test('closed by the user: the dismissed event with its lifecycle',
        () async {
      await engine.present(model({
        NOTIFICATION_PAYLOAD: {'a': 'b'}
      }));
      api.pageVisible = false;
      api.userClose(1);
      await pumpEventQueue();
      expect(dismissed.single.id, 1);
      expect(dismissed.single.payload, {'a': 'b'});
      expect(dismissed.single.dismissedLifeCycle,
          NotificationLifeCycle.Background);
      expect(dismissed.single.dismissedDate, isNotNull);
      expect(engine.activeIds, isEmpty);
    });

    test('a removal by the app closes it with no dismissed event', () async {
      await engine.present(model({}));
      await engine.present(model({
        NOTIFICATION_ID: 2,
        NOTIFICATION_CHANNEL_KEY: 'other',
      }));
      engine.remove(
          (m) => (m[NOTIFICATION_CONTENT] as Map)[NOTIFICATION_ID] == 2);
      expect(engine.activeIds, [1]);
      expect(api.closed, ['awn.2']);
      engine.remove();
      expect(engine.activeIds, isEmpty);
      expect(dismissed, isEmpty);
    });

    test('a close of an unknown notification is ignored', () async {
      await engine.present(model({}));
      engine.remove();
      api.shown.clear();
      expect(engine.activeIds, isEmpty);
    });
  });

  group('lifecycle and badge', () {
    test('Foreground while the page is visible, Background when hidden', () {
      expect(engine.lifeCycle, NotificationLifeCycle.Foreground);
      api.pageVisible = false;
      expect(engine.lifeCycle, NotificationLifeCycle.Background);
    });

    test('a channel showing badges adds one; the content sets it', () async {
      engine.setChannel({
        NOTIFICATION_CHANNEL_KEY: 'basic',
        NOTIFICATION_CHANNEL_SHOW_BADGE: true,
      });
      await engine.present(model({}));
      await engine.present(model({NOTIFICATION_ID: 2}));
      expect(engine.badge, 2);
      await engine.present(model({NOTIFICATION_ID: 3, NOTIFICATION_BADGE: 7}));
      expect(engine.badge, 7);
      engine.setChannel({NOTIFICATION_CHANNEL_KEY: 'basic'});
      await engine.present(model({NOTIFICATION_ID: 4}));
      expect(engine.badge, 7);
    });

    test('the badge is kept across reloads and never negative', () {
      expect(engine.badge, 0);
      engine.badge = 3;
      expect(api.storage[WebNotificationsEngine.badgeStorageKey], '3');
      expect(engine.badge, 3);
      engine.badge = -2;
      expect(engine.badge, 0);
      expect(api.storage, isEmpty);
      expect(api.badges, [3, 0]);
    });
  });

  group('service worker', () {
    Map<String, dynamic> withButtons(List<Object> buttons,
            [Map<String, dynamic> content = const {}]) =>
        {...model(content), NOTIFICATION_BUTTONS: buttons};

    Map<String, dynamic> button(String key,
            {String? type, bool? auto, bool? text, bool? enabled}) =>
        {
          NOTIFICATION_BUTTON_KEY: key,
          NOTIFICATION_BUTTON_LABEL: '<b>$key</b>',
          NOTIFICATION_ACTION_TYPE: ?type,
          NOTIFICATION_AUTO_DISMISSIBLE: ?auto,
          NOTIFICATION_REQUIRE_INPUT_TEXT: ?text,
          NOTIFICATION_ENABLED: ?enabled,
        };

    test('start registers it and takes back the notifications on screen',
        () async {
      api.stillShown = [
        model({NOTIFICATION_ID: 4}),
        {NOTIFICATION_CONTENT: <String, dynamic>{}},
      ];
      await engine.start('assets/sw.js');
      expect(api.preparedWith, 'assets/sw.js');
      expect(engine.activeIds, [4]);
      engine.remove();
      expect(api.closed, ['awn.4']);
    });

    test('the buttons it can show, and what it keeps', () async {
      api.hasActions = true;
      await engine.present(withButtons([
        button('OPEN'),
        button('LATER', type: ActionType.SilentAction.name),
        button('PIN', type: ActionType.KeepOnTop.name),
        button('STAY', type: ActionType.SilentAction.name, auto: false),
        button('NO', type: ActionType.DismissAction.name),
        button('REPLY', text: true),
        button('OFF', enabled: false),
        {NOTIFICATION_BUTTON_LABEL: 'no key'},
        'not a button',
      ], {
        NOTIFICATION_AUTO_DISMISSIBLE: false,
      }));
      final options = api.shown['awn.1']!.options;
      expect([for (final action in options.actions) action.key],
          ['OPEN', 'LATER', 'PIN', 'STAY', 'NO']);
      expect(options.actions.first.label, 'OPEN');
      expect(options.data!['appUrl'], 'https://app.example/#/home');
      expect(options.data!['focus'], ['', 'OPEN']);
      expect(options.data!['keep'], ['', 'PIN', 'STAY']);
      expect(
          (options.data!['model'] as Map)[NOTIFICATION_BUTTONS], hasLength(9));
    });

    test('without it, no buttons', () async {
      await engine.present(withButtons([button('OPEN')]));
      expect(api.shown['awn.1']!.options.actions, isEmpty);
      expect(engine.optionsOf({}, null).data, isNull);
    });

    test('a click on a button reports it, with its action type', () async {
      api.hasActions = true;
      await engine.present(withButtons([
        button('PIN', type: ActionType.KeepOnTop.name),
        button('LATER', type: ActionType.SilentAction.name),
      ]));
      api.click(1, 'PIN');
      await pumpEventQueue();
      expect(actions.single.buttonKeyPressed, 'PIN');
      expect(actions.single.actionType, ActionType.KeepOnTop);
      expect(engine.isActive(1), isTrue);
      expect(api.focused, 0);

      api.click(1, 'LATER');
      await pumpEventQueue();
      expect(actions.last.buttonKeyPressed, 'LATER');
      expect(actions.last.actionType, ActionType.SilentAction);
      expect(engine.isActive(1), isFalse);
      expect(api.closed, ['awn.1']);
    });

    test('a DismissAction button is a dismissal', () async {
      api.hasActions = true;
      await engine.present(
          withButtons([button('NO', type: ActionType.DismissAction.name)]));
      api.click(1, 'NO');
      await pumpEventQueue();
      expect(actions, isEmpty);
      expect(dismissed.single.id, 1);
      expect(engine.isActive(1), isFalse);
    });

    test('the events of a notification shown before a reload', () async {
      await engine.start('sw.js');
      final shownBefore = withButtons([button('OPEN')], {NOTIFICATION_ID: 9});
      api.eventHandler!(WebNotificationEvent(
          isClick: true, tag: 'awn.9', buttonKey: 'OPEN', model: shownBefore));
      await pumpEventQueue();
      expect(actions.single.id, 9);
      expect(actions.single.buttonKeyPressed, 'OPEN');
      expect(actions.single.title, 'Title');

      api.eventHandler!(WebNotificationEvent(
          isClick: false, tag: 'awn.9', model: model({NOTIFICATION_ID: 9})));
      await pumpEventQueue();
      expect(dismissed.single.id, 9);

      // Not ours, or without its model: nothing.
      api.eventHandler!(const WebNotificationEvent(isClick: true, tag: 'x.1'));
      api.eventHandler!(
          const WebNotificationEvent(isClick: true, tag: 'awn.2'));
      await pumpEventQueue();
      expect(actions, hasLength(1));
      expect(WebNotificationsEngine.idOf('awn.12'), 12);
      expect(WebNotificationsEngine.idOf('awn.x'), isNull);
    });

    group('launch', () {
      test('the click that opened the app, once, as Terminated', () async {
        api.launch = WebNotificationEvent(
            isClick: true,
            tag: 'awn.3',
            buttonKey: 'OPEN',
            model: withButtons([button('OPEN')], {NOTIFICATION_ID: 3}));
        await engine.start('sw.js');
        final action = engine.takeLaunchAction()!;
        expect(action.id, 3);
        expect(action.buttonKeyPressed, 'OPEN');
        expect(action.actionLifeCycle, NotificationLifeCycle.Terminated);

        await engine.deliverLaunchAction();
        await engine.deliverLaunchAction();
        expect(actions, [action]);
        // Taken after it was delivered: still answered.
        expect(engine.takeLaunchAction(remove: true), same(action));
      });

      test('removed from the action events right after setting the listener',
          () async {
        api.launch = WebNotificationEvent(
            isClick: true, tag: 'awn.3', model: model({NOTIFICATION_ID: 3}));
        await engine.start('sw.js');
        // As an app's initState: listeners, then the initial action.
        final delivered = engine.deliverLaunchAction();
        expect(engine.takeLaunchAction(remove: true)!.id, 3);
        await delivered;
        expect(actions, isEmpty);
      });

      test('removed from the action events before the listener', () async {
        api.launch = WebNotificationEvent(
            isClick: true, tag: 'awn.3', model: model({NOTIFICATION_ID: 3}));
        await engine.start('sw.js');
        expect(engine.takeLaunchAction(remove: true)!.buttonKeyPressed, '');
        await engine.deliverLaunchAction();
        expect(actions, isEmpty);
      });

      test('needs the action listener', () async {
        api.launch = WebNotificationEvent(
            isClick: true, tag: 'awn.3', model: model({NOTIFICATION_ID: 3}));
        await engine.start('sw.js');
        engine.actionHandler = null;
        await engine.deliverLaunchAction();
        engine.actionHandler = (a) async => actions.add(a);
        await engine.deliverLaunchAction();
        expect(actions, hasLength(1));
      });

      test('nothing for a closing, a dismissal or a model without id',
          () async {
        for (final launch in [
          WebNotificationEvent(
              isClick: false, tag: 'awn.3', model: model({NOTIFICATION_ID: 3})),
          WebNotificationEvent(
              isClick: true,
              tag: 'awn.3',
              model: model({
                NOTIFICATION_ID: 3,
                NOTIFICATION_ACTION_TYPE: ActionType.DismissAction.name,
              })),
          const WebNotificationEvent(isClick: true, tag: 'awn.3'),
          WebNotificationEvent(
              isClick: true,
              tag: 'awn.3',
              model: model({NOTIFICATION_ID: 'x'})),
        ]) {
          final fresh = WebNotificationsEngine(FakeWebApi()..launch = launch,
              assetUrl: (key) => key);
          await fresh.start('sw.js');
          expect(fresh.takeLaunchAction(), isNull);
        }
        await engine.start('sw.js');
        expect(engine.takeLaunchAction(), isNull);
        await engine.deliverLaunchAction();
        expect(actions, isEmpty);
      });
    });
  });

  group('launch address', () {
    String launch(Object message) =>
        Uri.encodeQueryComponent(jsonEncode(message));
    final click = {
      'awn': 'click',
      'tag': 'awn.2',
      'action': 'OPEN',
      'model': model({NOTIFICATION_ID: 2}),
    };

    test('the click the service worker opened the page with', () {
      final event = WebLaunch.eventOf(
          'https://a.b/app/?x=1&awn_launch=${launch(click)}#/home')!;
      expect(event.isClick, isTrue);
      expect(event.tag, 'awn.2');
      expect(event.buttonKey, 'OPEN');
      expect((event.model![NOTIFICATION_CONTENT] as Map)[NOTIFICATION_ID], 2);
      final body = WebLaunch.eventOf('https://a.b/?awn_launch=${launch({
            'awn': 'click',
            'tag': 'awn.2'
          })}')!;
      expect(body.buttonKey, '');
      expect(body.model, isNull);
    });

    test('nothing without a valid click', () {
      for (final href in [
        'https://a.b/',
        'https://a.b/?awn_launch=not-json',
        'https://a.b/?awn_launch=${launch([1])}',
        'https://a.b/?awn_launch=${launch({'awn': 'close', 'tag': 'awn.2'})}',
        'https://a.b/?awn_launch=${launch({'awn': 'click'})}',
        'http://[',
      ]) {
        expect(WebLaunch.eventOf(href), isNull, reason: href);
      }
    });

    test('the page address without it', () {
      expect(
          WebLaunch.withoutLaunch(
              'https://a.b/app/?x=1&awn_launch=${launch(click)}#/home'),
          'https://a.b/app/?x=1#/home');
      expect(WebLaunch.withoutLaunch('https://a.b:8080/?awn_launch=1'),
          'https://a.b:8080/');
      expect(
          WebLaunch.withoutLaunch('https://a.b/?y=2#f'), 'https://a.b/?y=2#f');
      expect(WebLaunch.withoutLaunch('http://['), 'http://[');
    });
  });
}
