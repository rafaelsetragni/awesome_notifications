## 1.0.0-dev.11

* README: shorter and clearer.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later. Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* First version (preview). Linux push notifications through UnifiedPush: the user's D-Bus distributor, a Web Push subscription, end-to-end decryption (RFC 8291), pushes shown by the core and data for the app.
* Android support (preview): the official UnifiedPush connector (distributors such as ntfy, registration, Web Push keys and decryption); pushes shown by the core's native engine in every app state, data for the app (kept while the app is closed, delivered at the next `initialize`).
* Idempotency: a push already received (the payload's `idempotencyKey`, else the distributor's message id) creates no notification and emits no event again; the last 100 keys are kept across restarts.
