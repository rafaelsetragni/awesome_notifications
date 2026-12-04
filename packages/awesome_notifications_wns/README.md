# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/c1c75ac747f950c3c325e84f277f0880021a9cdc/assets/readme/icons/awesome_notifications_wns.png" width="40" height="40" align="top" alt=""> awesome_notifications_wns

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_wns&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_wns)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_wns)

Windows push notifications for [awesome_notifications](https://pub.dev/packages/awesome_notifications),
through the **Windows Push Notification Services (WNS)**.

WNS is Windows's own push service: your server posts to the app's channel, and Windows
delivers it. This package gets the channel through the Windows App SDK (which works for
unpackaged apps, as Flutter's are), and **shows each push through the awesome_notifications
engine**: same channels, layouts, buttons, images and events as a local notification.

<br>

### **Key Features:**

* **The WNS channel** of your Azure app, and its renewals, in a handler.
* **Server-driven notifications:** a push carrying an awesome payload is shown by the core.
* **Raw data:** any other push reaches your app as text (and JSON, when it is).
* **Packaged apps** (MSIX) are started by Windows for a push; the push that started the app
  is delivered first.

<br>

## 📦 The awesome_notifications family

Every package of the family, and where each one runs:

| Package | Push | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| [`awesome_notifications`](https://pub.dev/packages/awesome_notifications) (the core) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 |🧪 |
| [`awesome_notifications_schedules`](https://pub.dev/packages/awesome_notifications_schedules) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | ❌ |
| [`awesome_notifications_localizations`](https://pub.dev/packages/awesome_notifications_localizations) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm) | ✅ | ✅ | ✅ | ✅ | ❌ | ❌ | 🧪 |
| `awesome_notifications_wns` (this package) | ✅ | ❌ | ❌ | ❌ | 🧪 | ❌ | ❌ |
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

## 📲 Installation

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.10
  awesome_notifications_wns: ^1.0.0-dev.10
```

### 1. Register your app in Microsoft Entra ID (Azure)

WNS for unpackaged desktop apps identifies the app by an Azure app registration:

1. In the [Azure portal](https://portal.azure.com), open **Microsoft Entra ID → App
   registrations → New registration**. Any name; supported account types: *Accounts in this
   organizational directory only*.
2. Copy its **Application (client) ID** (a GUID): the app gives it to `initialize`.
3. In **Certificates & secrets**, create a **client secret**. Only your server uses it (with
   the client ID and your tenant ID) to get WNS access tokens. Never put it in the app.

A packaged app (MSIX) also maps its Package Family Name to that Azure app, as described in
[Microsoft's quickstart](https://learn.microsoft.com/windows/apps/windows-app-sdk/notifications/push-notifications/push-quickstart).

### 2. The Windows App Runtime

The package is built with the Windows App SDK 2.7 (downloaded from nuget.org by the build,
nothing to add to your project). At run time, an unpackaged app needs the **Windows App
Runtime 2** on the machine: Windows offers to install it the first time when it is missing.
Ship its [installer](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads) with
your app's installer to spare your users that step.

<br>

## 🚀 Usage

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_wns/awesome_notifications_wns.dart';

@pragma('vm:entry-point')
Future<void> onChannel(WnsChannel channel) async {
  // Send channel.uri to your server; renew it before channel.expiration.
}

@pragma('vm:entry-point')
Future<void> onRawData(WnsRawData data) async {
  print('Data push: ${data.payload}');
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

  await AwesomeNotificationsWns().initialize(
    azureAppId: '00000000-0000-0000-0000-000000000000', // your Application (client) ID
    onChannel: onChannel,
    onRawData: onRawData,
  );
  runApp(const MyApp());
}
```

`initialize` answers `false` where WNS isn't available (not Windows, or no Windows App
Runtime); `requestChannel()` asks for the channel again (Windows answers the current one
while it is valid).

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

1. Get an access token from Microsoft Entra ID with your app's client credentials:

```bash
curl -X POST "https://login.microsoftonline.com/<TENANT_ID>/oauth2/v2.0/token" \
  -d "grant_type=client_credentials" \
  -d "client_id=<APPLICATION_CLIENT_ID>" \
  -d "client_secret=<CLIENT_SECRET>" \
  -d "scope=https://wns.windows.com/.default"
```

2. Post the payload to the channel URI as a **raw** notification:

```bash
curl -X POST "<CHANNEL_URI>" \
  -H "Authorization: Bearer <ACCESS_TOKEN>" \
  -H "Content-Type: application/octet-stream" \
  -H "X-WNS-Type: wns/raw" \
  --data '{"content":{"id":10,"channelKey":"push","title":"Hello from WNS"}}'
```

The app must post raw notifications (`wns/raw`): the core then builds the toast, with every
feature of awesome_notifications. To try it, run the example with your Azure app id:
`flutter run -d windows --dart-define=WNS_AZURE_APP_ID=<GUID>`, then copy the channel URI it
shows.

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

* **Without it:** every push counts: WNS gives the app no message id.
* **Memory:** the last 100 keys, kept across app restarts (a file in `%LOCALAPPDATA%\<your app>`).
* **Across services:** the keys are kept per push package: send each device's events through one service.
* **With the notification `id`:** a notification created with the `id` of one already on screen **replaces** it, so a repeated push can never pile up on screen; the `idempotencyKey` also keeps the events and the silent data from repeating. Give your pushes both.

<br>

## 🧩 With the other push packages

This package covers Windows. To reach every platform, add the other push packages to the same app:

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

<br>

## 📱 Platform support

| Feature | Windows |
|---|:-:|
| Channel URI and its renewals | 🧪 |
| Displayed push (awesome payload) | 🧪 |
| Raw data, app running | 🧪 |
| Push that starts the app | 🧪 packaged apps (MSIX) only |
| Push while the app is closed | 🧪 packaged apps (MSIX) only |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

- **Unpackaged apps** (a plain `flutter build windows`) receive pushes while they run. For
  Windows to start the app for a push, it needs package identity: package it as MSIX.
- WNS **badge and tile** notifications are not supported by the Windows App SDK's push for
  desktop apps; the toast the core builds from the payload covers them.
- On every other platform the calls are safe: `initialize` answers `false`, the channel is
  `null`.

<br>

## 🔧 How it works

| Layer | Role |
|---|---|
| Dart | The channel handler, and the routing of each push: a notification for the core, or raw data. |
| Windows | The Windows App SDK's `PushNotificationManager`: the bootstrapper loads the Windows App Runtime (unpackaged apps), the channel is created for the Azure app id, and each push (or the one that started a packaged app) is handed to Dart, kept until Dart listens. |

The build downloads `Microsoft.WindowsAppSDK.Foundation` and `Microsoft.Windows.CppWinRT`
from nuget.org and generates the C++/WinRT projection once per build folder;
`Microsoft.WindowsAppRuntime.Bootstrap.dll` ships next to the app.

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications): the notifications
  this package shows.
- [Push notifications in the Windows App SDK](https://learn.microsoft.com/windows/apps/windows-app-sdk/notifications/push-notifications/)
  (Microsoft).
