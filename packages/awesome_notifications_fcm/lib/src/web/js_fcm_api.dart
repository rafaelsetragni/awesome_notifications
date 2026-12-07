import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_fcm_controller.dart';

@JS('JSON')
external JSObject get _json;

/// [WebFcmApi] over the Firebase Messaging JavaScript SDK (loaded by
/// firebase_core for the web as `firebase_messaging`) and the plugin's service
/// worker, with `dart:js_interop` only.
class JsFcmApi implements WebFcmApi {
  JsFcmApi(this.serviceWorkerUrl) {
    final container = _container;
    if (container == null) return;
    container.callMethod(
        'addEventListener'.toJS,
        'message'.toJS,
        ((JSObject event) {
          final message =
              _mapOf(_toDart(event.getProperty<JSAny?>('data'.toJS)));
          final type = message?['awn'];
          if (type == 'push' || type == 'pushShown' || type == 'silent') {
            _onMessage?.call(message!);
          }
        }).toJS);
    // A listener added this way waits for this call (onmessage needs none).
    if (container.has('startMessages'))
      container.callMethod('startMessages'.toJS);
  }

  /// The plugin's service worker (the core registers it), where the pushes
  /// arrive.
  final String serviceWorkerUrl;

  void Function(Map<String, dynamic> message)? _onMessage;

  static JSObject? get _container => globalContext
      .getProperty<JSObject?>('navigator'.toJS)
      ?.getProperty<JSObject?>('serviceWorker'.toJS);

  /// The Firebase Messaging module, once firebase_core loaded it.
  static JSObject? get _module =>
      globalContext.getProperty<JSObject?>('firebase_messaging'.toJS);

  static Object? _toDart(JSAny? value) {
    if (value == null) return null;
    final json = _json.callMethod<JSAny?>('stringify'.toJS, value);
    return json.isA<JSString>() ? jsonDecode((json as JSString).toDart) : null;
  }

  static Map<String, dynamic>? _mapOf(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : null;

  JSObject? _messaging() {
    final module = _module;
    if (module == null) return null;
    try {
      return module.callMethod<JSObject>('getMessaging'.toJS);
    } catch (_) {
      // Firebase isn't initialized by the app.
      return null;
    }
  }

  @override
  set onMessage(void Function(Map<String, dynamic> message)? handler) =>
      _onMessage = handler;

  @override
  Future<bool> isSupported() async {
    final module = _module;
    if (module == null || _container == null || _messaging() == null) {
      return false;
    }
    try {
      final supported = await module
          .callMethod<JSPromise<JSBoolean>>('isSupported'.toJS)
          .toDart;
      return supported.toDart;
    } catch (_) {
      return false;
    }
  }

  @override
  String? get permission {
    final notification =
        globalContext.getProperty<JSObject?>('Notification'.toJS);
    final value = notification?.getProperty<JSAny?>('permission'.toJS);
    return value.isA<JSString>() ? (value as JSString).toDart : null;
  }

  /// The service worker's registration, once it is active.
  Future<JSObject?> _registration() async {
    final container = _container;
    if (container == null) return null;
    try {
      final registration = await container
          .callMethod<JSPromise<JSObject>>(
              'register'.toJS, serviceWorkerUrl.toJS)
          .toDart;
      for (var i = 0; i < 100; i++) {
        if (registration.getProperty<JSObject?>('active'.toJS) != null) {
          return registration;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } catch (_) {
      // Not a secure page, or blocked by the browser.
    }
    return null;
  }

  @override
  Future<String?> getToken(String? vapidKey) async {
    final module = _module;
    final messaging = _messaging();
    final registration = await _registration();
    if (module == null || messaging == null || registration == null) {
      return null;
    }
    try {
      final options = JSObject()
        ..setProperty('serviceWorkerRegistration'.toJS, registration);
      if (vapidKey != null) options.setProperty('vapidKey'.toJS, vapidKey.toJS);
      final token = await module
          .callMethod<JSPromise<JSString>>('getToken'.toJS, messaging, options)
          .toDart;
      return token.toDart;
    } catch (_) {
      // Permission denied, or a project without web push.
      return null;
    }
  }

  @override
  Future<bool> deleteToken() async {
    final module = _module;
    final messaging = _messaging();
    if (module == null || messaging == null) return false;
    try {
      final deleted = await module
          .callMethod<JSPromise<JSBoolean>>('deleteToken'.toJS, messaging)
          .toDart;
      return deleted.toDart;
    } catch (_) {
      return false;
    }
  }
}
