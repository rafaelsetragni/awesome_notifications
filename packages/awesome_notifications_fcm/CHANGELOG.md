## Unreleased

* iOS and macOS: `subscribeToTopic` and `unsubscribeToTopic` wait for the APNs token, as the token requests do. Called before it arrived, they answered `false`.

## 1.0.0

* First stable version.

## 1.0.0-dev.11

* iOS and macOS: a Firebase notification's image (the console's, or `apns.fcm_options.image`) is shown as a big picture, and the APNs badge and the alert's localization keys reach the notification, as in 0.12.1. The image was missing.
* iOS: a push shown by the Notification Service Extension is created and displayed with the app's lifecycle (Foreground, Background or Terminated), instead of always Terminated; an app closed from the app switcher is Terminated. A push received by the running app is stamped with the core's lifecycle, as in 0.12.1: an app woken in background by a push, never shown, is Terminated.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later. Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* iOS and macOS: `requestFirebaseAppToken` works whenever it's called. Asked before the APNs token arrived, it failed with "No APNS token specified"; now it answers as soon as the system registers the app, or throws the registration's error if it fails. `deleteToken` waits for it the same way, and answers `false` without Firebase instead of crashing. `onNativeTokenHandle` also gets an APNs token that arrived before `initialize`.
* Android: every notification shown from a push keeps the push's original keys in its extras and in the intent that opens the app.
* Works beside `firebase_messaging` on Android, iOS and macOS, with nothing to set up: every push is still shown by Awesome Notifications only, and firebase_messaging keeps its tokens, `onMessage`, `onBackgroundMessage` and, for a tap on a push shown here, `onMessageOpenedApp` / `getInitialMessage` (see the README). Not on the web yet.
* Idempotency: a push already received (the payload's `idempotencyKey`, else Firebase's message id) creates no notification and emits no event again, on Android, iOS, macOS and the web; the last 100 keys are kept across restarts. On iOS a repeated push the Notification Service Extension builds still shows, without its events.
* Web support (preview): the Firebase token, displayed pushes (through the core while a page of the app is visible, by the service worker otherwise) and silent data while a page is open. Pass the web push key to `initialize(webVapidKey: ...)`; the pushes arrive in the core's service worker, with nothing else to set up.
* Windows and Linux: marked as not possible, since Firebase Cloud Messaging doesn't deliver pushes to desktop apps. The calls keep answering "unavailable".
* iOS and macOS: builds with CocoaPods, through the `IosAwnCore` pod of `awesome_notifications` (one line in the app's `Podfile`, see its iOS setup). With CocoaPods, the Notification Service Extension links the `AwesomeNotificationsFcmExtension` pod this package ships (see the extension's setup).

## 1.0.0-dev.9

* Android: upgrading the package without `flutter clean` could leave classes out of the app, in debug and in release (a missing class at run time, or an app that doesn't compile), because of Kotlin's incremental compilation. Each package now compiles again when its version changes. An app that is already missing classes is fixed by upgrading to this version, or by `flutter clean`.
* Depends on `awesome_notifications: ^1.0.0-dev.9`.

## 1.0.0-dev.8

* Depends on `awesome_notifications: ^1.0.0-dev.8`.

## 1.0.0-dev.7

* iOS: ships its privacy manifest (required reason APIs), which was missing.
* Depends on `awesome_notifications: ^1.0.0-dev.7`.

## 1.0.0-dev.6

* Depends on `awesome_notifications: ^1.0.0-dev.6`, with the core APIs of 0.12.1 that were missing: the badge, channel removal, permissions and settings pages, display rules.

## 1.0.0-dev.5

* Depends on `awesome_notifications: ^1.0.0-dev.5`, which shows notifications on the web.

## 1.0.0-dev.4

* The pub.dev screenshot is square, so the search thumbnail shows it whole.
* Depends on `awesome_notifications: ^1.0.0-dev.4`.

## 1.0.0-dev.3

* pub.dev shows a screenshot of the final notification on iOS and on Android.
* README: the iOS Notification Service Extension and App Group steps show the Xcode screenshots again, as in 0.12.1, and a new section shows how to send a push from the Firebase console.
* Depends on `awesome_notifications: ^1.0.0-dev.3`, compatible with WebAssembly.
* The README opens with the key features and the whole package family.
* Code formatted for the current Dart formatter, with no analyzer warnings.

## 1.0.0-dev.2

* Android: every push goes through the plugin again (as 0.12.1), also one with a `notification` block while the app is in background or killed, so the four events carry its `data` as the payload.
* iOS: the payload holds only the sender's data (FCM's own `gcm.*` / `google.c.*` keys are left out), as on Android.
* iOS: the Notification Service Extension is a required setup step, documented step by step in the README; the example ships one.
* Depends on `awesome_notifications: ^1.0.0-dev.2`, with the event delivery fixes below.
* The README shows the example app's icon, the community badges and a showcase image from real devices; its images load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev.1

* firebase_core ^5.2.0: Firebase Apple SDK 13 (macOS 11+ with Swift Package Manager) and Firebase Android BoM 35.2.0.
* The example declares the push entitlement and the remote-notification background mode, so it gets a token on iOS.
* Depends on `awesome_notifications: ^1.0.0-dev.1`.
* The README images (banner and screenshots) load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev

* Development preview of the 1.0.0 monorepo.
