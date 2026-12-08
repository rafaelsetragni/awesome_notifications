# awesome_notifications_onesignal

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_onesignal%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_onesignal)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_onesignal)

**[OneSignal](https://onesignal.com) pushes shown by
[awesome_notifications](https://pub.dev/packages/awesome_notifications).**

Keep the official [`onesignal_flutter`](https://pub.dev/packages/onesignal_flutter) plugin for
everything OneSignal offers (subscription, user, tags, in-app messages, dashboard). This
package only changes how OneSignal's pushes are shown: with the core's channels, layouts,
buttons, images and events, while OneSignal's own events and statistics keep working.

<br>

### **Key Features:**

* **Every push shown by the core**, in every app state.
* **Dashboard messages as they are:** title, message, images, group, buttons and launch URL.
* **The awesome payload** in the push's additional data, when you need more.
* **Both plugins' events and OneSignal's statistics** for the same push.
* **No push lost:** on Android, a push the core can't show is shown by OneSignal.

<br>

## 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>

## 🚀 Getting started

```yaml
dependencies:
  awesome_notifications: ^1.0.0
  awesome_notifications_onesignal: ^1.0.0
  onesignal_flutter: ^5.8.1
```

Set up `onesignal_flutter` as
[OneSignal's Flutter guide](https://documentation.onesignal.com/docs/flutter-sdk-setup) says
(your app id, the iOS capabilities), then initialize the three of them at every start:

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_onesignal/awesome_notifications_onesignal.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'push',
      channelName: 'Push notifications',
      channelDescription: 'Messages from our server',
      importance: NotificationImportance.High,
    ),
  ]);
  await AwesomeNotifications().setListeners(
    onActionReceivedMethod: onActionReceived,
  );

  OneSignal.initialize('<your OneSignal app id>');
  await OneSignal.Notifications.requestPermission(true);

  // The channel of a push that names none (kept for the pushes that arrive
  // with the app closed).
  await AwesomeNotificationsOneSignal().initialize(defaultChannelKey: 'push');

  runApp(const MyApp());
}

@pragma('vm:entry-point')
Future<void> onActionReceived(ReceivedAction action) async {
  final oneSignalId = AwesomeNotificationsOneSignal.oneSignalIdOf(action);
  final launchUrl = AwesomeNotificationsOneSignal.launchUrlOf(action);
  // …
}
```

**A channel is required on Android.** A push shows on the channel named by `content.channelKey`
in its additional data; otherwise on the push's *Android channel* (`existing_android_channel_id`
in OneSignal's API) when an awesome channel has that key; otherwise on the `defaultChannelKey`.
Without one, the OneSignal SDK shows the push itself, as without this package.

<br>

## 🤖 Android setup

Nothing to add: the package declares itself as the OneSignal SDK's notification service
extension (the `com.onesignal.NotificationServiceExtension` meta-data), so it also works with
the app closed.

To run your own code for each push, extend the package's extension and declare yours instead:

```kotlin
class MyExtension : me.carda.awesome_notifications_onesignal.AwnOneSignalNotificationExtension() {
    override fun onNotificationReceived(event: INotificationReceivedEvent) {
        // your code…
        super.onNotificationReceived(event)
    }
}
```

```xml
<!-- android/app/src/main/AndroidManifest.xml, inside <application>
     (add xmlns:tools="http://schemas.android.com/tools" to <manifest>) -->
<meta-data
    android:name="com.onesignal.NotificationServiceExtension"
    android:value="com.example.app.MyExtension"
    tools:replace="android:value" />
```

OneSignal's own manifest options keep working for a tap: `com.onesignal.suppressLaunchURLs`
(the launch URL isn't opened) and `com.onesignal.NotificationOpened.DEFAULT` set to `DISABLE`
(the SDK doesn't bring the app to front; the core still does, for actions that open the app).

<br>

## 🍎 iOS setup

### The Notification Service Extension (required)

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
   `ios/Flutter/ephemeral/Packages/.packages/awesome_notifications_onesignal` (from pub.dev
   its name carries the version, e.g. `awesome_notifications_onesignal-1.0.0`) and add
   its product **`AwesomeNotificationsOneSignalExtension`** to the extension.

   With CocoaPods, add the extension's target to `ios/Podfile` instead, below Runner's (which
   needs the `IosAwnCore` line of the
   [core's iOS setup](https://pub.dev/packages/awesome_notifications#-ios)), then run
   `pod install` in `ios/`:
   ```ruby
   target 'NotificationService' do
     use_frameworks!
     pod 'IosAwnCore', :path => '.symlinks/plugins/awesome_notifications/ios'
     pod 'AwesomeNotificationsOneSignalExtension', :path => '.symlinks/plugins/awesome_notifications_onesignal/ios'
   end
   ```
4. Replace the content of the extension's `NotificationService.swift` with:
   ```swift
   import AwesomeNotificationsOneSignalExtension

   class NotificationService: AwesomeOneSignalServiceExtension {}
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

