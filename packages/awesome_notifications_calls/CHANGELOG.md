## 1.0.0

* First stable version.
* macOS: the call window shows while the app is in the background; in the foreground the app shows the call. Accept brings the app to the front for a video call; the other buttons leave the app where it is.
* Linux: a call shows in a window of its own too while the app is in the background, at the top right of the screen and over the other windows, instead of a notification: the name, the call's state, the avatar, Decline and Accept, then the call's time and Hang up. It rings with the notification's or the channel's sound, else the desktop's incoming call sound. A tap outside the buttons, or Accept on a video call, brings the app to the front; the other buttons leave it where it is. The missed call notification is still posted.
* Linux validated.

## 1.0.0-dev.11

* macOS: a call shows in a window of its own, over the other windows and on every Space, instead of a notification: the name, the call's state, the avatar, Decline and Accept, then the call's time and Hang up. It rings with the notification's or the channel's sound, else the iPhone's default ringtone. A tap outside the buttons brings the app to the front with the action event of a notification tap, and the call goes on. The missed call notification is still posted.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later. Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* iOS and macOS: builds with CocoaPods, through the `IosAwnCore` pod of `awesome_notifications` (one line in the app's `Podfile`, see its iOS setup).

## 1.0.0-dev.9

* Android: upgrading the package without `flutter clean` could leave classes out of the app, in debug and in release (a missing class at run time, or an app that doesn't compile), because of Kotlin's incremental compilation. Each package now compiles again when its version changes. An app that is already missing classes is fixed by upgrading to this version, or by `flutter clean`.
* Depends on `awesome_notifications: ^1.0.0-dev.9`.

## 1.0.0-dev.8

* Depends on `awesome_notifications: ^1.0.0-dev.8`.

## 1.0.0-dev.7

* Depends on `awesome_notifications: ^1.0.0-dev.7`.

## 1.0.0-dev.6

* Depends on `awesome_notifications: ^1.0.0-dev.6`, with the core APIs of 0.12.1 that were missing: the badge, channel removal, permissions and settings pages, display rules.

## 1.0.0-dev.5

* iOS: validated on a real device, now listed as supported.
* Depends on `awesome_notifications: ^1.0.0-dev.5`, which shows notifications on the web.

## 1.0.0-dev.4

* The pub.dev screenshot is square, so the search thumbnail shows it whole.
* Depends on `awesome_notifications: ^1.0.0-dev.4`.

## 1.0.0-dev.3

* pub.dev shows a screenshot of the final notification on iOS and on Android.
* Depends on `awesome_notifications: ^1.0.0-dev.3`, compatible with WebAssembly.
* The README opens with the key features and the whole package family.
* Code formatted for the current Dart formatter, with no analyzer warnings.

## 1.0.0-dev.2

* Depends on `awesome_notifications: ^1.0.0-dev.2`, with the event delivery fixes below.
* The README shows the example app's icon, the community badges and a showcase image from real devices; its images load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev.1

* Android: a pending full-screen-intent request is answered when the activity leaves for good (a config change keeps it waiting).
* The example bundles the caller's photo, so it shows without a connection.
* Depends on `awesome_notifications: ^1.0.0-dev.1`.
* The README images (banner and screenshots) load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev

* Calls package (in development).
