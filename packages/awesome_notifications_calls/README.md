# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/icons/awesome_notifications_calls.png" width="40" height="40" align="top" alt=""> awesome_notifications_calls

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_calls&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_calls)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_calls)

Call notifications for [awesome_notifications](https://pub.dev/packages/awesome_notifications):
your app's calls on the system's own call screen, from one model.

**The package doesn't carry the call:** your audio / video stack (WebRTC, agora, livekit,
SIP, your own) connects it; this package shows the call and sends the user's answers back
to your app.

![An incoming call on the iOS lock screen, in the app and on Android](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/awesome-notifications-calls.jpg)

*An incoming call from the example app (center): CallKit over the iOS lock screen (left) and
the Android CallStyle notification over the app's ringing screen (right).*

<br>

### **Key Features:**

* **The native call screen:** Android CallStyle and iOS CallKit.
* **Calls that ring with the app killed**, by FCM on Android and VoIP push on iOS.
* **Headsets, cars and watches** answer and hang up.
* **A call window on macOS and Linux**, over the other windows, with a ringtone.
* **A ringing call notification on Windows and the Web.**
* **Ring timeout and missed calls** handled for you.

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
  - [🍎 Configuring iOS](#-configuring-ios)
  - [🖥 Configuring macOS](#-configuring-macos)
  - [🪟 Windows, 🐧 Linux and 🌐 Web](#-windows--linux-and--web)
- [📞 Showing a call](#-showing-a-call)
  - [The moments of a call](#the-moments-of-a-call)
  - [Receiving the answers](#receiving-the-answers)
  - [Ending a call](#ending-a-call)
  - [Missed calls](#missed-calls)
- [📨 Calls by push](#-calls-by-push)
- [🏗 Model reference](#-model-reference)
- [🩺 Troubleshooting](#-troubleshooting)

<br>
<br>

# 📱 Platform support

| Feature | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| System call UI | ✅ CallStyle | ✅ CallKit | ❌ | ❌ | ❌ | ❌ |
| Incoming call notification | ✅ | ✅ (`systemCallUI: false`) | ✅ call window (see [macOS](#-configuring-macos)) | ✅ `incomingCall` toast | ✅ call window (see [Linux](#-windows--linux-and--web)) | ✅ (no buttons, see [Web](#-windows--linux-and--web)) |
| Rings over the lock screen | ✅ full-screen intent | ✅ | ❌ | ❌ | ❌ | ❌ |
| Ongoing call with timer | ✅ | ✅ | ✅ call window | ❌ (Hang up only) | ✅ call window | ❌ |
| Mute / hold from the system | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ |
| Bluetooth / car / watch | ✅ Telecom | ✅ CallKit | ❌ | ❌ | ❌ | ❌ |
| Rings with the app killed | ✅ FCM | ✅ VoIP push | ❌ | ❌ | ❌ | ❌ |
| Outgoing calls | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Ring timeout + missed call | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

✅ supported · 🧪 preview (implemented, still being validated) · ❌ not available on this platform

`AwesomeNotificationsCalls().capabilities()` tells what the current platform can show.

<br>
<br>

# 🛠 Getting started

1. Add the core and this package to your `pubspec.yaml`:

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.10        # the core
  awesome_notifications_calls: ^1.0.0-dev.10  # this package (same version line as the core)
```

2. Get the packages:

```bash
flutter pub get
```

3. Create a channel for the calls. On Android it rings with the phone's ringtone:

```dart
NotificationChannel(
  channelKey: 'calls',
  channelName: 'Calls',
  channelDescription: 'Incoming and ongoing calls',
  importance: NotificationImportance.Max,
  defaultRingtoneType: DefaultRingtoneType.Ringtone,
)
```

<br>

## 🤖 Configuring Android

Declare in `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_PHONE_CALL" />
<uses-permission android:name="android.permission.MANAGE_OWN_CALLS" />
```

- **`USE_FULL_SCREEN_INTENT`** rings over the lock screen. From Android 14 the user can
  turn it off (it is granted only to calling and alarm apps): check it with
  `canUseFullScreenIntent()` and open the system page with `requestFullScreenIntent()`.
  Without it, the call is a heads-up notification.
- **`FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_PHONE_CALL`** keep the call alive while
  it lasts. Without them, Android 12+ shows an ongoing call as a regular notification
  with buttons.
- **`MANAGE_OWN_CALLS`** lets Bluetooth headsets, cars and watches answer and hang up,
  and the system route the audio. Android 14+ also needs it for the call's foreground
  service.
- The Telecom library adds `BLUETOOTH_CONNECT` and `MODIFY_AUDIO_SETTINGS` to your
  manifest. If you don't route the call's audio yourself, you can remove them:
  `<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" tools:node="remove" />`.

<br>

## 🍎 Configuring iOS

**1. Background modes.** In Xcode, **Runner** target → **Signing & Capabilities** →
**+ Capability** → **Background Modes**, check **Voice over IP** and **Audio, AirPlay,
and Picture in Picture**. Xcode adds to `ios/Runner/Info.plist`:

```xml
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
    <string>voip</string>
</array>
```

**2. Push Notifications** capability (for VoIP pushes), and **Time Sensitive
Notifications** if you use `systemCallUI: false`.

**3. Start the calls package at launch,** in `ios/Runner/AppDelegate.swift`. A VoIP push
can launch your app in the background, before Flutter registers its plugins, and iOS
terminates an app that doesn't report each VoIP push to CallKit at once:

```swift
import awesome_notifications_calls

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    AwesomeNotificationsCallsPlugin.registerAtLaunch()
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
```

**4. Start the call's audio only in `audioActivated`.** CallKit owns the audio session
of a call: configure it, and start your media, when the `audioActivated` command
arrives (see [Receiving the answers](#receiving-the-answers)).

> **China:** CallKit isn't allowed in apps on the China App Store. Send those builds'
> calls with `systemCallUI: false`: the call becomes a time-sensitive notification with
> Accept / Decline. VoIP pushes always go through CallKit, so use regular pushes there.

<br>

## 🖥 Configuring macOS

Nothing required. macOS has no CallKit for apps: while the app runs in the background, a
call shows in a window of its own, over the other windows and on every Space, as the
desktop calling apps do; in the foreground the window steps aside and the app shows the
call itself. It shows the name, the call's state, the avatar, Decline and Accept, then the
call's time and Hang up. A tap outside the buttons brings the app to the front, as a tap
on a notification does, and the call goes on. Accept brings it too for a video call (the
video is in the app); the other buttons leave the app where it is. No notification is posted for the call;
the missed call notification still is.

While it rings, the window plays the notification's `customSound` or the channel's
`soundSource` on a loop, else the iPhone's default ringtone; no sound when the
notification or its channel has `playSound: false`.

<br>

## 🪟 Windows, 🐧 Linux and 🌐 Web

Nothing to configure. The call exists only while the app (or page) runs.

- **Windows:** an `incomingCall` toast with Accept / Decline that stays on screen and
  rings in a loop until answered; then a quiet toast with Hang up.
- **Linux:** as on macOS, while the app is in the background, a window of its own at the
  top right of the screen, over the other windows and on every workspace; in the
  foreground the window steps aside and the app shows the call itself. It shows the
  name, the call's state, the avatar, Decline and Accept, then the call's time and Hang
  up. A tap outside the buttons, or Accept on a video call, brings the app to the front;
  the other buttons leave it where it is. No notification is posted for the call; the
  missed call notification still is. While it rings, the window plays the
  notification's `customSound` or the channel's `soundSource` (an asset or a file) on a
  loop, else the desktop's incoming call sound; none with `playSound: false`. On
  Wayland the window opens through XWayland, where its place is honored.
- **Web:** a notification that stays on screen (`requireInteraction`, Chrome and Edge),
  without buttons: a click brings your page to the front, and you answer from the page.

<br>
<br>

# 📞 Showing a call

A call is a regular `createNotification` with a `NotificationCall` in `extensions`:

```dart
await AwesomeNotifications().createNotification(
  content: NotificationContent(id: 300, channelKey: 'calls'),
  extensions: [
    NotificationCall(
      callId: 'c-2026-001',
      caller: const NotificationPerson(
        key: 'ana',
        name: 'Ana',
        avatar: 'https://example.com/ana.jpg',
      ),
      handle: 'tel:+5511999999999',
      video: false,
      state: CallState.incoming,
    ),
  ],
);
```

`NotificationPerson` is the core's model, the same one the chat package uses. A call
can't be scheduled: ring it when it happens (by push when the app may be closed).

<br>

## The moments of a call

Send the call again, with the **same notification id and `callId`**, on every change:

| State | What the system shows |
|---|---|
| `incoming` | Rings: the call screen / notification, over the lock screen where possible. Starts the ring timeout. |
| `outgoing` | A call the user started in the app, not answered yet ("Calling…"). |
| `ongoing` | In progress, with a timer from `startedAt`. |
| `held` | In progress, on hold. |
| `ended` | Over: the system call ends and its notification goes away. |
| `missed` | Not answered: the call ends and the [missed call notification](#missed-calls) is shown. |

```dart
// The other side answered your outgoing call:
await AwesomeNotifications().createNotification(
  content: NotificationContent(id: 300, channelKey: 'calls'),
  extensions: [
    NotificationCall(
      callId: 'c-2026-001',
      caller: ana,
      state: CallState.ongoing,
      startedAt: DateTime.now(),
    ),
  ],
);
```

<br>

## Receiving the answers

The system call reacts to each answer at once; then your app is told:

| Action | When | The system call is already… |
|---|---|---|
| `accept` | the user answered | ongoing: connect the call, then send it as `ongoing` with `startedAt` |
| `decline` | the user refused a ringing call | over |
| `hangUp` | the user ended the call | over |
| `mute` / `unmute` | from the system UI | toggled |
| `hold` / `unhold` | from the system UI | toggled |
| `timeout` | the ring timed out | over, missed |
| `audioActivated` / `audioDeactivated` | iOS: CallKit activated / deactivated the call's audio session | — |

Each call chooses where its answers go with `commandTarget`:

```dart
@pragma('vm:entry-point')
Future<void> onActionReceivedMethod(ReceivedAction action) async {
  final command = AwesomeNotificationsCalls.commandOf(action);
  if (command == null) return; // not a call answer
  switch (command.action) {
    case CallAction.accept:
      await myCallService.connect(command.callId);
    case CallAction.decline:
    case CallAction.hangUp:
      await myCallService.hangUp(command.callId);
    default:
      break;
  }
}
```

- **`CallCommandTarget.actionEvent`** (default): the core's action event, as above. It
  reaches your app also when it was killed (Android: in the background isolate; Answer
  opens the app).
- **`CallCommandTarget.stream`**: only while the app runs:

```dart
AwesomeNotificationsCalls().commands.listen((command) { /* ... */ });
```

- **`CallCommandTarget.both`**: both.

A tap on the call's notification (not on a button) is a regular action: read its call
with `AwesomeNotificationsCalls.callIdOf(action)`.

<br>

## Ending a call

```dart
await AwesomeNotificationsCalls().endCall('c-2026-001',
    reason: CallEndReason.remoteEnded);
```

| Reason | Use when | CallKit |
|---|---|---|
| `remoteEnded` | the other side hung up | `remoteEnded` |
| `declinedElsewhere` | declined on another of the user's devices | `declinedElsewhere` |
| `answeredElsewhere` | answered on another of the user's devices | `answeredElsewhere` |
| `unanswered` | the caller gave up before an answer (shows the missed call) | `unanswered` |
| `failed` | the call could not be connected | `failed` |

Cancelling or dismissing the call's notification with the core (`cancel`, `dismiss`,
`cancelAll`…) also ends the call. `activeCalls()` lists the calls the system shows now.

<br>

## Missed calls

When a ringing call times out (`ringTimeout`, 60 s by default), is sent as `missed`, or
is ended with `CallEndReason.unanswered`, the package shows a missed call notification
on the same channel: the caller's name (or `groupName`), "Missed call" and the caller's
avatar. Its id is the same on every platform, derived from the `callId`. Turn it off
with `missedNotification: false`. On Android, when exact alarms aren't allowed, a
timeout with the app closed may be late by a few minutes.

The words the package shows where the system has none of its own (desktop, Web, the
missed call, Android's extra buttons) are in `CallTexts`:

```dart
NotificationCall(
  // ...
  texts: const CallTexts(
    incoming: 'Chamada recebida',
    missed: 'Chamada perdida',
    accept: 'Atender',
    decline: 'Recusar',
    hangUp: 'Desligar',
  ),
)
```

<br>
<br>

# 📨 Calls by push

A call must ring with the app killed, so it comes by push.

### Android: FCM

With `awesome_notifications_fcm` installed, send a **data-only, high-priority** message
with `content` and `call` (the [model's keys](#-model-reference)) as JSON strings:

```json
{
  "message": {
    "token": "<the device's FCM token>",
    "android": { "priority": "high" },
    "data": {
      "content": "{\"id\": 300, \"channelKey\": \"calls\"}",
      "call": "{\"callId\": \"c-2026-001\", \"caller\": {\"key\": \"ana\", \"name\": \"Ana\", \"avatar\": \"https://example.com/ana.jpg\"}, \"handle\": \"tel:+5511999999999\", \"state\": \"incoming\", \"video\": false}"
    }
  }
}
```

No top-level `notification` block: the Firebase SDK would show it by itself, without the
call. Send `ended` the same way when the caller gives up.

### iOS: VoIP push (PushKit)

FCM can't send VoIP pushes: send them to APNs directly, to the token from
`AwesomeNotificationsCalls().voipToken()` (and `onVoipToken` when it changes):

```
apns-push-type: voip
apns-topic: <your bundle id>.voip
apns-priority: 10
apns-expiration: 0
```

```json
{
  "content": { "id": 300, "channelKey": "calls" },
  "call": {
    "callId": "c-2026-001",
    "caller": { "key": "ana", "name": "Ana", "uri": "tel:+5511999999999" },
    "state": "incoming",
    "video": false
  }
}
```

- The package reports **every** VoIP push to CallKit at once, as iOS requires: a push
  without a valid `call` still rings for an instant and ends as failed. Don't use VoIP
  pushes for anything but incoming calls.
- To stop a ringing call (the caller gave up, answered elsewhere), send a regular push
  or call `endCall` when your app hears it; a VoIP push with `ended` rings first.
- The APNs key needs the VoIP service enabled.
- The iOS simulator doesn't receive VoIP pushes and has no CallKit call screen: test on
  a device.

<br>
<br>

# 🏗 Model reference

**`NotificationCall`**

| Field | Type | Required | Notes |
|---|---|:-:|---|
| `callId` | `String` | yes | One system call per id. Use a new id for each call. |
| `caller` | `NotificationPerson` | yes | Name and avatar shown while ringing. |
| `state` | `CallState` | yes | See [the moments of a call](#the-moments-of-a-call). |
| `handle` | `String` | no | `tel:`, `mailto:` or your own id: the CallKit handle and the Telecom address. The caller's key when absent. |
| `video` | `bool` | no (`false`) | Video call UI and icons. |
| `groupName` | `String` | no | A group call's name, shown instead of the caller's. |
| `startedAt` | `DateTime` | no | The ongoing call's timer. |
| `ringTimeout` | `Duration` | no (60 s) | Then the call is missed. |
| `missedNotification` | `bool` | no (`true`) | Show the missed call notification. |
| `controls` | `Set<CallControl>` | no (all) | `accept`, `decline`, `hangUp`, `mute`, `hold`. An incoming call needs `accept` or `decline`. |
| `commandTarget` | `CallCommandTarget` | no (`actionEvent`) | See [Receiving the answers](#receiving-the-answers). |
| `systemCallUI` | `bool` | no (`true`) | iOS: `false` shows a notification instead of CallKit (China). |
| `texts` | `CallTexts` | no (English) | The words shown where the system has none. |

**`AwesomeNotificationsCalls`**

| Method | What it does |
|---|---|
| `commandOf(ReceivedAction)` | The call answer in an action event, or null. |
| `callIdOf(ReceivedNotification)` | The call of a notification or action, or null. |
| `commands` | The answers of `stream` calls, while the app runs. |
| `endCall(callId, {reason})` | Ends the call everywhere. |
| `activeCalls()` | The calls the system shows now. |
| `voipToken()` / `onVoipToken` | iOS PushKit token (null elsewhere). |
| `canUseFullScreenIntent()` / `requestFullScreenIntent()` | Android 14+ full-screen permission (true elsewhere). |
| `capabilities()`, `isPlatformSupported` | What this platform can show. |

**Errors** (`INVALID_ARGUMENTS`):

| Code | When |
|---|---|
| `arguments.invalid.notificationCall` | the call is invalid (the message says why) |
| `arguments.invalid.notificationCall.schedule` | a call with a schedule: calls ring now, they can't be scheduled |

<br>
<br>

# 🩺 Troubleshooting

**The call doesn't ring over the lock screen (Android 14+).** The user (or the system)
turned off full-screen notifications for your app: check `canUseFullScreenIntent()` and
call `requestFullScreenIntent()`.

**The ongoing call is a plain notification (Android 12+).** The call's foreground service
couldn't start: declare `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_PHONE_CALL` and
`MANAGE_OWN_CALLS`.

**The app is terminated when a VoIP push arrives (iOS).** Call
`AwesomeNotificationsCallsPlugin.registerAtLaunch()` in the AppDelegate (step 3 of
[Configuring iOS](#-configuring-ios)).

**No sound or no audio in the call (iOS).** Start your audio in `audioActivated`, not
on `accept`: CallKit activates the session after the answer.
