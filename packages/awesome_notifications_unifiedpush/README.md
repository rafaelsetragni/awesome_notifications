# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/c1c75ac747f950c3c325e84f277f0880021a9cdc/assets/readme/icons/awesome_notifications_unifiedpush.png" width="40" height="40" align="top" alt=""> awesome_notifications_unifiedpush

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_unifiedpush%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_unifiedpush)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_unifiedpush)

Android and Linux push notifications for
[awesome_notifications](https://pub.dev/packages/awesome_notifications), through
**[UnifiedPush](https://unifiedpush.org)**: the open push standard of Linux, and of Android
devices without Google Play services. Your server sends standard, end-to-end encrypted **Web
Push** messages, and each one is shown as a regular awesome notification.

<br>

### **Key Features:**

* **No vendor account:** any UnifiedPush server (ntfy, NextPush, Gotify, Autopush) and any
  distributor.
* **A standard Web Push subscription:** any Web Push library of your server sends to it.
* **End-to-end encryption** (RFC 8291): the distributor and the server never read the content.
* **Server-driven notifications** from an awesome payload; anything else arrives as data.
* **Works with the app closed:** the push is shown without opening the app; data waits for it.

<br>

## 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>

## 📲 Installation

```yaml
dependencies:
  awesome_notifications: ^1.0.0
  awesome_notifications_unifiedpush: ^1.0.0
```

### What the user needs

A **distributor**, the app that keeps the connection to the push server. On Android, an app
such as [ntfy](https://unifiedpush.org/users/distributors/ntfy/) (from F-Droid or Google
Play) or another [distributor](https://unifiedpush.org/users/distributors/). On KDE Plasma,
[KUnifiedPush](https://unifiedpush.org/users/distributors/kunifiedpush/) (in *System
Settings → Push Notifications*, configured with a server such as [ntfy.sh](https://ntfy.sh)
or the user's own). Other desktops can install any distributor that implements the
[UnifiedPush D-Bus spec](https://unifiedpush.org/developers/spec/dbus/).

### Android

Nothing to set up: the package declares its service and uses the official
[UnifiedPush connector](https://unifiedpush.org/kdoc/connector/).

### Linux: your app's id

The app is reached on the D-Bus by its **application id**: the `APPLICATION_ID` of
`linux/CMakeLists.txt` (for example `com.example.myapp`). Keep it stable: the distributor
knows your app by it.

### Linux: starting the app for a push

To receive pushes while the app is closed, the D-Bus must be able to start its push
receiver: the app's executable with `--awn-unifiedpush-receiver` and the application id,
which runs without a window or Flutter. Install a service file named after the application
id. Packages usually ship it:

```ini
# /usr/share/dbus-1/services/com.example.myapp.service
# (Flatpak: /app/share/dbus-1/services/)
[D-BUS Service]
Name=com.example.myapp
Exec=/usr/bin/myapp --awn-unifiedpush-receiver com.example.myapp
```

For an app that isn't packaged, `AwesomeNotificationsUnifiedPush().enableAppActivation()`
writes it to the user's folder (`~/.local/share/dbus-1/services/`), pointing to the running
executable. `isAppActivationEnabled()` tells whether the bus can start it (with the app's
own file or a package's).

The receiver decrypts the push and shows its notification; the app receives its created and
displayed events when it starts. A data push, a new endpoint or an unregistration waits for
the next `initialize`. The app never opens by itself.

<br>

## 🚀 Usage

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_unifiedpush/awesome_notifications_unifiedpush.dart';

@pragma('vm:entry-point')
Future<void> onNewEndpoint(UnifiedPushEndpoint endpoint) async {
  // Send endpoint.toSubscription() to your server: a standard Web Push subscription.
}

@pragma('vm:entry-point')
Future<void> onMessage(UnifiedPushMessage message) async {
  print('Data push: ${message.text}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'push',
      channelName: 'Push notifications',
      channelDescription: 'Notifications from our server',
    ),
  ]);

  final push = AwesomeNotificationsUnifiedPush();
  await push.initialize(
    onNewEndpoint: onNewEndpoint,
    onMessage: onMessage,
    vapid: '<your server VAPID public key>', // when your distributor requires one
  );

  // At every start: the distributor answers the same endpoint.
  final result = await push.register();
  if (result.failure == UnifiedPushFailure.chooseDistributor) {
    // Several are installed: let the user pick one of push.distributors(),
    // then push.register(distributor: chosen).
  }
  runApp(const MyApp());
}
```

`register` picks the distributor already chosen, the user's default distributor (Android) or
the `UNIFIEDPUSH_DISTRIBUTOR` environment variable (Linux), or the only one installed; with
none, or several, it says so (`UnifiedPushFailure.noDistributor` / `chooseDistributor`).
`distributors()` lists package names on Android and bus names on Linux. `unregister()` stops
the pushes. The Web Push keys are created once and are readable only by the app.

### The payload

A push whose body is a JSON object with a `content` section is shown as a notification, with
the same fields as `createNotification` (the same payload as
`awesome_notifications_fcm`, but sent as the JSON object itself):

```json
{
  "content": {
    "id": 10,
    "channelKey": "push",
    "title": "Your order is on its way",
    "body": "It arrives in about <b>20 minutes</b>.",
    "largeIcon": "https://example.com/courier.png",
    "payload": { "orderId": "1234" }
  },
  "actionButtons": [
    { "key": "TRACK", "label": "Track" },
    { "key": "LATER", "label": "Later", "actionType": "SilentAction" }
  ]
}
```

Add-on sections (`localizations`, `chat`, …) work too. Anything else (another JSON object,
plain text, or a payload with `"isSilentData": true`) reaches `onMessage`. These pushes
report `createdSource` as `Local` for now.

### Sending a push from your server

Send to the subscription like to a browser, with any Web Push library (`aes128gcm`
encoding). For example, with [web-push](https://www.npmjs.com/package/web-push) in Node:

```js
const webpush = require('web-push');
webpush.setVapidDetails('mailto:you@example.com', VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY);

await webpush.sendNotification(
  subscription, // the app's endpoint.toSubscription()
  JSON.stringify({ content: { id: 10, channelKey: 'push', title: 'Hello from UnifiedPush' } }),
  { contentEncoding: 'aes128gcm', urgency: 'high' },
);
```

The message must fit in 4096 bytes once encrypted. To try it, run the example (on Android, or
`flutter run -d linux`), register with your distributor and copy the subscription it shows.

<br>

## 🔁 Idempotency

The same push may arrive twice. Set an **`idempotencyKey`** at the top level of the payload
(the same in every resend of an event, different for every other event) and a repeated push
creates no notification, no events and no second data delivery:

```json
{ "idempotencyKey": "order-1234-shipped", "content": { "id": 1234, "channelKey": "orders", "title": "Your order has shipped" } }
```

* **Without it:** on Linux, the distributor's message id is the key, when it gives one (it
  doesn't cover an event your server sends again as a new message). On Android the
  distributors give no message id: every push counts.
* The last 100 keys are kept across restarts. The key is read after decryption, so it stays
  private between your server and the app.
* Also give the notification an `id`: a notification with the `id` of one on screen
  **replaces** it.

<br>

## 🧩 With the other push packages

Add [`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm) and
[`awesome_notifications_wns`](https://pub.dev/packages/awesome_notifications_wns) to reach the
other platforms; they don't interfere with each other.

* **On Android, with `awesome_notifications_fcm`:** both can be active. Register in
  UnifiedPush only the devices that should use it (for example, those with a distributor and
  without Google Play services), and send each device's events through one service only: the
  idempotency keys are kept per package, so an event sent through both is shown twice.
* **Don't use UnifiedPush's `embedded-fcm-distributor`** library (an FCM fallback for
  UnifiedPush on Android): it declares its own Firebase messaging service, which conflicts with
  `awesome_notifications_fcm`.

<br>

## 📱 Platform support

| Feature | Android | Linux |
|---|:-:|:-:|
| Distributors, registration and endpoint | ✅ | ✅ |
| Displayed push (awesome payload) | ✅ | ✅ |
| Data push, app running | ✅ | ✅ |
| Displayed push while the app is closed | ✅ (no Flutter engine) | ✅ (no window) |
| Data push while the app is closed | ✅ (at the next `initialize`) | ✅ (at the next `initialize`) |

✅ supported · 🧪 preview (implemented, still being validated) · ❌ not available on this platform

- **Android:** a data push that arrives while the app is closed is kept (the last 100) and
  reaches `onMessage` when the app initializes this package again; no background isolate is
  started for it.
- **Linux:** the decryption with the app closed uses the system's OpenSSL (`libcrypto`), loaded
  when needed; without it, the push waits for the app, which decrypts it at the next
  `initialize`.

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications): the notifications
  this package shows.
- [UnifiedPush](https://unifiedpush.org): the standard, distributors and servers.
