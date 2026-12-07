## 1.0.0

* First stable version.
* `NotificationAndroidCrontab` and `CronHelper` are back with the 0.12.1 API: a crontab expression, precise dates or both, with the initial and expiration dates. The listed schedules read them again.
* Windows and Linux: crontab schedules fire. They were accepted and never fired.
* Linux: schedules fire while the app is closed, and repeat for as long as they exist: the core's notification keeper shows them, and starts again at login while there are schedules. The app receives their displayed events when it opens.
* Linux validated.

## 1.0.0-dev.11

* README: shorter and clearer.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later. Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* iOS and macOS: builds with CocoaPods, through the `IosAwnCore` pod of `awesome_notifications` (one line in the app's `Podfile`, see its iOS setup).

## 1.0.0-dev.9

* Android: upgrading the package without `flutter clean` could leave classes out of the app, in debug and in release (a missing class at run time, or an app that doesn't compile), because of Kotlin's incremental compilation. Each package now compiles again when its version changes. An app that is already missing classes is fixed by upgrading to this version, or by `flutter clean`.
* Depends on `awesome_notifications: ^1.0.0-dev.9`.

## 1.0.0-dev.8

* Depends on `awesome_notifications: ^1.0.0-dev.8`.

## 1.0.0-dev.7

* Android: the displayed event tells the app's lifecycle, and is delivered when a terminated app starts again.
* iOS and macOS: the displayed events of the schedules that fired without the app are delivered when it comes back.
* iOS: ships its privacy manifest (required reason APIs).
* Depends on `awesome_notifications: ^1.0.0-dev.7`.

## 1.0.0-dev.6

* Scheduled notifications respect `displayOnForeground` and `displayOnBackground`, as in 0.12.1 (Android).
* `NotificationAndroidCrontab` isn't available yet.
* Depends on `awesome_notifications: ^1.0.0-dev.6`, with the core APIs of 0.12.1 that were missing: the badge, channel removal, permissions and settings pages, display rules.

## 1.0.0-dev.5

* Depends on `awesome_notifications: ^1.0.0-dev.5`, which shows notifications on the web.

## 1.0.0-dev.4

* The pub.dev screenshot is square, so the search thumbnail shows it whole.
* Depends on `awesome_notifications: ^1.0.0-dev.4`.

## 1.0.0-dev.3

* pub.dev shows a screenshot of the final notification on iOS and on Android.
* Depends on `awesome_notifications: ^1.0.0-dev.3`, compatible with WebAssembly.
* The README opens with the key features and the whole package family.

## 1.0.0-dev.2

* Depends on `awesome_notifications: ^1.0.0-dev.2`, with the event delivery fixes below.
* The README shows the example app's icon, the community badges and a showcase image from real devices; its images load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev.1

* Depends on `awesome_notifications: ^1.0.0-dev.1`.
* The README images (banner and screenshots) load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev

* Development preview of the 1.0.0 monorepo.
