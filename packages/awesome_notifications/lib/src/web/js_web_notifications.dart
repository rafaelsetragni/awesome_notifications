import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_notification_api.dart';

@JS('window')
external JSObject get _window;

@JS('JSON')
external JSObject get _json;

extension type _Notification._(JSObject _) implements JSObject {
  external void close();
  external set onclick(JSFunction? handler);
  external set onclose(JSFunction? handler);
}

/// [WebNotificationApi] over the browser's notifications, with
/// `dart:js_interop` only, so it runs compiled to JavaScript and to
/// WebAssembly.
///
/// With the service worker, notifications are shown by it
/// (`registration.showNotification`), with buttons, and it posts their clicks
/// and closings back; without it, as page notifications
/// (`new Notification(title, options)`).
class JsWebNotifications implements WebNotificationApi {
  /// How long the service worker may take to start.
  static const activationTimeout = Duration(seconds: 10);

  final Map<String, _Notification> _shown = {};
  final Map<String, ({void Function(String) onClick, void Function() onClose})>
      _workerShown = {};

  JSObject? _registration;

  /// The last show of each tag: a close only closes what was shown before it
  /// (the browser answers `getNotifications` later, maybe after a new show).
  final Map<String, int> _sequence = {};
  int _nextSequence = 0;
  void Function(WebNotificationEvent event)? _onEvent;

  JSObject? get _constructor => _window.has('Notification')
      ? _window.getProperty<JSObject>('Notification'.toJS)
      : null;

  static String? _string(JSAny? value) =>
      value.isA<JSString>() ? (value as JSString).toDart : null;

  /// A JavaScript value as Dart maps and lists (through JSON).
  static Object? _toDart(JSAny? value) {
    if (value == null) return null;
    final text = _json.callMethod<JSAny?>('stringify'.toJS, value);
    final json = _string(text);
    return json == null ? null : jsonDecode(json);
  }

