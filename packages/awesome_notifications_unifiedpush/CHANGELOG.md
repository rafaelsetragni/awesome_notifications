## 1.0.0

* First stable version.
* Android: the images of a push (big picture, large icon) are shown. The package didn't declare the `INTERNET` permission, so an app without it (a release build that doesn't declare it itself) showed the push without its images.
* Android validated (with ntfy as the distributor): registration, displayed and data pushes, with the app running, in the background and closed.
* Linux: with the app closed, a push no longer opens the app. The D-Bus starts its push receiver (the executable with `--awn-unifiedpush-receiver`, no window, no Flutter), which decrypts it and has the core's notification keeper show the notification; the app receives its created and displayed events (terminated) when it starts. A data push, a new endpoint and an unregistration wait for the next `initialize`. `enableAppActivation()` writes the new service file, and an existing one is updated when the app starts.
* `isAppActivationEnabled()`: whether the distributor can start the app for a push (Linux: the D-Bus knows a service of the app's id; Android: always).

## 1.0.0-dev.11

* README: shorter and clearer.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later. Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* First version (preview). Linux push notifications through UnifiedPush: the user's D-Bus distributor, a Web Push subscription, end-to-end decryption (RFC 8291), pushes shown by the core and data for the app.
* Android support (preview): the official UnifiedPush connector (distributors such as ntfy, registration, Web Push keys and decryption); pushes shown by the core's native engine in every app state, data for the app (kept while the app is closed, delivered at the next `initialize`).
* Idempotency: a push already received (the payload's `idempotencyKey`, else the distributor's message id) creates no notification and emits no event again; the last 100 keys are kept across restarts.
