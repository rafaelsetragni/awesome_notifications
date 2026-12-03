# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/development/assets/readme/icons/awesome_notifications_unifiedpush.png" width="40" height="40" align="top" alt=""> awesome_notifications_unifiedpush

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_unifiedpush&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_unifiedpush)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_unifiedpush)

Linux push notifications for [awesome_notifications](https://pub.dev/packages/awesome_notifications),
through **[UnifiedPush](https://unifiedpush.org)**.

Linux has no push service of its own. UnifiedPush is an open standard where a
**distributor**, chosen and installed by the user (such as KUnifiedPush on KDE Plasma), keeps
the connection to a push server and wakes the apps for their messages. Your server sends
standard **Web Push** messages, encrypted for keys only this app holds; this package decrypts
them and **shows each push through the awesome_notifications engine**: same channels,
layouts, buttons, images and events as a local notification.

<br>

### **Key Features:**

* **No vendor account:** any UnifiedPush server (ntfy, NextPush, Gotify, Autopush) and any
  D-Bus distributor of the UnifiedPush spec.
* **Web Push subscription** (endpoint, `p256dh`, `auth`): any Web Push library of your server
  sends to it.
* **End-to-end encryption** (RFC 8291): the distributor and the server never read the content.
* **Server-driven notifications:** a push carrying an awesome payload is shown by the core;
  any other reaches your app as data.
* **App activation:** the distributor can start the app for a push.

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
| `awesome_notifications_unifiedpush` (this package) | ✅ | ⏳ | ❌ | ❌ | ❌ | 🧪 | ❌ |
| [`awesome_notifications_chat`](https://pub.dev/packages/awesome_notifications_chat) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_media`](https://pub.dev/packages/awesome_notifications_media) | ❌ | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_calls`](https://pub.dev/packages/awesome_notifications_calls) | 🔗 | ✅ | ✅ | 🧪 | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_live_activities`](https://pub.dev/packages/awesome_notifications_live_activities) | 🔗 | ✅ | ✅ | 🧪 | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_foreground_service`](https://pub.dev/packages/awesome_notifications_foreground_service) | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ |

✅ yes · ❌ no · 🔗 works with push · 🧪 preview (implemented, still being validated) · ⏳ planned

<br>

## 📲 Installation

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.10
  awesome_notifications_unifiedpush: ^1.0.0-dev.10
```

### What the user needs

A **distributor**. On KDE Plasma, [KUnifiedPush](https://unifiedpush.org/users/distributors/kunifiedpush/)
(in *System Settings → Push Notifications*, configured with a server such as
[ntfy.sh](https://ntfy.sh) or the user's own). Other desktops can install it too; any
distributor that implements the [UnifiedPush D-Bus spec](https://unifiedpush.org/developers/spec/dbus/)
works.

### Your app's id

The app is reached on the D-Bus by its **application id**: the `APPLICATION_ID` of
`linux/CMakeLists.txt` (for example `com.example.myapp`). Keep it stable: the distributor
knows your app by it.

### Starting the app for a push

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

`register` picks the distributor already chosen, the `UNIFIEDPUSH_DISTRIBUTOR` environment
variable, or the only one installed; with none, or several, it says so
(`UnifiedPushFailure.noDistributor` / `chooseDistributor`). `unregister()` stops the pushes.
The Web Push keys are created once and kept in the app's data folder, readable only by the
user.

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

The message must fit in 4096 bytes once encrypted. To try it, run the example
(`flutter run -d linux`), register with your distributor and copy the subscription it shows.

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

* **Without it:** the message id the distributor gives is the key, when it gives one. It recognizes a message the distributor delivered twice; your own key also covers an event your server sends again as a new message.
* **Memory:** the last 100 keys, kept across app restarts (the package's state file).
* **Encrypted:** the key is read after the message is decrypted, so it stays private between your server and the app.

The whole rule, shared by every push package, is in the core's
[Idempotency of Pushes](https://pub.dev/packages/awesome_notifications#-idempotency-of-pushes).

<br>

## 🧩 With the other push packages

This package covers Linux. To reach every platform, add the other push packages to the same
app: on each platform only one of them is active, the others answer "unavailable", they share
nothing, and they read the same payload and emit the same events. Your server keeps, for each
device, its service and address, and sends each event through that service only. The setup of
all of them in one app is in the core's
[Push Notifications on Every Platform](https://pub.dev/packages/awesome_notifications#-push-notifications-on-every-platform).

<br>

## 📱 Platform support

| Feature | Android | Linux |
|---|:-:|:-:|
| Distributors, registration and endpoint | ⏳ | 🧪 |
| Displayed push (awesome payload) | ⏳ | 🧪 |
| Data push, app running | ⏳ | 🧪 |
| Push while the app is closed (D-Bus activation) | ⏳ | 🧪 |

✅ yes · ❌ no · 🧪 preview (implemented, still being validated) · ⏳ planned

- **Android:** UnifiedPush also runs there (with distributors such as ntfy); support is
  planned. Until then, the calls answer "unavailable", as on every other platform.
- The app is started by D-Bus activation as a regular launch (with its window).

<br>

## 🔧 How it works

| Layer | Role |
|---|---|
| Dart | The distributor's choice, the token (UUIDv4), the Web Push keys (P-256 and the auth secret), the decryption (RFC 8291 / 8188) and the routing of each push: a notification for the core, or data. |
| Linux | The connector of the UnifiedPush D-Bus spec (`DBUS_0.3.0`): the app owns its application id on the session bus and exports `org.unifiedpush.Connector2`; it calls the distributor's `org.unifiedpush.Distributor2`. The calls that arrive before Dart listens wait for it. |

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications): the notifications
  this package shows.
- [UnifiedPush](https://unifiedpush.org): the standard, distributors and servers.
