# awesome_notifications_airship_example

Airship pushes shown by awesome_notifications, next to the official `airship_flutter` plugin.

```bash
flutter run --dart-define=AIRSHIP_APP_KEY=<key> --dart-define=AIRSHIP_APP_SECRET=<secret>
```

Android also needs your Firebase `google-services.json` in `android/app/` and the
`com.google.gms.google-services` Gradle plugin (Airship receives its pushes through
Firebase Cloud Messaging). iOS needs the Push Notifications capability, your Team and the
Notification Service Extension of `ios/NotificationService` (see the package README).
