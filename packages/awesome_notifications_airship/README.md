# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/c1c75ac747f950c3c325e84f277f0880021a9cdc/assets/readme/icons/awesome_notifications.png" width="40" height="40" align="top" alt=""> awesome_notifications_airship

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_airship%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_airship)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_airship)

[Airship](https://www.airship.com) pushes, built and shown by
[awesome_notifications](https://pub.dev/packages/awesome_notifications).

Keep the official [`airship_flutter`](https://pub.dev/packages/airship_flutter) plugin for
everything Airship offers (take off, channel, named user, tags, in-app automation, Message
Center, preference centers). This package only changes how Airship's pushes are shown: with
the core's channels, layouts, buttons and events, also while the app is terminated.

<br>

### **Key Features:**

* **One notification engine** for Airship's pushes and your local notifications.
* **Both plugins keep their events**, actions, deep links and analytics. Nothing to call.
* **Airship's payload as it is:** alert, styles, icon, color, sound, buttons and media.
* **Awesome payload on top**, when you need more.
* **Every app state**, including terminated.

<br>

## 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>

## 📲 Installation

```yaml
dependencies:
  awesome_notifications: ^1.0.0
  awesome_notifications_airship: ^1.0.0-dev.12
  airship_flutter: ^13.0.0
```

Requirements (those of `airship_flutter` 13): Android `minSdk` 26,
iOS 16 and **Swift Package Manager** on iOS (`airship_flutter` 13 and the Airship SDK 21
dropped CocoaPods, so this package has no podspec either). `airship_flutter` 13 still applies
the Kotlin Gradle Plugin, so keep `android.builtInKotlin=false` in `android/gradle.properties`
(the value Flutter writes there).

<br>

## 🚀 Getting started

Set up `airship_flutter` as its documentation says, and initialize the core with the
channels your pushes use. Nothing else is needed in Dart:

```dart
await AwesomeNotifications().initialize(null, [
  NotificationChannel(
    channelKey: 'airship',
    channelName: 'Airship pushes',
    channelDescription: 'Messages from our campaigns',
    importance: NotificationImportance.High,
  ),
]);
await AwesomeNotifications().setListeners(
  onActionReceivedMethod: onActionReceived, // also for Airship's pushes
);

Airship.takeOff(AirshipConfig(
  defaultEnvironment: ConfigEnvironment(appKey: '…', appSecret: '…'),
));
Airship.push.setUserNotificationsEnabled(true);
```

Tell an Airship push from a local notification by its payload:

```dart
if (AwesomeNotificationsAirship.isAirshipNotification(action)) { … }
```

`await AwesomeNotificationsAirship().isActive()` answers whether the bridge is installed.

<br>

## 🤖 Android setup

Nothing to do: the package declares an Airship plugin extender
(`com.urbanairship.plugin.extender`) in its manifest.

* **The channel:** a push is shown in its Airship channel
  (`notification_channel` in Airship's Android overrides) when the core has a channel with
  that key, else in the first channel created through the core.
* **Your own extender:** an app that declares its own `com.urbanairship.plugin.extender`
  replaces this one in the manifest (`tools:replace="android:value"`) and calls
  `AwesomeAirship.install(context)` in its `onAirshipReady`.

<br>

## 🍎 iOS setup

### The Notification Service Extension (required)

On iOS, every push reaches the plugin through a **Notification Service
Extension**, a small second target of your app that iOS runs for each push before
showing it. Without it, iOS shows pushes by itself: no images, buttons or channel
settings, and none of the notification events (created, displayed, action,
dismissed) with your payload. Xcode can't let a plugin add a target, so you add it
once. Airship's iOS SDK ships only through Swift Package Manager, so these steps use it.

1. Turn on Swift Package Manager and let Flutter write the iOS project:
   ```bash
   flutter config --enable-swift-package-manager
   flutter build ios --config-only
   ```
2. Open `ios/Runner.xcworkspace`. **File → New → Target → Notification Service
   Extension**, name it (for example `NotificationService`). Give it the same
   deployment target (iOS 16+) and Team as Runner.

   ![File → New → Target in Xcode](https://user-images.githubusercontent.com/40064496/194728921-ae8c464c-a53b-4d93-a71a-ea417fc620ce.png)

   ![Choosing Notification Service Extension](https://user-images.githubusercontent.com/40064496/194729005-3f645f12-f782-43fc-b686-6bad5a2f65e5.png)

   ![Naming the extension](https://user-images.githubusercontent.com/40064496/194729045-7956c95f-26ec-4f4a-9649-5f1bb0fbc575.png)
3. Select the new target, **General → Frameworks and Libraries → + → Add Other →
   Add Package Dependency → Add Local…**, pick the folder
   `ios/Flutter/ephemeral/Packages/.packages/awesome_notifications_airship` (from pub.dev
   its name carries the version, e.g. `awesome_notifications_airship-1.0.0`) and add
   its product **`AwesomeNotificationsAirshipExtension`** to the extension.
4. Replace the content of the extension's `NotificationService.swift` with:
   ```swift
   import AwesomeNotificationsAirshipExtension

   class NotificationService: AwesomeAirshipServiceExtension {}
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

In Airship, send the pushes with **mutable content** (Airship does it for pushes with media;
enable it for the others in the iOS options), or the extension is never called.

`AwesomeAirshipServiceExtension` runs **Airship's own service extension first**
(`UANotificationServiceExtension`: media attachment, text overrides). To give Airship's extension its
configuration, override `makeAirshipExtension()` and return your subclass of
`UANotificationServiceExtension`. To add other add-ons (chat, …), override
`registerAddOns()` and call `super`.

<br>

## 🗺️ The payload

| Airship (Android data key) | Airship (iOS) | The core's model |
|---|---|---|
| `com.urbanairship.title` | `aps.alert.title` | `content.title` |
| `com.urbanairship.push.ALERT` | `aps.alert.body` | `content.body` |
| `com.urbanairship.summary` | `aps.alert.subtitle` | `content.summary` (iOS: also shown as the subtitle) |
| `com.urbanairship.style` big text | | `content.body`, `notificationLayout: BigText` |
| `com.urbanairship.style` big picture | `com.urbanairship.media_attachment` | `bigPicture`, `BigPicture` (iOS: Airship's attachment) |
| `com.urbanairship.style` inbox | | the lines as `body`, `Inbox` |
| `com.urbanairship.icon` | | `content.icon` (`resource://drawable/…`) |
| `com.urbanairship.icon_color` | | `content.color` |
| `com.urbanairship.sound` | `aps.sound` | `customSound` (`resource://raw/…`; iOS: the push's own sound) |
| `com.urbanairship.visibility` | | `content.privacy` |
| `com.urbanairship.category` | | `content.category` |
| `com.urbanairship.notification_channel` | | `content.channelKey` (when it is a core channel) |
| `com.urbanairship.notification_tag` | | the notification id (hash of the tag) |
| | `aps.badge` | `content.badge` |
| | `aps.thread-id` | `content.groupKey` |
| | `aps.interruption-level: time-sensitive` | `content.wakeUpScreen` |
| `com.urbanairship.interactive_type` | `aps.category` | `actionButtons`: the buttons of Airship's group/category, same ids and labels (foreground → `Default`, background → `SilentAction`; iOS: destructive, authentication and text input too) |
| every data key | every key but `aps` | `content.payload` (non-text values as JSON) |

* **The awesome sections win.** A push may carry `content`, `actionButtons`, `schedule`,
  `localizations`, `conversation` and `call` (in Airship's extras or custom keys) as JSON
  objects, JSON strings or dot-flattened keys (`content.title`, `actionButtons.0.key`). They
  are merged over the mapped fields; `android` / `ios` hold per-platform overrides.
* **Events:** `createdSource` is `Local` (the core has no Airship source yet) and
  `createdLifeCycle` is the app's state (`Terminated` on iOS, where the extension can't know
  it). Airship's keys stay in `payload`: the send id (`com.urbanairship.push.PUSH_ID` on
  Android, `_` on iOS) and `com.urbanairship.metadata`.
* The notification keeps the push's original keys (iOS: in its `userInfo`; Android: in its
  extras and the intent that opens the app).
* A push with nothing to show (no alert and no `content`) is left to Airship: no notification,
  and `airship_flutter`'s `onPushReceived` still fires.

<br>

## 🤝 Both plugins' events

For every push this package shows, both plugins keep their events:

| Event | Android | iOS |
|---|:-:|:-:|
| Core: created / displayed | ✅ | ✅ (delivered when the app listens) |
| Core: action (tap, button, text input), `getInitialNotificationAction` | ✅ | ✅ |
| Core: dismissed | ✅ | ✅ |
| `airship_flutter`: `onPushReceived` | ✅ | ✅ (when the app runs, as for any push) |
| `airship_flutter`: `onNotificationResponse` (tap and buttons) | ✅ | ✅ |
| Airship actions (deep links, open URL, …) of the tap and of the buttons | ✅ | ✅ |
| Airship open analytics (conversion) | ✅ | ✅ |
| Airship button analytics (interactive notification event) | ✅ | ✅ for the buttons Airship knows (see below) |

When only one of the two can have an event, the core's wins. What Airship loses:

* **Android, a notification with `autoDismissible: false`** (set through the awesome
  sections): its taps are not reported to Airship.
* **Android, a button's text input** is not passed to Airship (the core's `buttonKeyInput`
  has it).
* **Dismissals** are not reported to Airship on Android (Airship has no Dart event or
  analytics for them either). On iOS Airship sees them, with no effect.
* **iOS, Airship's interactive (button) analytics and the button's "situation"** need the
  button's category among Airship's. The app adds the core's categories to Airship's custom
  categories when it starts and each time it becomes active: a button pressed on a push that
  arrived while the app was running, before the app became active again, is reported to
  Airship without its button event. The button's Airship actions and
  `onNotificationResponse` still run.
* **Who opens the app:** the core. On Android Airship's "open the app" of a tap is replaced by
  the core's (the same launch activity).
* **Airship's foreground setting** still decides on Android whether a push is shown while the
  app is in the foreground (`com.urbanairship.foreground_display`, and the plugin's foreground
  presentation options).

<br>

## 🔁 Idempotency

Push services deliver at least once: the same push may arrive twice. A push already received
(the same key) is not shown again on Android, and emits no created / displayed event again on
iOS (iOS shows every push the extension receives). The key is the payload's `idempotencyKey`
(set it in Airship's extras), else Airship's send id. The last 100 keys are kept, across
restarts.

<br>

## 🧩 With the other push packages

* **Not with `awesome_notifications_fcm` nor `firebase_messaging`:** Android delivers each
  push to one Firebase messaging service only, so Airship would receive none, and iOS allows
  one Notification Service Extension. Send everything through Airship.
* **With `awesome_notifications_chat` and the other add-ons:** register their extensions in
  `registerAddOns()`.

<br>

## 🔄 Migrating from `airship_flutter` alone

1. Add `awesome_notifications` and this package; keep your `airship_flutter` code.
2. Create the core's channels; on Android send `notification_channel` with one of their keys.
3. Move your notification handling to the core's listeners (`onActionReceivedMethod`, …) if
   you want its features; your `Airship.push.onNotificationResponse` and deep link handlers
   keep working as before.
4. On iOS, add the Notification Service Extension (above) and send pushes with mutable
   content.
5. Remove `awesome_notifications_fcm` or `firebase_messaging` if the app had them.

<br>

## ✅ Manual test checklist

Send each push from Airship with an alert, a button group (e.g. `ua_yes_no_foreground`) and a
deep link, with the app in the **foreground**, in the **background** and **terminated**:

| Step | Expect |
|---|---|
| Push arrives | One notification (not two), in the core's channel; core created + displayed; `Airship.push.onPushReceived` (app running) |
| Tap | App opens; core `onActionReceivedMethod` (or `getInitialNotificationAction` when terminated); `Airship.push.onNotificationResponse`; Airship's deep link handler; an open in Airship's reports |
| Foreground button | Same as the tap, with the button's key; Airship's button actions |
| Background button | Core silent action; `onNotificationResponse` with the button id; Airship's button actions; no app opened |
| Dismiss | Core dismissed event |
| Same push twice (same `idempotencyKey`) | Shown once (Android) / no second created event (iOS) |
| iOS, push with media | The image is shown (Airship's extension downloaded it) |

<br>

## 📱 Platform support

| Feature | Android | iOS |
|---|:-:|:-:|
| Airship's pushes shown by the core (app in any state) | 🧪 | 🧪 (Notification Service Extension) |
| Airship's buttons | 🧪 | 🧪 |
| Awesome sections in the payload | 🧪 | 🧪 |
| Media attachments | 🧪 (`big_picture` style) | 🧪 (Airship's extension) |
| Core events | 🧪 | 🧪 |
| `airship_flutter` events, actions and analytics | 🧪 | 🧪 |
| Idempotency | 🧪 | 🧪 |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications): the notifications
  this package shows.
- [airship_flutter](https://pub.dev/packages/airship_flutter): Airship's official plugin.
