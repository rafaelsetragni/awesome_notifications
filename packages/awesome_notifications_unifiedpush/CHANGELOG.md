## 1.0.0-dev.10

* First version (preview). Linux push notifications through UnifiedPush: the user's D-Bus distributor, a Web Push subscription, end-to-end decryption (RFC 8291), pushes shown by the core and data for the app.
* Idempotency: a push already received (the payload's `idempotencyKey`, else the distributor's message id) creates no notification and emits no event again; the last 100 keys are kept across restarts.
