# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/c1c75ac747f950c3c325e84f277f0880021a9cdc/assets/readme/icons/awesome_notifications_unifiedpush.png" width="40" height="40" align="top" alt=""> awesome_notifications_unifiedpush

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_unifiedpush&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_unifiedpush)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_unifiedpush)

Android and Linux push notifications for
[awesome_notifications](https://pub.dev/packages/awesome_notifications), through
**[UnifiedPush](https://unifiedpush.org)**.

UnifiedPush is an open standard where a **distributor**, chosen and installed by the user
(such as ntfy on Android, or KUnifiedPush on KDE Plasma), keeps the connection to a push server
and wakes the apps for their messages. Linux has no push service of its own; on Android it is
the push service of devices without Google Play services, and of users who prefer not to
depend on Google. Your server sends
standard **Web Push** messages, encrypted for keys only this app holds; this package decrypts
them and **shows each push through the awesome_notifications engine**: same channels,
layouts, buttons, images and events as a local notification.

<br>

### **Key Features:**

* **No vendor account:** any UnifiedPush server (ntfy, NextPush, Gotify, Autopush) and any
  distributor of the UnifiedPush spec (Android apps, D-Bus services on Linux).
* **Web Push subscription** (endpoint, `p256dh`, `auth`): any Web Push library of your server
  sends to it.
* **End-to-end encryption** (RFC 8291): the distributor and the server never read the content.
* **Server-driven notifications:** a push carrying an awesome payload is shown by the core;
  any other reaches your app as data.
* **App activation:** the distributor starts the app for a push, also when it is closed.

<br>

## 📦 The awesome_notifications family

Every package of the family, and where each one runs:

| Package | Push | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| [`awesome_notifications`](https://pub.dev/packages/awesome_notifications) (the core) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 |🧪 |
| [`awesome_notifications_schedules`](https://pub.dev/packages/awesome_notifications_schedules) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | ❌ |
| [`awesome_notifications_localizations`](https://pub.dev/packages/awesome_notifications_localizations) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm) | ✅ | ✅ | ✅ | ✅ | ❌ | ❌ | 🧪 |
| [`awesome_notifications_wns`](https://pub.dev/packages/awesome_notifications_wns) | ✅ | ❌ | ❌ | ❌ | 🧪 | ❌ | ❌ |
| `awesome_notifications_unifiedpush` (this package) | ✅ | 🧪 | ❌ | ❌ | ❌ | 🧪 | ❌ |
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

## 📲 Installation

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.10
  awesome_notifications_unifiedpush: ^1.0.0-dev.10
```

### What the user needs

A **distributor**. On Android, an app such as [ntfy](https://unifiedpush.org/users/distributors/ntfy/)
(from F-Droid or Google Play) or another
[distributor](https://unifiedpush.org/users/distributors/). On KDE Plasma, [KUnifiedPush](https://unifiedpush.org/users/distributors/kunifiedpush/)
(in *System Settings → Push Notifications*, configured with a server such as
[ntfy.sh](https://ntfy.sh) or the user's own). Other desktops can install it too; any
distributor that implements the [UnifiedPush D-Bus spec](https://unifiedpush.org/developers/spec/dbus/)
works.

### Android

Nothing to set up: the package declares its service, and the official
[UnifiedPush connector](https://unifiedpush.org/kdoc/connector/) (a dependency of the package)
finds the distributors, keeps the Web Push keys and decrypts the messages. The distributor
starts the app for each push, also when it is closed: a notification is shown with no Flutter
engine, and data waits for the app's next `initialize`.

### Linux: your app's id

The app is reached on the D-Bus by its **application id**: the `APPLICATION_ID` of
`linux/CMakeLists.txt` (for example `com.example.myapp`). Keep it stable: the distributor
knows your app by it.

### Linux: starting the app for a push

To receive pushes while the app is closed, the D-Bus must be able to start it: install a
service file named after the application id. Packages usually ship it:

```ini
# /usr/share/dbus-1/services/com.example.myapp.service
# (Flatpak: /app/share/dbus-1/services/)
[D-BUS Service]
Name=com.example.myapp
Exec=/usr/bin/myapp
```

For an app that isn't packaged, `AwesomeNotificationsUnifiedPush().enableAppActivation()`
writes it to the user's folder (`~/.local/share/dbus-1/services/`), pointing to the running
executable. The app then starts as usual, and the push waits until it initializes this
package.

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
the pushes. The Web Push keys are created once and kept by the app, readable only by it (the
connector's database on Android; the app's data folder, readable only by the user, on Linux).

### The payload

A push whose body is a JSON object with a `content` section is shown as a notification of
the core, with the same fields as `createNotification` (and the same payload
`awesome_notifications_fcm` takes, with its sections as objects or as JSON strings):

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

The core then shows it exactly as a local notification: channels, layouts, buttons, images,
the four events, and the add-ons (`localizations`, `chat`, …) when the payload carries their
sections. Anything else (another JSON object, plain text, or a payload with
`"isSilentData": true`) is the app's own data and reaches the data handler.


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

Push services deliver **at least once**: the same message may arrive twice. This package is
**idempotent**: a push already received creates no notification, emits no
`onNotificationCreated` / `onNotificationDisplayed` event again, and reaches the silent data
handler once.

Set an **`idempotencyKey`** at the top level of the payload: a text that identifies the event,
the same in every resend of it and different for every other event.

```json
{ "idempotencyKey": "order-1234-shipped", "content": { "id": 1234, "channelKey": "orders", "title": "Your order has shipped" } }
```

* **Without it:** on Linux, the message id the distributor gives is the key, when it gives one. It recognizes a message the distributor delivered twice; your own key also covers an event your server sends again as a new message. On Android the distributors give the app no message id: without your key, every push counts.
* **Memory:** the last 100 keys, kept across app restarts (Android: the package's shared preferences; Linux: its state file).
* **Encrypted:** the key is read after the message is decrypted, so it stays private between your server and the app.
* **Across services:** the keys are kept per push package: send each device's events through one service.
* **With the notification `id`:** a notification created with the `id` of one already on screen **replaces** it, so a repeated push can never pile up on screen; the `idempotencyKey` also keeps the events and the silent data from repeating. Give your pushes both.

<br>

## 🧩 With the other push packages

This package covers Android and Linux. To reach every platform, add the other push packages to the same app:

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
* **On Android, with `awesome_notifications_fcm`:** both can be active, each receiving its own
  service's pushes. Register in UnifiedPush only the devices that should use it (for example,
  those with a distributor and without Google Play services).
* **Not with UnifiedPush's `embedded-fcm-distributor`** library (an FCM fallback for
  UnifiedPush on Android): it declares its own Firebase messaging service, which conflicts with
  `awesome_notifications_fcm`.

<br>

## 📱 Platform support

| Feature | Android | Linux |
|---|:-:|:-:|
| Distributors, registration and endpoint | 🧪 | 🧪 |
| Displayed push (awesome payload) | 🧪 | 🧪 |
| Data push, app running | 🧪 | 🧪 |
| Displayed push while the app is closed | 🧪 (no Flutter engine) | 🧪 (D-Bus activation) |
| Data push while the app is closed | 🧪 (at the next `initialize`) | 🧪 (D-Bus activation) |

✅ supported · 🧪 preview (implemented, still being validated) · ❌ not available on this platform

- **Android:** a data push that arrives while the app is closed is kept (the last 100) and
  reaches `onMessage` when the app initializes this package again; no background isolate is
  started for it.
- **Linux:** the app is started by D-Bus activation as a regular launch (with its window).

<br>

## 🔧 How it works

| Layer | Role |
|---|---|
| Dart | The same API on both platforms. On Linux: the distributor's choice, the token (UUIDv4), the Web Push keys (P-256 and the auth secret), the decryption (RFC 8291 / 8188) and the routing of each push: a notification for the core, or data. |
| Android | The official [connector](https://unifiedpush.org/kdoc/connector/) (`org.unifiedpush.android:connector`): the distributors, the registration, the Web Push keys and the decryption. The package's `PushService` routes each push in every app state: a notification through the core's native engine, or data for Dart (kept while Dart isn't listening). |
| Linux | The connector of the UnifiedPush D-Bus spec (`DBUS_0.3.0`): the app owns its application id on the session bus and exports `org.unifiedpush.Connector2`; it calls the distributor's `org.unifiedpush.Distributor2`. The calls that arrive before Dart listens wait for it. |

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications): the notifications
  this package shows.
- [UnifiedPush](https://unifiedpush.org): the standard, distributors and servers.
