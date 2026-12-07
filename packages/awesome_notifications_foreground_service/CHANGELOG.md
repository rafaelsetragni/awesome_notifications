## 1.0.0

* First stable version.

## 1.0.0-dev.11

* README: shorter and clearer.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later. Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.

## 1.0.0-dev.9

* Android: upgrading the package without `flutter clean` could leave classes out of the app, in debug and in release (a missing class at run time, or an app that doesn't compile), because of Kotlin's incremental compilation. Each package now compiles again when its version changes. An app that is already missing classes is fixed by upgrading to this version, or by `flutter clean`.
* Depends on `awesome_notifications: ^1.0.0-dev.9`.

## 1.0.0-dev.8

* Depends on `awesome_notifications: ^1.0.0-dev.8`.

## 1.0.0-dev.7

* First version: `AndroidForegroundService`, as in 0.12.1, in its own package.
* Every service type up to Android 15.
* Fixes over 0.12.1: the start completes when the notification is shown, `redeliverIntent` works, and an invalid request is answered as an error instead of closing the app.
* Fixes the crash of the app when Android recreated the service.