This package's extension **replaces** OneSignal's and still runs OneSignal's work (badge
increments and confirmed deliveries). Its library brings OneSignal's `OneSignalExtension`
itself.

**If you followed OneSignal's guide** and already have a `OneSignalNotificationServiceExtension`
target, keep the target and its App Group, and replace its code and its `OneSignalXCFramework`
dependency with the above. One app has one Notification Service Extension.

**OneSignal's App Group.** OneSignal's SDK keeps the badge count and the confirmed deliveries
in an App Group too, by default `group.<bundle id>.onesignal`. Point it to the same group, with
the `OneSignal_app_groups_key` key in both `Info.plist` files:

```xml
<key>OneSignal_app_groups_key</key>
<string>group.com.example.app</string>
```

Or add OneSignal's group to both targets as well. Without it, badge increments don't apply.

Every push must carry `"mutable-content": 1`, or iOS skips the extension: keep
`"mutable_content": true` in OneSignal's API requests.

<br>

## 🗺️ The payload

Messages from OneSignal's dashboard or API work as they are:

| OneSignal | Android (`rawPayload`) | iOS (`userInfo`) | Awesome notification |
|---|---|---|---|
| Notification id | `custom.i` | `custom.i` (or `os_data.i`) | payload `onesignalId`; the `id` when none is given |
| Title | `title` | `aps.alert.title` | `content.title` |
| Message | `alert` | `aps.alert.body` (or `aps.alert`) | `content.body` |
| Big picture / iOS attachment | `bicon` | `att` (the first URL) | `content.bigPicture`, layout `BigPicture` |
| Large icon | `licon` (a URL) | — | `content.largeIcon` |
| Small icon | `sicon` (a drawable name) | — | `content.icon` (`resource://drawable/…`) |
| Group / thread | `grp` | `aps.thread-id` | `content.groupKey` |
| Android channel | `oth_chnl` (when an awesome channel has that key) | — | `content.channelKey` |
| Buttons | `custom.a.actionButtons` (`{id, text}`) | `buttons` (`{i, n}`) | `actionButtons` (`key`, `label`) |
| Launch URL | `custom.u` | `custom.u` | payload `onesignalLaunchUrl` |
| Additional data | `custom.a` | `custom.a` (or the top level with `os_data`) | `content.payload` (values as strings) |

The notification keeps the push's original keys (iOS: in its `userInfo`; Android: in its
extras and the intent that opens the app).

**The awesome sections win.** Put `content`, `actionButtons`, `schedule`, `localizations`,
`conversation` or `call` in the additional data (as JSON objects, or as JSON strings); they
are merged over what the push's own fields give. `android` and `ios`
sections are merged last, each on its own platform:

```json
{
  "app_id": "<your app id>",
  "include_subscription_ids": ["<subscription id>"],
  "headings": { "en": "Order shipped" },
  "contents": { "en": "Your order 1234 is on its way" },
  "mutable_content": true,
  "data": {
    "content": { "channelKey": "orders", "notificationLayout": "BigPicture",
                 "bigPicture": "https://example.com/box.png", "payload": { "order": "1234" } },
    "actionButtons": [ { "key": "track", "label": "Track" } ]
  }
}
```

The awesome `actionButtons` in `data` replace OneSignal's buttons (on Android, the SDK writes
OneSignal's buttons over an `actionButtons` key in the data: use OneSignal's buttons or the
awesome ones, not both).

<br>

## 👆 Taps and events

Both plugins see each push. Where only one of them can, the **core's events win**:
`onActionReceived` and `getInitialAction` are never changed to let a OneSignal event through.

| Event | Android | iOS |
|---|---|---|
| Core: `onNotificationCreated` / `onNotificationDisplayed` | ✅ every state | ✅ every state |
| Core: `onActionReceived`, `getInitialAction`, `onDismissActionReceived` | ✅ | ✅ |
| OneSignal: delivery statistics (receipts, badge increments) | ✅ | ✅ through the extension |
| OneSignal: `addForegroundWillDisplayListener` | ✅ can hide or delay the push | ✅ fires, but can't hide the push (see below) |
| OneSignal: `addClickListener`, open statistics, session influence, launch URL | ✅ taps and buttons that open the app | ✅ every tap and button |
| OneSignal: permission and subscription observers | ✅ untouched | ✅ untouched |

OneSignal's click listener gets the pressed button's key as `actionId`.

### OneSignal events dropped

