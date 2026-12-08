# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/icons/awesome_notifications_chat.png" width="40" height="40" align="top" alt=""> awesome_notifications_chat

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_chat%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_chat)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_chat)

Chat notifications for [awesome_notifications](https://pub.dev/packages/awesome_notifications):
show messages the way messaging apps do, with the sender's photo and name, the group's
name, the conversation's history and a reply typed right in the notification.

![Ana's message on the iOS lock screen, in the app and as Android conversations](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/awesome-notifications-chat.jpg)

*The example app (center), Ana's message as an iOS communication notification (left) and as
Android conversations, direct and in a group, with an inline reply (right).*

<br>

### **Key Features:**

* **Android conversations**, in the Conversations section of Android 11+.
* **iOS / macOS communication notifications**, with the sender's photo instead of the app icon.
* **Reply from the notification.**
* **One-to-one and group conversations.**
* **Messages by push** with `awesome_notifications_fcm`.
* **One Person model** for every platform.

<br>
<br>

# 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>
<br>

# 📙 Table of Contents

- [📦 The awesome_notifications family](#-the-awesome_notifications-family)
- [📱 Platform support](#-platform-support)
- [🛠 Getting started](#-getting-started)
  - [🤖 Configuring Android](#-configuring-android)
  - [🍎 Configuring iOS (required)](#-configuring-ios-required)
  - [🖥 Configuring macOS (required)](#-configuring-macos-required)
- [📨 Sending chat messages](#-sending-chat-messages)
  - [People](#people)
  - [A one-to-one conversation](#a-one-to-one-conversation)
  - [A group conversation](#a-group-conversation)
  - [Replying from the notification](#replying-from-the-notification)
  - [Marking a conversation as read](#marking-a-conversation-as-read)
  - [Sending messages by push](#sending-messages-by-push)
- [🏗 Model reference](#-model-reference)
- [🔁 Migrating from the 0.12.1 Messaging layouts](#-migrating-from-the-0121-messaging-layouts)
- [🩺 Troubleshooting](#-troubleshooting)

<br>
<br>

# 📱 Platform support

| Feature | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Sender name and text | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Sender avatar | ✅ (Android 9+) | ✅ | ✅ | ✅ | ✅ | ✅ |
| System conversation | ✅ Conversations section (Android 11+) | ✅ communication notification | ✅ communication notification | ❌ | ❌ | ❌ |
| History in one notification | ✅ (last 25 messages) | ❌ (one notification per message, grouped by conversation) | ❌ (grouped by conversation) | ✅ (while the app runs) | ✅ (while the app runs) | ✅ (while the page is open) |
| Group name | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Group picture | ✅ (conversation shortcut icon) | ✅ | ✅ | ✅ (with your own messages) | ✅ (with your own messages) | ✅ (with your own messages) |
| Reply from the notification | ✅ | ✅ | ✅ | ✅ | 🧪 (servers with inline reply, such as KDE Plasma) | ❌ |
| Messages by push (`awesome_notifications_fcm`) | ✅ | ✅ (Notification Service Extension) | ✅ while the app runs; plain text when closed | ❌ | ❌ | 🧪 with a page of the app visible; plain text otherwise |
| Bubbles | ⏳ | ❌ | ❌ | ❌ | ❌ | ❌ |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

- **iOS and macOS: communication notifications are mandatory.** There is no fallback to
  a plain notification: without the [iOS](#-configuring-ios-required) /
  [macOS](#-configuring-macos-required) setup, creating the message fails with an error.
- **Minimum versions:** iOS 15, macOS 12, and the core's Android minimum (API 24).
- **Windows, Linux and the Web** have no conversations of their own: the conversation
  shows in a regular notification (title: the group's or the other person's name; body:
  the messages; large icon: the other person's round avatar, or in a group the sender's,
  or the group picture with your own messages). Your own `title`, `body`, `largeIcon` and
  `payload` keys win. The history lives in memory: it starts again when the app
  restarts (Web: when the page reloads) and when the notification is dismissed or opened.
- `AwesomeNotificationsChat().capabilities()` tells what the current platform can do.

<br>
<br>

# 🛠 Getting started

1. Add the core and this package to your `pubspec.yaml`:

```yaml
dependencies:
  awesome_notifications: ^1.0.0       # the core
  awesome_notifications_chat: ^1.0.0  # this package (same version line as the core)
  awesome_notifications_fcm: ^1.0.0   # only to receive messages by push
```

2. Get the packages:

```bash
flutter pub get
```

3. Configure each platform you ship, as described below.

> With this package installed, every `NotificationLayout.Messaging` and
> `NotificationLayout.MessagingGroup` notification **must** carry a
> `NotificationConversation` (see [Migrating from the 0.12.1 Messaging
> layouts](#-migrating-from-the-0121-messaging-layouts)).

<br>

## 🤖 Configuring Android

Nothing to add beyond the core's setup. Recommended: a dedicated channel with
`NotificationImportance.High`, so messages pop up on screen:

```dart
NotificationChannel(
  channelKey: 'chat',
  channelName: 'Chat',
  channelDescription: 'Chat messages',
  importance: NotificationImportance.High,
)
```

Each conversation publishes a long-lived **conversation shortcut** (its id is the
conversation id), which puts the notification in the Conversations section. Turn it off
for a conversation with `shortcut: false` (the notification stays a `MessagingStyle`,
outside that section).

<br>

## 🍎 Configuring iOS (required)

Do these steps once per app:

**1. Raise the iOS deployment target to 15.0.**

In Xcode, select the **Runner** project, then the **Runner** target, **General** tab,
**Minimum Deployments** → **iOS 15.0**. If your project uses CocoaPods, set it in
`ios/Podfile` too:

```ruby
platform :ios, '15.0'
```

**2. Add the Communication Notifications capability.**

1. Open `ios/Runner.xcworkspace` in Xcode.
2. Select the **Runner** target, then the **Signing & Capabilities** tab.
3. Make sure **Automatically manage signing** is on and your **Team** is selected.
4. Click **+ Capability** and add **Communication Notifications**.

Xcode creates (or updates) `ios/Runner/Runner.entitlements` with:

```xml
<key>com.apple.developer.usernotifications.communication</key>
<true/>
```

With automatic signing, Xcode also enables the capability on your App ID. If you sign
manually, enable **Communication Notifications** on the App ID (Certificates,
Identifiers & Profiles → Identifiers → your app) and download a new provisioning profile.

**3. Declare the `INSendMessageIntent` activity type.**

Add to `ios/Runner/Info.plist`, inside the top-level `<dict>` (if the key already
exists, just add the string to its array):

```xml
<key>NSUserActivityTypes</key>
<array>
    <string>INSendMessageIntent</string>
</array>
```

**4. (Push only)** Register the chat add-on in the Notification Service Extension of
[`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm): see
*Add-ons in the extension* in its README.

<br>

## 🖥 Configuring macOS (required)

**1. Raise the macOS deployment target to 12.0** (Runner target, **General** →
**Minimum Deployments**, and `platform :osx, '12.0'` in `macos/Podfile` if you use
CocoaPods).

**2. Add the capability and the network entitlement.** In Xcode, open
`macos/Runner.xcworkspace`, select the **Runner** target, **Signing & Capabilities**,
choose your **Team** (macOS needs a development certificate for this capability, not
"Sign to Run Locally"), then **+ Capability** → **Communication Notifications**. Add the
same keys to **both** `macos/Runner/DebugProfile.entitlements` and
`macos/Runner/Release.entitlements`:

```xml
<!-- Communication notifications -->
<key>com.apple.developer.usernotifications.communication</key>
<true/>
<!-- Download avatars from the network (the app is sandboxed) -->
<key>com.apple.security.network.client</key>
<true/>
```

**3. Declare the `INSendMessageIntent` activity type** in `macos/Runner/Info.plist`,
exactly as on iOS.

**4. (Push only)** Set up push on macOS as
[`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm)
describes. While the app runs, a chat push shows as a communication notification; with
the app closed, it shows its alert as plain text.

<br>
<br>

# 📨 Sending chat messages

A chat message is a regular `createNotification` with the `Messaging` (one-to-one) or
`MessagingGroup` (group) layout and a `NotificationConversation` in `extensions`. Use
**the same notification id** for every message of a conversation: on Android the new
message joins the history of the notification already on screen. The content's `title`
and `body` can stay empty: the package fills them with the sender (or group) name and
the message text.

<br>

## People

```dart
const me = NotificationPerson(key: 'u-1', name: 'Rafael');

const ana = NotificationPerson(
  key: 'u-2',                                // a stable, unique id (an account id)
  name: 'Ana',
  avatar: 'https://example.com/ana.jpg',     // asset://, file://, https:// or resource://
  uri: 'tel:+5511999999999',                 // optional: tel:, mailto: or a contact URI
  isImportant: true,                         // Android: someone the user talks to often
);
```

`me` is the user of the device. Every person of a conversation needs a unique `key`.

<br>

## A one-to-one conversation

```dart
await AwesomeNotifications().createNotification(
  content: NotificationContent(
    id: 1,                                   // one id per conversation
    channelKey: 'chat',
    notificationLayout: NotificationLayout.Messaging,
  ),
  extensions: [
    NotificationConversation(
      id: 'conversation-ana',                // a stable conversation id
      me: me,
      participants: const [ana],
      message: const NotificationMessage(sender: ana, text: 'Are you coming?'),
    ),
  ],
);
```

<br>

## A group conversation

```dart
await AwesomeNotifications().createNotification(
  content: NotificationContent(
    id: 2,
    channelKey: 'chat',
    notificationLayout: NotificationLayout.MessagingGroup,
  ),
  extensions: [
    NotificationConversation(
      id: 'family',
      title: 'Family',                       // required for MessagingGroup
      image: 'https://example.com/family.jpg',
      me: me,
      participants: const [ana, bia],        // required for MessagingGroup
      message: const NotificationMessage(sender: bia, text: 'Dinner at 8?'),
    ),
  ],
);
```

On iOS and macOS the group's picture shows (with the sender's name) only when
`participants` has two or more people; with a single other person, the message reads as
one-to-one and shows the sender's photo.

<br>

## Replying from the notification

Add a button with `requireInputText: true`. A `SilentAction` keeps the app in the
background while it handles the reply:

```dart
actionButtons: [
  NotificationActionButton(
    key: 'REPLY',
    label: 'Reply',
    requireInputText: true,
    actionType: ActionType.SilentAction,
  ),
],
```

In your action listener, send the message, then add it to the conversation:

```dart
@pragma('vm:entry-point')
static Future<void> onActionReceivedMethod(ReceivedAction action) async {
  final conversationId = AwesomeNotificationsChat.conversationIdOf(action);
  if (action.buttonKeyPressed == 'REPLY' && conversationId != null) {
    final text = action.buttonKeyInput;
    await myChatServer.send(conversationId, text);          // your app's logic
    await AwesomeNotificationsChat().addReply(
      conversationId,
      NotificationMessage(sender: me, text: text),
    );
  }
}
```

- **Android:** `addReply` adds the reply to the conversation and stops the "sending"
  indicator; without it, that indicator stays.
- **iOS and macOS:** `addReply` does nothing (the system never shows the user's own
  messages).
- **Windows and Linux:** the notification leaves the screen with the reply, which shows
  with the conversation's next message.
- **Web:** no reply box; the browser's notification can't take typed text.

`conversationIdOf` reads the `conversationId` the package adds to the notification's
`payload` (unless you set that key yourself).

<br>

## Marking a conversation as read

```dart
await AwesomeNotificationsChat().markAsRead('family');         // removes its notifications
await AwesomeNotificationsChat().removeConversation('family'); // also forgets the conversation
final onScreen = await AwesomeNotificationsChat().listActiveConversations();
```

Use `removeConversation` when the conversation is gone for good (leaving a group,
deleting a chat): it also removes the Android conversation shortcut and the iOS donated
interactions.

<br>

## Sending messages by push

With `awesome_notifications_fcm`, a push carries the same conversation as JSON strings in
the FCM `data` block: `content` (the notification, with the `Messaging` or
`MessagingGroup` layout) and `conversation` (the `NotificationConversation`, with the
[model's keys](#-model-reference)). Android builds it even with the app killed; iOS and
macOS need step 4 of their setup.

An FCM v1 message to a group:

```json
{
  "message": {
    "token": "<the device's FCM token>",
    "data": {
      "content": "{\"id\": 21, \"channelKey\": \"chat\", \"notificationLayout\": \"MessagingGroup\"}",
      "conversation": "{\"id\": \"family\", \"title\": \"Family\", \"image\": \"https://example.com/family.jpg\", \"me\": {\"key\": \"me\", \"name\": \"Me\"}, \"participants\": [{\"key\": \"ana\", \"name\": \"Ana\", \"avatar\": \"https://example.com/ana.jpg\"}, {\"key\": \"bot\", \"name\": \"Awesome Bot\"}], \"message\": {\"sender\": {\"key\": \"ana\", \"name\": \"Ana\", \"avatar\": \"https://example.com/ana.jpg\"}, \"text\": \"On my way\"}}"
    },
    "apns": {
      "payload": {
        "aps": {
          "alert": { "title": "Family", "body": "On my way" },
          "mutable-content": 1,
          "sound": "default"
        }
      }
    }
  }
}
```

- **No top-level `notification` block:** on Android the Firebase SDK would show it by
  itself, without the conversation.
- **iOS needs `aps.alert` and `"mutable-content": 1`:** iOS runs the extension only for
  a push with an alert, and shows that alert as it is when the extension can't run.
- **Put only the message text in the alert's `body`** (not "Ana: On my way"): a body
  already in the content wins over the message text, and iOS already shows the sender
  and the group's name. For the alert's `title`, use the group's name (or the sender's,
  one-to-one): iOS replaces it with the sender, and shows it as it is when the extension
  can't run.

<br>
<br>

# 🏗 Model reference

**`NotificationPerson`**

| Field | Type | Required | Android (`Person`) | iOS / macOS (`INPerson`) |
|---|---|:-:|---|---|
| `key` | String | yes | key | handle (when no `uri`) and custom identifier |
| `name` | String | yes | name | display name |
| `avatar` | String (media source) | no | icon, cropped round | image |
| `uri` | String (`tel:`, `mailto:`, contact) | no | uri | phone or e-mail handle |
| `isBot` | bool | no | bot | — |
| `isImportant` | bool | no | important | — |

**`NotificationMessage`**

| Field | Type | Required | Notes |
|---|---|:-:|---|
| `sender` | `NotificationPerson` | yes | `me` for a message the user sent |
| `text` | String | yes | plain text |
| `timestamp` | DateTime | no | now when absent |
| `image` | String (media source) | no | iOS: attached to the notification |

**`NotificationConversation`**

| Field | Type | Required | Notes |
|---|---|:-:|---|
| `id` | String | yes | Android shortcut id; iOS conversation identifier and thread |
| `me` | `NotificationPerson` | yes | the user of the device |
| `message` | `NotificationMessage` | yes | the new message |
| `title` | String | `MessagingGroup` | the group's name |
| `participants` | `List<NotificationPerson>` | `MessagingGroup` | the other people |
| `image` | String (media source) | no | the group's picture; iOS and macOS show it when the group has two or more other members |
| `history` | `ConversationHistory` | no (`append`) | Android: `append` to the notification on screen or `replace` it |
| `shortcut` | bool | no (`true`) | Android: publish the conversation shortcut |

Invalid models throw an `AwesomeNotificationsException` in Dart, before anything reaches
the platform; messages that don't come from Dart fail with `INVALID_ARGUMENTS`.

<br>
<br>

# 🔁 Migrating from the 0.12.1 Messaging layouts

In 0.12.1 the `Messaging` and `MessagingGroup` layouts were built from the content fields.
Without this package they still are. With it, they require a `NotificationConversation`,
and one without it fails with `INVALID_ARGUMENTS`, so update every place that creates
those layouts:

| 0.12.1 content field | With this package |
|---|---|
| `title` (sender name) | `message.sender.name` |
| `body` (message) | `message.text` |
| `largeIcon` (sender avatar) | `message.sender.avatar` |
| `summary` (group name) | `title` of the conversation |
| `groupKey` (the conversation) | `id` of the conversation |

<br>
<br>

# 🩺 Troubleshooting

**`INSUFFICIENT_PERMISSIONS` / `insufficientPermissions.communicationNotifications` (iOS,
macOS)**

```
PlatformException(INSUFFICIENT_PERMISSIONS,
  Communication notifications are not set up: add the Communication Notifications
  capability and INSendMessageIntent to NSUserActivityTypes (see the package README),
  insufficientPermissions.communicationNotifications)
```

The setup is incomplete: check the `NSUserActivityTypes` entry in `Info.plist` and, on
macOS, the entitlement in both entitlements files.

**iOS shows the app icon instead of the sender's photo**
The Communication Notifications capability is missing or not in the provisioning profile.
iOS can't detect it at runtime, so no error is raised. Add it in **Signing &
Capabilities** and rebuild.

**macOS build error: "Provisioning profile ... doesn't include the Communication
Notifications capability" or "No Accounts"**
Sign in to your Apple account in **Xcode › Settings › Accounts**, select your Team in
**Signing & Capabilities** and build again (from the command line, add
`-allowProvisioningUpdates` to `xcodebuild`).

**`INVALID_ARGUMENTS` / `arguments.invalid.notificationConversation`**
A `Messaging` or `MessagingGroup` notification has no conversation, a conversation was
sent with another layout, a group misses its `title` or `participants`, or a person key
is repeated.

**Android: the notification is not in the Conversations section**
It needs Android 11+ and the conversation shortcut (`shortcut: true`, the default). Some
launchers limit the number of shortcuts; when publishing fails the message is still shown,
outside that section.

**Android keeps showing a spinner after a reply**
Call `addReply` after handling the typed text.

**iOS: a push shows the alert's text as it is, not as a communication notification**
See *Troubleshooting the extension* in the README of
[`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm).

<br>

See the `example/` app for a runnable, single-file demo.
