import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_notification_api.dart';

@JS('window')
external JSObject get _window;

extension type _Notification._(JSObject _) implements JSObject {
  external void close();
  external set onclick(JSFunction? handler);
  external set onclose(JSFunction? handler);
}

/// [WebNotificationApi] over the page's notifications
/// (`new Notification(title, options)`), with `dart:js_interop` only, so it
/// runs compiled to JavaScript and to WebAssembly.
class JsWebNotifications implements WebNotificationApi {
  final Map<String, _Notification> _shown = {};

  JSObject? get _constructor => _window.has('Notification')
      ? _window.getProperty<JSObject>('Notification'.toJS)
      : null;

  static String? _string(JSAny? value) =>
      value.isA<JSString>() ? (value as JSString).toDart : null;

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

  @override
  bool show(
    String tag,
    WebNotificationOptions options, {
    required void Function() onClick,
    required void Function() onClose,
  }) {
    final constructor = _constructor;
    if (constructor == null) return false;
    final jsOptions = {
      'body': options.body,
      'tag': tag,
      'renotify': options.renotify,
      'silent': options.silent,
      'requireInteraction': options.requireInteraction,
      if (options.icon != null) 'icon': options.icon,
      if (options.image != null) 'image': options.image,
    }.jsify();
    final _Notification notification;
    try {
      notification = (constructor as JSFunction)
          .callAsConstructor<_Notification>(options.title.toJS, jsOptions);
    } catch (_) {
      // Refused: no permission, an insecure page, or a browser that shows
      // notifications only through a service worker (Chrome on Android).
      return false;
    }
    // The one it replaces is gone without the user: no close of its own.
    _shown.remove(tag)?._detach();
    notification.onclick = ((JSObject event) {
      event.callMethod('preventDefault'.toJS);
      onClick();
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
    final notification = _shown.remove(tag);
    if (notification == null) return;
    notification._detach();
    notification.close();
  }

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
