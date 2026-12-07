## 1.0.0-dev.12

* Depends on the stable core (`awesome_notifications` 1.0.0). This package stays in preview until it is validated on devices.

## 1.0.0-dev.11

* iOS: a push shown by the Notification Service Extension is created and displayed with the app's lifecycle (Foreground, Background or Terminated), instead of always Terminated; an app closed from the app switcher is Terminated.
* README: the iOS setup has all its steps here (the Notification Service Extension and the App Group), with Swift Package Manager.
* Example: the core's event snackbars, and its event log records the core's created, displayed, action and dismissed events with their time.

## 1.0.0-dev.10

* Android: the plugin uses Flutter's built-in Kotlin instead of applying the Kotlin Gradle Plugin, which future Flutter versions will refuse.
* Initial release (preview): Airship pushes built and shown by the awesome_notifications core,
  next to the official `airship_flutter` plugin.
  * Android: Airship's notification provider replaced through an Airship plugin extender, in
    every app state; each tap and button is also reported to Airship (its actions, analytics
    and `onNotificationResponse`).
  * iOS: `AwesomeAirshipServiceExtension` for the app's Notification Service Extension (Swift
    Package Manager), running Airship's own extension first (media attachments); the core's
    button categories are kept among Airship's.
  * Airship's keys mapped to the core's model; the awesome sections in the payload take
    priority. Idempotency by `idempotencyKey` or Airship's send id.
  * Android: the notification keeps the push's original keys in its extras and in the intent that opens the app.