* **iOS: the foreground listener can't hide the push.** iOS asks the app once whether to show
  a notification in foreground. The core answers it (with the channel's settings and its
  `onNotificationDisplayed`) before OneSignal's listeners run, so a listener's
  `event.preventDefault()` has no effect. Hide a push in foreground with the core instead.
* **Android: taps that don't open the app aren't reported to OneSignal.** For silent,
  `DismissAction` and disabled buttons and for a dismiss, OneSignal's click entry always
  opens the app, which those actions must not do, so OneSignal's click listener doesn't fire and
  the open isn't counted.
* **Android: a tap on a notification with `autoDismissible: false` isn't reported to
  OneSignal.** The core tells its add-ons only of taps that dismiss the notification.
* **Android: the SDK doesn't restore the core's notifications** after a reboot or an app update
  (the core has its own persistence). Only a push the SDK showed itself as a fallback is restored.

### Manual test checklist

For each app state (**foreground**, **background**, **killed**), send a push from OneSignal's
dashboard with a launch URL, a button, and additional data, then check:

* [ ] The core shows the push (its channel, layout and buttons) and emits created and displayed.
* [ ] Foreground: onesignal_flutter's `addForegroundWillDisplayListener` fires; on Android,
      `event.preventDefault()` hides it and `event.notification.display()` shows it again.
* [ ] Tap: `onActionReceived` fires once (killed: `getInitialAction` returns the tap).
* [ ] Tap: onesignal_flutter's `addClickListener` fires with the push's id and additional data.
* [ ] Button: both fire, OneSignal's `result.actionId` is the button's key.
* [ ] Android, silent button: `onActionReceived` fires and the app stays closed.
* [ ] OneSignal's dashboard counts the push as delivered and clicked.
* [ ] The launch URL opens (unless `com.onesignal.suppressLaunchURLs` is set).
* [ ] iOS: the badge increments sent from the dashboard apply.
* [ ] A push on an unknown channel with no default is shown by OneSignal (Android).

<br>

## 🔁 Idempotency

A push OneSignal delivers twice creates one notification:

* **Android:** the OneSignal SDK drops a push id it already received before calling the
  extension.
* **iOS:** the extension keeps the last 100 OneSignal ids in the App Group. iOS shows every
  push that reaches the extension, so a repeated push is shown again (replacing the one with
  the same id), but its events aren't emitted again.

Give a push its own `content.id` to replace an earlier notification of the same event.

<br>

## 🧩 With the other push packages

* **Not with `awesome_notifications_fcm` nor `firebase_messaging`:** on Android only one
  Firebase messaging service gets each push, and iOS allows one Notification Service
  Extension. Use one push service per app.
* **`awesome_notifications_unifiedpush` and `awesome_notifications_wns`** work alongside.
* **The other add-ons** (schedules, localizations, chat, calls) read their sections from the
  additional data.

<br>

## 🔀 Migrating from onesignal_flutter alone

1. Add the two awesome packages, create your channels, and call
   `AwesomeNotificationsOneSignal().initialize(defaultChannelKey: …)` after
   `OneSignal.initialize`.
2. On iOS, replace the code of OneSignal's Notification Service Extension as described above.
3. Your OneSignal code keeps working: `addClickListener` and the foreground listener still fire
   (with the exceptions above). Move the tap handling you want in every app state to the core's
   `onActionReceived`: it also receives the taps of local notifications, and runs in background.
4. If you had your own Android `INotificationServiceExtension`, extend
   `AwnOneSignalNotificationExtension` instead (see [Android setup](#-android-setup)).
5. To shape a push beyond OneSignal's fields, add the awesome sections to its additional data.

<br>

## 📱 Platform support

| Feature | Android | iOS |
|---|:-:|:-:|
| Pushes shown by the core (foreground, background, killed) | ✅ | ✅ |
| OneSignal's fields mapped (title, body, images, buttons, group, launch URL) | ✅ | ✅ |
| Awesome sections in the additional data | ✅ | ✅ |
| OneSignal's click listener and open statistics | ✅ | ✅ |
| OneSignal's foreground listener | ✅ | ✅ |
| OneSignal's extension work (receipts, badge increments) | ✅ | ✅ |
| Fallback to OneSignal's display when the core can't show a push | 🧪 | ❌ |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

<br>

## 🔗 See also

* [awesome_notifications](https://pub.dev/packages/awesome_notifications): channels, layouts,
  events.
* [onesignal_flutter](https://pub.dev/packages/onesignal_flutter): OneSignal's Flutter SDK.
* [awesome_notifications_fcm](https://pub.dev/packages/awesome_notifications_fcm): push through
  Firebase Cloud Messaging, with no third-party service.
