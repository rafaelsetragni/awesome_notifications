## 1.0.0-dev.12

* Depends on the stable core (`awesome_notifications` 1.0.0). This package stays in preview until it is validated on devices.

## 1.0.0-dev.11

* iOS: a push shown by the Notification Service Extension is created and displayed with the app's lifecycle (Foreground, Background or Terminated); an app closed from the app switcher is Terminated.
* README: the iOS setup has all its steps here (the Notification Service Extension and the App Group).
* Example: the core's event snackbars, and its event log records the core's created, displayed, action and dismissed events with their time.

## 1.0.0-dev.10

* Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* Initial release (preview): Braze pushes built and shown by the awesome_notifications core, next to the official braze_plugin. Android: the Braze SDK's notification factory, installed as the process starts (works with the app terminated); iOS: a Notification Service Extension (`AwesomeBrazeServiceExtension`, product/pod `AwesomeNotificationsBrazeExtension`) and the app-side delegate.
* Braze fields (title, body, image, buttons, accent color, badge, visibility, duration, key-value pairs) mapped to the core's notification; awesome sections in the key-value pairs (structured or dot-flattened) take priority.
* Both plugins keep their events: the core's created, displayed, action, dismissed and initial action; Braze's open, button and delivery analytics, braze_plugin's push events and Braze's deep links.
* Android: the notification keeps the push's original keys in its extras and in the intent that opens the app.
