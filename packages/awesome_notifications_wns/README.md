# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/c1c75ac747f950c3c325e84f277f0880021a9cdc/assets/readme/icons/awesome_notifications_wns.png" width="40" height="40" align="top" alt=""> awesome_notifications_wns

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_wns%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_wns)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_wns)

Windows push notifications for [awesome_notifications](https://pub.dev/packages/awesome_notifications),
through the **Windows Push Notification Services (WNS)**. Each push is shown as a regular
awesome notification: same channels, layouts, buttons, images and events.

<br>

### **Key Features:**

* **The WNS channel** of your Azure app, and its renewals, in a handler.
* **Server-driven notifications** built from an awesome payload.
* **Raw data** for anything else, as text (and JSON).
* **Starts packaged apps** (MSIX) for a push, and delivers that push first.

<br>

## 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>

## 📲 Installation

```yaml
dependencies:
  awesome_notifications: ^1.0.0
  awesome_notifications_wns: ^1.0.0
```

### 1. Register your app in Microsoft Entra ID (Azure)

WNS for unpackaged desktop apps identifies the app by an Azure app registration:

1. In the [Azure portal](https://portal.azure.com), open **Microsoft Entra ID → App
   registrations → New registration**. Any name; supported account types: the
   **multitenant** option (*Accounts in any organizational directory*), which WNS requires.
   No redirect URI. The registration is free.
2. Copy its **Application (client) ID** (a GUID): the app gives it to `initialize`. Copy the
   **Directory (tenant) ID** too, for your server.
3. In **Certificates & secrets**, create a **client secret** and copy its **Value** (shown
   only once). Only your server uses it (with the client ID and the tenant ID) to get WNS
   access tokens. Never put it in the app.

An unpackaged app needs nothing else. A packaged app (MSIX) also maps its Package Family
Name to that Azure app, by email to Microsoft, as described in
[Microsoft's quickstart](https://learn.microsoft.com/windows/apps/windows-app-sdk/notifications/push-notifications/push-quickstart).

### 2. The Windows App Runtime

The build downloads the Windows App SDK 2.7 from nuget.org: nothing to add to your project
(`Microsoft.WindowsAppRuntime.Bootstrap.dll` ships next to the app). At run time, an
unpackaged app needs the **Windows App Runtime 2** on the machine: Windows offers to install
it the first time when it is missing. Ship its
[installer](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads) with your
app's installer to spare your users that step. Machines that only got the runtime through
Store apps may lack a part an unpackaged app needs (the
`Microsoft.WinAppRuntime.DDLM` package); Windows offers the installer then too.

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

`initialize` answers `false` where WNS isn't available (any other platform, or no Windows
App Runtime), so the same code runs everywhere. `requestChannel()` asks for the channel
again (Windows answers the current one while it is valid).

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
plain text, or a payload with `"isSilentData": true`) reaches `onRawData`. These pushes
report `createdSource` as `Local` for now.

### Sending a push from your server

1. Get an access token from Microsoft Entra ID with your app's client credentials:

```bash
curl -X POST "https://login.microsoftonline.com/<TENANT_ID>/oauth2/v2.0/token" \
  -d "grant_type=client_credentials" \
  -d "client_id=<APPLICATION_CLIENT_ID>" \
  -d "client_secret=<CLIENT_SECRET>" \
  -d "scope=https://wns.windows.com/.default"
```

2. Post the payload to the channel URI as a **raw** notification (`wns/raw`), so the
   notification is built by awesome_notifications:

```bash
curl -X POST "<CHANNEL_URI>" \
  -H "Authorization: Bearer <ACCESS_TOKEN>" \
  -H "Content-Type: application/octet-stream" \
  -H "X-WNS-Type: wns/raw" \
  --data '{"content":{"id":10,"channelKey":"push","title":"Hello from WNS"}}'
```

To try it, run the example with your Azure app id:
`flutter run -d windows --dart-define=WNS_AZURE_APP_ID=<GUID>`, then copy the channel URI it
shows.

<br>

## 🔁 Idempotency

The same push may arrive twice. Set an **`idempotencyKey`** at the top level of the payload
(the same in every resend of an event, different for every other event) and a repeated push
creates no notification, no events and no second data delivery:

```json
{ "idempotencyKey": "order-1234-shipped", "content": { "id": 1234, "channelKey": "orders", "title": "Your order has shipped" } }
```

* **Without it,** every push counts: WNS gives the app no message id.
* The last 100 keys are kept across restarts (a file in `%LOCALAPPDATA%\<your app>`).
* Also give the notification an `id`: a notification with the `id` of one on screen
  **replaces** it.

<br>

## 🧩 With the other push packages

Add [`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm) and
[`awesome_notifications_unifiedpush`](https://pub.dev/packages/awesome_notifications_unifiedpush)
to reach the other platforms; they don't interfere with each other. Send each device's events
through one service only: the idempotency keys are kept per package, so an event sent through
two services to one device is shown twice.

<br>

## 📱 Platform support

| Feature | Windows |
|---|:-:|
| Channel URI and its renewals | ✅ |
| Displayed push (awesome payload) | ✅ |
| Raw data, app running | ✅ |
| Push that starts the app | 🧪 packaged apps (MSIX) only |
| Push while the app is closed | 🧪 packaged apps (MSIX) only |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

- **Unpackaged apps** (a plain `flutter build windows`) receive pushes while they run. For
  Windows to start the app for a push, it needs package identity: package it as MSIX.
- WNS **badge and tile** notifications are not supported by the Windows App SDK's push for
  desktop apps; the toast built from the payload covers them.

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications): the notifications
  this package shows.
- [Push notifications in the Windows App SDK](https://learn.microsoft.com/windows/apps/windows-app-sdk/notifications/push-notifications/)
  (Microsoft).
