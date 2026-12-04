## 1.0.0-dev.10

* Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* Initial release (preview): OneSignal pushes built and shown by the awesome_notifications core, on top of the official `onesignal_flutter` plugin.
* Android: the OneSignal SDK's notification service extension, in every app state (also with the app closed); the SDK's own display is suppressed, and is kept as a fallback when the core can't show a push.
* iOS: `AwesomeOneSignalServiceExtension`, a Notification Service Extension that builds the push with the core and then runs OneSignal's extension work (badge increments, confirmed deliveries).
* OneSignal's fields (title, message, images, icons, group, buttons, launch URL, additional data) mapped to the awesome model; awesome sections in the additional data take priority.
* Both plugins' events: the core's action, created, displayed and dismissed events, and onesignal_flutter's click and foreground listeners with OneSignal's open statistics (the exceptions are listed in the README).
* Android: the notification keeps the push's original keys in its extras and in the intent that opens the app.
