## 1.0.0-dev.10

* Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* Initial release (preview): Braze pushes built and shown by the awesome_notifications core, next to the official braze_plugin. Android: the Braze SDK's notification factory, installed as the process starts (works with the app terminated); iOS: a Notification Service Extension (`AwesomeBrazeServiceExtension`, product/pod `AwesomeNotificationsBrazeExtension`) and the app-side delegate.
* Braze fields (title, body, image, buttons, accent color, badge, visibility, duration, key-value pairs) mapped to the core's notification; awesome sections in the key-value pairs (structured or dot-flattened) take priority.
* Both plugins keep their events: the core's created, displayed, action, dismissed and initial action; Braze's open, button and delivery analytics, braze_plugin's push events and Braze's deep links.
* Android: the notification keeps the push's original keys in its extras and in the intent that opens the app.
