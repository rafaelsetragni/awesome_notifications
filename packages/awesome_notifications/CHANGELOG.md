## 1.0.0-dev.5

* Web: the core shows the browser's notifications while the app is open in a tab (JavaScript and WebAssembly):
  * the permission prompt, `isNotificationAllowed` and the permission statuses (Alert and Sound; the rest is notSupported, as on desktop);
  * title and body, the large icon, the big picture (also the large icon when there's none), the progress bar written into the body, silent channels, locked notifications kept on screen;
  * the four events with the whole content: a tap on the body opens the app, closing it is a dismissal;
  * dismiss / cancel by id, channel, group and all, the status bar list, and the badge.
* Web: action buttons and taps with the tab closed are planned next (service worker).
* The example runs in the browser.

## 1.0.0-dev.4

* The pub.dev screenshot is square, so the search thumbnail shows it whole.

## 1.0.0-dev.3

* Windows: apps using the plugin build again (MSVC C4275 stopped the build, as Flutter compiles plugins with warnings as errors).
* pub.dev shows a screenshot of the final notification on iOS and on Android.
* Web: compatible with WebAssembly (`flutter build web --wasm`). The web build no longer reaches `dart:io`.
* No analyzer warnings with the current Flutter: the deprecated `material` / `cupertino` imports and `Color.value` were replaced, with the same values.
* The example runs on the Web.
* Every add-on README lists the whole package family, after its key features.

## 1.0.0-dev.2

* The four notification events (created, displayed, action, dismissed) reach the app with the full payload in every app state, as in 0.12:
  * Events emitted before the app sets its listeners (a launch tap, a push shown with the app killed) are kept and delivered in order once `setListeners` is called. `getInitialNotificationAction(removeFromActionEvents: true)` keeps the launch action out of them.
  * iOS: the App Group 0.12 used (`AwnAppGroupName`, or the generated `group.awn.…`, printed on `initialize`) shares the channels and the events with the Notification Service Extension.
  * `dismissedLifeCycle` is filled on a dismissal (it was empty).
  * Android: the created / displayed lifecycles follow 0.12 (Terminated with no app listening, Foreground when visible, Background otherwise).
* `isNotificationActiveOnStatusBar` and `getAllActiveNotificationIdsOnStatusBar` work on Android, iOS, macOS, Windows and Linux (0.12 always threw).
* Android: the resources loaded by name (icons, sounds, images, layouts, strings) are kept in release builds automatically: no `keep.xml` or `res_` prefix needed.
* The README images load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev.1

* Android: the shared engine (`me.carda.android_awn_core`) ships inside the package, so the plugin builds from pub.dev.
* iOS / macOS: the shared engine (`IosAwnCore`) ships as real files in the package, so it builds with Flutter 3.50.1's copied plugins.
* Built and tested with Flutter 3.50.1.
* The README images (banner and screenshots) load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev

* Development preview of the 1.0 monorepo.
