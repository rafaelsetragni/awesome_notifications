## 1.0.0-dev.8

* Depends on `awesome_notifications: ^1.0.0-dev.8`.

## 1.0.0-dev.7

* First version: `AndroidForegroundService`, as in 0.12.1, in its own package.
* Every service type up to Android 15.
* Fixes over 0.12.1: the start completes when the notification is shown, `redeliverIntent` works, and an invalid request is answered as an error instead of closing the app.
* Fixes the crash of the app when Android recreated the service.
