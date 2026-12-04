# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/icons/awesome_notifications_fcm.png" width="40" height="40" align="top" alt=""> awesome_notifications_fcm

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_fcm&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_fcm)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_fcm)

Firebase Cloud Messaging (push) for [awesome_notifications](https://pub.dev/packages/awesome_notifications).

Receive Firebase pushes and **display them through the awesome_notifications
engine** — same channels, layouts, action buttons, images and lifecycle events
as a local notification. The plugin is a *preprocessor*: it turns an incoming
Firebase message into a core notification and hands it to `createNotification`
natively, so `onNotificationCreated` / `onActionReceived` fire exactly as they do
for local notifications. The core stays push‑agnostic.

![A Firebase push on the iOS lock screen, the app and the Android notification shade](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/awesome-notifications-fcm.jpg)

*A Firebase push displayed by the Awesome Notifications engine on the iOS lock screen (left)
and in the Android notification shade (right), next to the example app (center).*

<br>

### **Key Features:**

* **FCM & native (APNs) token** events + on‑demand token retrieval.
* **Silent (data‑only) messages**, handled even while the app is terminated (in a
  dedicated background Dart isolate).
* **Server‑driven notifications**: a push can carry a full awesome payload
  (`content` / `actionButtons` / `schedule` / `localizations`), as structured
  JSON strings or dot‑flattened keys, merged over the standard FCM notification
  block.
* **Topic** subscribe / unsubscribe and token deletion.

<br>

## 📦 The awesome_notifications family

Every package of the family, and where each one runs:

| Package | Push | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| [`awesome_notifications`](https://pub.dev/packages/awesome_notifications) (the core) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 |🧪 |
| [`awesome_notifications_schedules`](https://pub.dev/packages/awesome_notifications_schedules) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | ❌ |
| [`awesome_notifications_localizations`](https://pub.dev/packages/awesome_notifications_localizations) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| `awesome_notifications_fcm` (this package) | ✅ | ✅ | ✅ | ✅ | ❌ | ❌ | 🧪 |
| [`awesome_notifications_wns`](https://pub.dev/packages/awesome_notifications_wns) | ✅ | ❌ | ❌ | ❌ | 🧪 | ❌ | ❌ |
| [`awesome_notifications_unifiedpush`](https://pub.dev/packages/awesome_notifications_unifiedpush) | ✅ | 🧪 | ❌ | ❌ | ❌ | 🧪 | ❌ |
| [`awesome_notifications_onesignal`](https://pub.dev/packages/awesome_notifications_onesignal) | ✅ | 🧪 | 🧪 | ❌ | ❌ | ❌ | ❌ |
| [`awesome_notifications_braze`](https://pub.dev/packages/awesome_notifications_braze) | ✅ | 🧪 | 🧪 | ❌ | ❌ | ❌ | ❌ |
| [`awesome_notifications_airship`](https://pub.dev/packages/awesome_notifications_airship) | ✅ | 🧪 | 🧪 | ❌ | ❌ | ❌ | ❌ |
| [`awesome_notifications_chat`](https://pub.dev/packages/awesome_notifications_chat) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_media`](https://pub.dev/packages/awesome_notifications_media) | ❌ | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_calls`](https://pub.dev/packages/awesome_notifications_calls) | 🔗 | ✅ | ✅ | 🧪 | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_live_activities`](https://pub.dev/packages/awesome_notifications_live_activities) | 🔗 | ✅ | ✅ | 🧪 | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_foreground_service`](https://pub.dev/packages/awesome_notifications_foreground_service) | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ |

✅ supported · 🔗 works with push · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

<br>

## Getting started

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.10
  awesome_notifications_fcm: ^1.0.0-dev.10
  firebase_core: ^5.2.0
```

Firebase is required. Add your Firebase config and enable push, then initialize Firebase in
Dart (below):

- **Android** — add `android/app/google-services.json` and apply the
  `com.google.gms.google-services` Gradle plugin in your app.
- **iOS** — add `GoogleService-Info.plist`, enable the **Push Notifications**
  and **Background Modes → Remote notifications** capabilities, and add the
  Notification Service Extension below. Requires iOS 15+.
- **macOS** — add `macos/Runner/GoogleService-Info.plist` to the Runner
  target, enable the **Push Notifications** capability in both entitlements
  files (`DebugProfile.entitlements` and `Release.entitlements`, key
  `com.apple.developer.aps-environment`) and keep
  `com.apple.security.network.client` in them. macOS has no Notification
  Service Extension: the running app builds each push (see
  [Platform support](#platform-support)).
- **Web** — add a web app to your Firebase project, pass its options to
  `Firebase.initializeApp(options: ...)` on the web, and give the web push
  certificate's public key (Project settings → Cloud Messaging → Web
  configuration → Web Push certificates) to `initialize(webVapidKey: ...)`.
  Nothing else: the pushes arrive in the service worker of
  `awesome_notifications`, registered by the plugin (no
  `firebase-messaging-sw.js` to add). Initialize `awesome_notifications`
  before this package, and serve the app over `https` (or `localhost`).

### Initialize Firebase first (required)

Call `await Firebase.initializeApp()` (from `firebase_core`) in `main`, before
`AwesomeNotificationsFcm().initialize(...)`, on every platform:

```dart
WidgetsFlutterBinding.ensureInitialized();
await Firebase.initializeApp(); // on the web: Firebase.initializeApp(options: ...)
```

This package doesn't configure Firebase by itself. Without that call, on iOS and macOS
Firebase isn't configured: `isFirebaseAvailable` answers `false`, the token is empty and no
push arrives. On the web there is no Firebase app to register the pushes with. On Android
the `google-services` Gradle plugin also configures Firebase natively when the app's process
starts (that's what lets pushes arrive with the app terminated), but call it there too: it is
the same `main` on every platform.

### iOS: Notification Service Extension (required)

On iOS, every push reaches the plugin through a **Notification Service
Extension**, a small second target of your app that iOS runs for each push before
showing it. Without it, iOS shows pushes by itself: no images, buttons or channel
settings, and none of the notification events (created, displayed, action,
dismissed) with your payload. Xcode can't let a plugin add a target, so you add it
once. These steps use Swift Package Manager, Flutter's default; with CocoaPods, steps 1 and 3
change as noted.

1. Turn on Swift Package Manager and let Flutter write the iOS project:
   ```bash
   flutter config --enable-swift-package-manager
   flutter build ios --config-only
   ```
   With CocoaPods, run only `flutter build ios --config-only`.
2. Open `ios/Runner.xcworkspace`. **File → New → Target → Notification Service
   Extension**, name it (for example `NotificationService`). Give it the same
   deployment target (iOS 15+) and Team as Runner.

   ![File → New → Target in Xcode](https://user-images.githubusercontent.com/40064496/194728921-ae8c464c-a53b-4d93-a71a-ea417fc620ce.png)

   ![Choosing Notification Service Extension](https://user-images.githubusercontent.com/40064496/194729005-3f645f12-f782-43fc-b686-6bad5a2f65e5.png)

   ![Naming the extension](https://user-images.githubusercontent.com/40064496/194729045-7956c95f-26ec-4f4a-9649-5f1bb0fbc575.png)
3. Select the new target, **General → Frameworks and Libraries → + → Add Other →
   Add Package Dependency → Add Local…**, pick the folder
   `ios/Flutter/ephemeral/Packages/.packages/awesome_notifications_fcm` (from pub.dev
   its name carries the version, e.g. `awesome_notifications_fcm-1.0.0`) and add
   its product **`AwesomeNotificationsFcmExtension`** to the extension.

   With CocoaPods, add the extension's target to `ios/Podfile` instead, below Runner's (which
   needs the `IosAwnCore` line of the
   [core's iOS setup](https://pub.dev/packages/awesome_notifications#-ios)), then run
   `pod install` in `ios/`:
   ```ruby
   target 'NotificationService' do
     use_frameworks!
     pod 'IosAwnCore', :path => '.symlinks/plugins/awesome_notifications/ios'
     pod 'AwesomeNotificationsFcmExtension', :path => '.symlinks/plugins/awesome_notifications_fcm/ios'
   end
   ```
4. Replace the content of the extension's `NotificationService.swift` with:
   ```swift
   import AwesomeNotificationsFcmExtension

   class NotificationService: DartAwesomeServiceExtension {}
   ```
5. Add the **App Groups** capability, with the same group, to Runner **and** to
   the extension: they share the channels and the events through it. Its name
   must start with `group.`. Either set your own name with the `AwnAppGroupName`
   key in both `Info.plist` files:
   ```xml
   <key>AwnAppGroupName</key>
   <string>group.com.example.app</string>
   ```
   or use the one the plugin generates, printed on the debug console when the app
   initializes the plugin (`[AwesomeNotifications] App Group: group.awn.…`).

   ![The generated App Group name on the debug console](https://user-images.githubusercontent.com/113704924/194730007-3e278bd3-a24d-481f-a99b-ae18a25ae36a.png)

   Runner, with **App Groups**, **Push Notifications** and **Background Modes →
   Remote notifications**:

   ![Runner capabilities](https://user-images.githubusercontent.com/113704924/194729763-adfb1d42-9bba-4aa5-908f-91eae574735e.png)

   The extension, with the same App Group:

   ![Extension App Group](https://user-images.githubusercontent.com/113704924/194729936-eb5877b9-0ed1-43d5-879a-07a4f13f253e.png)

   A fixed name with `AwnAppGroupName` in `Info.plist`:

   ![AwnAppGroupName in Info.plist](https://github.com/rafaelsetragni/awesome_notifications_fcm/blob/3138a8311076e8a54a5830fa71532cd135e65847/example/assets/images/Screenshot-fixed-app-group.png?raw=true)
6. In Runner's **Build Phases**, keep **Embed Foundation Extensions** above
   **Run Script** / **Thin Binary** if Xcode reports a dependency cycle.

Every push must carry `"mutable-content": 1` in its `aps` (see
[Sending a notification from your server](#sending-a-notification-from-your-server)),
or iOS skips the extension. The example app has the extension set up
(`example/ios/NotificationService`).

#### Add-ons in the extension

The extension builds each push through the add-ons it registers. With
[`awesome_notifications_chat`](https://pub.dev/packages/awesome_notifications_chat), a chat
push becomes a communication notification only when the extension registers the chat
add-on:

1. In step 3, add these folders and products to the extension (with CocoaPods, a `pod` line
   per product in the extension's target, with `:path => '.symlinks/plugins/<folder>/ios'`):

   | Folder | Product to link |
   |---|---|
   | `awesome_notifications` | `IosAwnCore` |
   | `awesome_notifications_fcm` | `AwesomeNotificationsFcmExtension` |
   | `awesome_notifications_chat` | `AwesomeNotificationsChatExtension` |

2. In step 4, the extension's `NotificationService.swift`:

   ```swift
   import AwesomeNotificationsChatExtension
   import AwesomeNotificationsFcmExtension
   import IosAwnCore

   class NotificationService: AwesomeServiceExtension {
       override func registerAddOns() {
           AwesomeFcmExtension.register()
           AwesomeChatExtension.register()
       }
   }
   ```

3. Declare `INSendMessageIntent` in the **extension's** `Info.plist` too (the
   `NSUserActivityTypes` block of the chat package's iOS setup). Don't add the
   Communication Notifications capability to the extension: it belongs to Runner only.

#### Critical alerts by push

Add the critical alerts entitlement
(`com.apple.developer.usernotifications.critical-alerts`, granted by Apple) to the extension
too, and send the key of a critical channel in `content.channelKey`.

#### Troubleshooting the extension

- **A push is shown as it arrived (the alert's text, no images, buttons or events):** the
  extension didn't run. Check `"mutable-content": 1` and an `alert` in `aps`, and that the
  extension is embedded in Runner. On the iOS Simulator, `xcrun simctl push` never runs the
  extension: test with a real push. With the chat add-on, also check its `Info.plist`
  declares `INSendMessageIntent`.
- **"Using bridging headers with module interfaces is unsupported":** set, on Runner,
  *Build Libraries for Distribution* → NO and *Require Only App-Extension-Safe API* → NO;
  on the extension, *Build Libraries for Distribution* → NO and *Require Only
  App-Extension-Safe API* → YES.
- **"Embedded binary is not signed with the same certificate as the parent app":** the
  extension's Team differs from Runner's. Select the same Team in both targets.
- **"Entitlement com.apple.developer.usernotifications.communication not found" on the
  extension:** remove the Communication Notifications capability (and its entitlements
  file) from the extension: it belongs to Runner only.
- **FCM answers `401 Invalid APNs credential` (`THIRD_PARTY_AUTH_ERROR`):** Firebase has no
  APNs key, or a key from another team. Upload the APNs authentication key (`.p8`) of the
  team that signs the app in **Project settings → Cloud Messaging**, with its Key ID and
  Team ID.

## Usage

The handlers **must be top‑level or static functions** so the background isolate
can resolve them while the app is terminated.

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_fcm/awesome_notifications_fcm.dart';
import 'package:firebase_core/firebase_core.dart';

Future<void> onFcmToken(String token) async => print('FCM token: $token');

@pragma('vm:entry-point')
Future<void> onSilentData(FcmSilentData silent) async {
  print('Silent push: ${silent.data} (source ${silent.createdSource})');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  await AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'push',
      channelName: 'Push',
      channelDescription: 'Firebase notifications',
    ),
  ]);

  await AwesomeNotificationsFcm().initialize(
    onFcmTokenHandle: onFcmToken,
    onFcmSilentDataHandle: onSilentData,
    debug: true,
  );

  runApp(const MyApp());
}
```

### Token, topics and availability

```dart
final fcm = AwesomeNotificationsFcm();

final available = await fcm.isFirebaseAvailable;
final token     = await fcm.requestFirebaseAppToken();

await fcm.subscribeToTopic('news');
await fcm.unsubscribeToTopic('news');
await fcm.deleteToken();
```

Push works on Android, iOS, macOS and the web. On Windows and Linux the same calls
are safe: they answer "unavailable" (`false`, an empty token) instead of
throwing, so one code base runs everywhere. Use
`AwesomeNotificationsFcm.isPlatformSupported` to adapt the UI.


## 🔁 Idempotency

Push services deliver **at least once**: the same message may arrive twice. This package is
**idempotent**: a push already received creates no notification, emits no
`onNotificationCreated` / `onNotificationDisplayed` event again, and reaches the silent data
handler once.

Set an **`idempotencyKey`** at the top level of the payload: a text that identifies the event,
the same in every resend of it and different for every other event.

```json
{ "idempotencyKey": "order-1234-shipped", "content": { "id": 1234, "channelKey": "orders", "title": "Your order has shipped" } }
```

* **Without it:** the message id Firebase gives every message is the key. It recognizes a message Firebase delivered twice; your own key also covers an event your server sends again as a new message.
* **Memory:** the last 100 keys, kept across app restarts (Android: the app's preferences; iOS and macOS: the App Group; Web: the service worker's Cache API).
* **iOS Notification Service Extension:** iOS shows every push that reaches the extension (only Apple's filtering entitlement lets one drop a push). A repeated push is shown again there, but its events are not emitted again.
* **FCM data:** `idempotencyKey` is one more data key, next to `content`.
* **Across services:** the keys are kept per push package: send each device's events through one service.
* **With the notification `id`:** a notification created with the `id` of one already on screen **replaces** it, so a repeated push can never pile up on screen; the `idempotencyKey` also keeps the events and the silent data from repeating. Give your pushes both.

<br>

## 🧩 With the other push packages

This package covers Android, iOS, macOS and the Web. To reach every platform, add the other push packages to the same app:

| Package | Platforms | Push service | What your server keeps for each device |
|---|---|---|---|
| [`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm) | Android, iOS, macOS, Web | Firebase Cloud Messaging (APNs on Apple platforms) | the FCM token |
| [`awesome_notifications_wns`](https://pub.dev/packages/awesome_notifications_wns) | Windows | Windows Push Notification Services | the channel URI |
| [`awesome_notifications_unifiedpush`](https://pub.dev/packages/awesome_notifications_unifiedpush) | Android, Linux | UnifiedPush (the distributor the user installed) | a Web Push subscription |

* **They share nothing.** Each package listens to its own push service, so adding one doesn't
  change how another receives. Where a package's service doesn't exist it answers
  "unavailable" (`false`, an empty token, `null`) instead of throwing: the same code
  initializes all of them.
* **The same payload.** Every push package reads the same awesome payload (`content`,
  `actionButtons`, `schedule`, `localizations`, `conversation`, …): your server builds a push
  once. FCM data values must be strings (each section as a JSON string, or dot-flattened
  keys); WNS and UnifiedPush take the JSON object itself.
* **The same events.** A push of any service creates the same events as a local notification.
  `createdSource` is `Firebase` for FCM pushes; WNS and UnifiedPush pushes report `Local` for
  now.
* **One service per device.** Your server keeps, for each device, the service it uses and its
  address, and sends each event through that service only. The idempotency keys are kept per
  package: an event sent through two services to one device is shown twice.
* **On Android, with `awesome_notifications_unifiedpush`:** both can be active. Register in
  UnifiedPush only the devices that should use it (for example, those with a distributor and
  without Google Play services).
* **With `firebase_messaging`:** both can be in the same app on Android, iOS and macOS, with
  nothing to set up. Every push is still shown by Awesome Notifications only (never by the
  Firebase SDK, never twice) and creates the same events. firebase_messaging keeps its API:
  tokens (`getToken`, `onTokenRefresh`, `onRegistered`), topics, `onMessage`,
  `onBackgroundMessage`, and a tap on a push shown here reaches both `onActionReceivedMethod`
  (or `getInitialNotificationAction`) and `onMessageOpenedApp` (or `getInitialMessage`).
  * On Android, Firebase starts a single messaging service: this package's, which has the
    higher priority, and which hands firebase_messaging the tokens its own service would
    have received. On iOS and macOS, the core keeps the notification delegate it replaces
    and forwards to it what isn't its own.
  * Where only one of them can decide, Awesome Notifications does:
    `setForegroundNotificationPresentationOptions` doesn't apply to the pushes shown here (their
    channel and `displayOnForeground` decide); only a tap on the notification itself reaches
    `onMessageOpenedApp` (its buttons and its dismissal are this package's events only); and
    on iOS, a tap that launches the app on a notification built in the app from a data push
    (not by the service extension) reaches `onMessageOpenedApp` instead of
    `getInitialMessage`, which firebase_messaging only fills from a remote notification.
  * Not on the web yet: each one registers its own service worker.
* **Not with UnifiedPush's `embedded-fcm-distributor`** library: it declares its own Firebase
  messaging service, and Firebase starts only one, this package's, so the distributor never
  receives its pushes.
* **Not with [`awesome_notifications_onesignal`](https://pub.dev/packages/awesome_notifications_onesignal),
  [`awesome_notifications_braze`](https://pub.dev/packages/awesome_notifications_braze) or
  [`awesome_notifications_airship`](https://pub.dev/packages/awesome_notifications_airship):**
  on Android, each of these services' SDK receives its pushes through Firebase itself, and only
  one of them gets each push; on iOS, an app has a single Notification Service Extension. Use
  one of them instead of this package when you send through that service.

<br>

## Platform support

| Feature | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| FCM and native token | ✅ | ✅ (APNs) | ✅ (APNs) | ❌ | ❌ | 🧪 (FCM token) |
| Displayed push (images, buttons, events) | ✅ | ✅ | ✅ | ❌ | ❌ | 🧪 |
| Silent data, app running | ✅ | ✅ | ✅ | ❌ | ❌ | 🧪 |
| Silent data, app in background or terminated | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ |
| Topics | ✅ | ✅ | ✅ | ❌ | ❌ | ❌ (your server subscribes the token) |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

- **Web:**
  - With a page of the app visible, a push is shown through the core, as a
    local notification: the add-ons (translations, chat) and the four events
    work. Without one, the service worker shows it by itself, from the same
    payload (title, body, images and buttons), and the app's pages, if any are
    open, receive its created and displayed events.
  - Silent data needs a page of the app open (the service worker has no
    Dart to run). With no page open, the browser may show its own "updated in
    the background" notification for a silent push.
  - Firebase's web SDK has no topics: `subscribeToTopic` answers `false`, and
    your server subscribes the token instead.
  - Try it with `flutter run -d web-server` in your own Chrome (see the core's
    README), passing the web app's options as in the example:
    `--dart-define=FIREBASE_WEB_API_KEY=... --dart-define=FIREBASE_WEB_APP_ID=...
    --dart-define=FIREBASE_WEB_SENDER_ID=... --dart-define=FIREBASE_WEB_PROJECT_ID=...
    --dart-define=FIREBASE_WEB_VAPID_KEY=...`
- **Windows and Linux:** Firebase Cloud Messaging doesn't deliver pushes to
  desktop apps; on these platforms the package answers "unavailable". Use
  [`awesome_notifications_wns`](https://pub.dev/packages/awesome_notifications_wns)
  on Windows and
  [`awesome_notifications_unifiedpush`](https://pub.dev/packages/awesome_notifications_unifiedpush)
  on Linux, in the same app.
- **macOS:**
  - macOS never launches a terminated app for a push, and there is no
    background Dart isolate there. So silent data only reaches a running app.
    Displayed pushes are shown in every state.
  - If the user once denied notifications, macOS never asks again: the
    permission request answers false right away until the user enables it in
    *System Settings → Notifications*.

### Sending a notification from your server

Send an FCM **data** message whose keys hold the awesome payload. The `content`
section is required to display; `actionButtons` / `schedule` / `localizations`
are optional.

```json
{
  "data": {
    "content": "{\"id\":1,\"channelKey\":\"push\",\"title\":\"Hello\",\"body\":\"From the server\"}",
    "actionButtons": "[{\"key\":\"OPEN\",\"label\":\"Open\"}]"
  }
}
```

The sections can also be sent dot‑flattened (`"content.title": "Hello"`,
`"actionButtons.0.key": "OPEN"`); `"true"` / `"false"` become booleans and
`"null"` drops the key. Platform‑specific overrides go under `Android` / `iOS`
with the same shape (`{"content": {…}, "actionButtons": […]}`).

A data message **without** displayable content is delivered to
`onFcmSilentDataHandle` instead.

The notification keeps the push's original keys: on iOS in its `userInfo`, on Android in its extras and in the intent that opens the app.

A push with an FCM `notification` block works too: on Android the plugin builds
it in any app state, and its `data` keys become the payload of every event. On
iOS, the extension builds every push that carries `mutable-content`:

```json
"apns": {
  "payload": {
    "aps": {
      "alert": { "title": "Hello", "body": "From the server" },
      "mutable-content": 1
    }
  }
}
```

### Sending from the Firebase console

In **Messaging → New campaign → Notifications**, fill the steps up to
**Additional options** and put the payload, dot‑flattened, in **Custom data**.
**Send test message** takes the FCM token printed by the app.

![Flattened payload in the Firebase console custom data](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications_fcm/412e26483b8a40e04b7359976065aad487f6e522/example/assets/readme/Awesome_Notifications_FCM-Firebase_console.png)

### Trying it with Postman

[`example/postman/awesome_notifications_fcm.postman_collection.json`](example/postman/awesome_notifications_fcm.postman_collection.json)
has ready pushes (flattened and stringified payloads, localizations, platform
overrides and silent data) for the example app. Set `project_id`,
`bearer_token` (an OAuth2 access token with the `firebase.messaging` scope) and
`fcm_token` (printed by the example app). Its images are pinned to a commit of
this repository, so they don't expire.

### Sending through Amazon SNS or Azure Notification Hubs

Amazon SNS and Azure Notification Hubs run on your server and forward each push to Firebase.
The app needs nothing else: your server registers the FCM token the app received
(`onFcmTokenHandle`) with the service, and sends the same `message` as above inside the
service's envelope. Each service keeps its own id for the device; the token stays the one
Firebase gave the app.

**Amazon SNS**

1. Create a platform application for **Firebase Cloud Messaging**, with the service account key
   of your Firebase project.
2. For each device, call `CreatePlatformEndpoint` with the FCM token. It answers the endpoint's
   ARN, which your server keeps. When `onFcmTokenHandle` brings a new token, call it again with
   the new one: the call is idempotent.
3. Publish to the endpoint with `MessageStructure` set to `json`. SNS takes the FCM v1 `message`
   as a string inside `GCM`, and requires a `default` text:

   ```python
   import json

   message = {"data": {
       "content": json.dumps({"id": 1, "channelKey": "push",
                              "title": "Hello", "body": "From SNS"}),
       "actionButtons": json.dumps([{"key": "OPEN", "label": "Open"}]),
   }}
   sns.publish(
       TargetArn=endpoint_arn,
       MessageStructure="json",
       Message=json.dumps({
           "default": "Hello",
           "GCM": json.dumps({"fcmV1Message": {"message": message}}),
       }),
   )
   ```

**Azure Notification Hubs**

1. In the hub, set the **Google (FCM v1)** credentials with the service account key of your
   Firebase project.
2. For each device, create or overwrite an installation with the FCM token as its push channel.
   When `onFcmTokenHandle` brings a new token, overwrite it with the new one:

   ```json
   {
     "installationId": "<an id your server picks for the device>",
     "platform": "fcmv1",
     "pushChannel": "<FCM token>",
     "tags": ["user:42"]
   }
   ```
3. Send with the `ServiceBusNotification-Format: fcmV1` header. The body is the FCM v1
   `message`, with the data values as strings:

   ```json
   {
     "message": {
       "data": {
         "content": "{\"id\":1,\"channelKey\":\"push\",\"title\":\"Hello\",\"body\":\"From Azure\"}"
       }
     }
   }
   ```

Services that put their own SDK in the app (OneSignal, Braze, Airship) are not relays: on
Android their SDK receives the pushes through Firebase itself, so they can't share the app with
this package. Each one has its own package, built on the service's official plugin (see
[With the other push packages](#-with-the-other-push-packages)).

## How it works

| Layer | Role |
|---|---|
| Dart | Thin channel facade + the background‑isolate entry point for silent data. |
| Android | A `FirebaseMessagingService` parses each push and posts it through the Flutter‑free core engine (no Flutter engine required — works while terminated). |
| iOS | The Notification Service Extension rebuilds each push through the shared `IosAwnCore` engine; silent data runs in a headless engine. |
| macOS | Same engine and parser as iOS. The plugin hooks the app delegate's APNs callbacks (FlutterMacOS does not forward them), and silent data goes to the running engine. |

On iOS the Notification Service Extension builds each push through the same
engine and parser; the events it can't deliver (no app running) wait in the App
Group until the app sets its listeners, as in 0.12.1.

> **Scope:** remote‑control keys (server‑triggered dismiss/cancel) are planned
> in a follow‑up.