  static Map<String, dynamic>? _mapOf(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : null;

  // MARK: - Service worker

  @override
  Future<void> prepare(String serviceWorkerUrl) async {
    final navigator = _window.getProperty<JSObject?>('navigator'.toJS);
    final container = navigator?.getProperty<JSObject?>('serviceWorker'.toJS);
    if (container == null) return;
    try {
      final registration = await container
          .callMethod<JSPromise<JSObject>>(
              'register'.toJS, serviceWorkerUrl.toJS)
          .toDart;
      await _activated(registration);
      container.setProperty(
          'onmessage'.toJS, ((JSObject event) => _onMessage(event)).toJS);
      _registration = registration;
    } catch (_) {
      // Not a secure page, blocked by the browser or its settings: page
      // notifications, without buttons.
    }
  }

  /// Waits until [registration] has an active worker.
  static Future<void> _activated(JSObject registration) async {
    if (registration.getProperty<JSObject?>('active'.toJS) != null) return;
    final worker = registration.getProperty<JSObject?>('installing'.toJS) ??
        registration.getProperty<JSObject?>('waiting'.toJS);
    if (worker == null) throw StateError('No service worker');
    final activated = Completer<void>();
    worker.setProperty(
        'onstatechange'.toJS,
        ((JSObject _) {
          final state = _string(worker.getProperty<JSAny?>('state'.toJS));
          if (state == 'activated' && !activated.isCompleted) {
            activated.complete();
          } else if (state == 'redundant' && !activated.isCompleted) {
            activated.completeError(StateError('Service worker redundant'));
          }
        }).toJS);
    await activated.future.timeout(activationTimeout);
  }

  void _onMessage(JSObject event) {
    final message = _mapOf(_toDart(event.getProperty<JSAny?>('data'.toJS)));
    if (message == null) return;
    final type = message['awn'];
    final tag = message['tag'];
    if ((type != 'click' && type != 'close') || tag is! String) return;
    final buttonKey = message['action'] is String ? message['action'] : '';
    final callbacks = _workerShown[tag];
    if (callbacks != null) {
      if (type == 'click') {
        callbacks.onClick(buttonKey);
      } else {
        _workerShown.remove(tag);
        callbacks.onClose();
      }
      return;
    }
    _onEvent?.call(WebNotificationEvent(
      isClick: type == 'click',
      tag: tag,
      buttonKey: buttonKey,
      model: _mapOf(message['model']),
    ));
  }

  @override
  bool get hasActions => _registration != null;

  @override
  set onEvent(void Function(WebNotificationEvent event)? handler) =>
      _onEvent = handler;

  JSObject? get _location => _window.getProperty<JSObject?>('location'.toJS);

  String get _href =>
      _string(_location?.getProperty<JSAny?>('href'.toJS)) ?? '';

  @override
  String get pageUrl => WebLaunch.withoutLaunch(_href);

  @override
  WebNotificationEvent? takeLaunchEvent() {
    final href = _href;
    final event = WebLaunch.eventOf(href);
    if (href != WebLaunch.withoutLaunch(href)) {
      // Once: a reload doesn't repeat it.
      try {
        final history = _window.getProperty<JSObject>('history'.toJS);
        // The router's state is kept (a null argument would drop the rest).
        history.callMethodVarArgs('replaceState'.toJS, [
          history.getProperty<JSAny?>('state'.toJS),
          ''.toJS,
          pageUrl.toJS,
        ]);
      } catch (_) {}
    }
    return event;
  }

  Future<List<JSObject>> _workerNotifications([String? tag]) async {
    final registration = _registration;
    if (registration == null) return const [];
    try {
      final filter = tag == null ? null : {'tag': tag}.jsify();
      final list = await registration
          .callMethod<JSPromise<JSArray<JSObject>>>(
              'getNotifications'.toJS, filter)
          .toDart;
      return list.toDart;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> shownModels() async => [
        for (final notification in await _workerNotifications())
          if (_mapOf(_mapOf(_toDart(
                  notification.getProperty<JSAny?>('data'.toJS)))?['model'])
              case final model?)
            model,
      ];

  // MARK: - Permission

  @override
  String? get permission =>
      _string(_constructor?.getProperty<JSAny?>('permission'.toJS));

  @override
  Future<String?> requestPermission() async {
    final constructor = _constructor;
    if (constructor == null) return null;
    try {
      final result = await constructor
          .callMethod<JSPromise<JSAny?>>('requestPermission'.toJS)
          .toDart;
      return _string(result) ?? permission;
    } catch (_) {
      // An old browser (callback only) or a refused request.
      return permission;
    }
  }

  // MARK: - Show / close

  static JSAny? _optionsOf(String tag, WebNotificationOptions options,
          {required bool withWorker, int sequence = 0}) =>
      {
        'body': options.body,
        'tag': tag,
        'renotify': options.renotify,
        'silent': options.silent,
        'requireInteraction': options.requireInteraction,
        if (options.icon != null) 'icon': options.icon,
        if (options.image != null) 'image': options.image,
        if (withWorker && options.actions.isNotEmpty)
          'actions': [
            for (final action in options.actions)
              {'action': action.key, 'title': action.label},
          ],
        if (withWorker) 'data': {...?options.data, 'awnSequence': sequence},
      }.jsify();

  @override
  bool show(
    String tag,
    WebNotificationOptions options, {
    required void Function(String buttonKey) onClick,
    required void Function() onClose,
  }) {
    final registration = _registration;
    if (registration != null) {
      try {
        _closeOnPage(tag);
        final sequence = _sequence[tag] = ++_nextSequence;
        final shown = registration.callMethod<JSPromise<JSAny?>>(
            'showNotification'.toJS,
            options.title.toJS,
            _optionsOf(tag, options, withWorker: true, sequence: sequence));
        _workerShown[tag] = (onClick: onClick, onClose: onClose);
        shown.toDart.catchError((_) {
          _workerShown.remove(tag);
          return null;
        });
        return true;
      } catch (_) {
        // Falls back to a page notification.
      }
    }
    return _showOnPage(tag, options, onClick: onClick, onClose: onClose);
  }

  bool _showOnPage(
    String tag,
    WebNotificationOptions options, {
    required void Function(String buttonKey) onClick,
    required void Function() onClose,
  }) {
    final constructor = _constructor;
    if (constructor == null) return false;
    final _Notification notification;
    try {
      notification = (constructor as JSFunction)
          .callAsConstructor<_Notification>(
              options.title.toJS, _optionsOf(tag, options, withWorker: false));
    } catch (_) {
      // Refused: no permission, an insecure page, or a browser that shows
      // notifications only through a service worker (Chrome on Android).
      return false;
    }
    // The one it replaces is gone without the user: no close of its own.
    _shown.remove(tag)?._detach();
    notification.onclick = ((JSObject event) {
      event.callMethod('preventDefault'.toJS);
      onClick('');
    }).toJS;
    notification.onclose = ((JSObject event) {
      if (!identical(_shown[tag], notification)) return;
      _shown.remove(tag);
      onClose();
    }).toJS;
    _shown[tag] = notification;
    return true;
  }

  @override
  void close(String tag) {
    _closeOnPage(tag);
    // The app closes it: no closing event of its own.
    _workerShown.remove(tag);
    if (_registration == null) return;
    final upTo = _sequence[tag] ?? _nextSequence;
    unawaited(_workerNotifications(tag).then((list) {
      for (final shown in list) {
        final data = _mapOf(_toDart(shown.getProperty<JSAny?>('data'.toJS)));
        final sequence = data?['awnSequence'];
        // One shown after this close (same tag) stays.
        if (sequence is int && sequence > upTo) continue;
        shown.callMethod('close'.toJS);
      }
    }));
  }

  void _closeOnPage(String tag) {
    final notification = _shown.remove(tag);
    if (notification == null) return;
    notification._detach();
    notification.close();
  }

  // MARK: - Page

  @override
  void focusPage() => _window.callMethod('focus'.toJS);

  @override
  bool get pageVisible {
    final document = _window.getProperty<JSObject?>('document'.toJS);
    final state =
        _string(document?.getProperty<JSAny?>('visibilityState'.toJS));
    return state == null || state == 'visible';
  }

  @override
  String get localTimeZone {
    try {
      final intl = _window.getProperty<JSObject>('Intl'.toJS);
      final format = intl
          .getProperty<JSFunction>('DateTimeFormat'.toJS)
          .callAsConstructor<JSObject>();
      final options = format.callMethod<JSObject>('resolvedOptions'.toJS);
      return _string(options.getProperty<JSAny?>('timeZone'.toJS)) ?? 'UTC';
    } catch (_) {
      return 'UTC';
    }
  }

  @override
  void setAppBadge(int count) {
    final navigator = _window.getProperty<JSObject?>('navigator'.toJS);
    if (navigator == null) return;
    final method = count > 0 ? 'setAppBadge' : 'clearAppBadge';
    if (!navigator.has(method)) return;
    try {
      final promise = count > 0
          ? navigator.callMethod<JSPromise<JSAny?>>(method.toJS, count.toJS)
          : navigator.callMethod<JSPromise<JSAny?>>(method.toJS);
      // Not installed as an app, or not allowed: nothing to show it on.
      promise.toDart.catchError((_) => null);
    } catch (_) {}
  }

  JSObject? get _storage {
    try {
      return _window.getProperty<JSObject?>('localStorage'.toJS);
    } catch (_) {
      // Blocked storage (privacy settings, some private windows).
      return null;
    }
  }

  @override
  String? read(String key) {
    try {
      return _string(_storage?.callMethod<JSAny?>('getItem'.toJS, key.toJS));
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String key, String? value) {
    try {
      if (value == null) {
        _storage?.callMethod('removeItem'.toJS, key.toJS);
      } else {
        _storage?.callMethod('setItem'.toJS, key.toJS, value.toJS);
      }
    } catch (_) {}
  }
}

extension on _Notification {
  void _detach() {
    onclick = null;
    onclose = null;
  }
}
