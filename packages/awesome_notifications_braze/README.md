# awesome_notifications_braze

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_braze%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_braze)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_braze)

**[Braze](https://www.braze.com) pushes shown by
[awesome_notifications](https://pub.dev/packages/awesome_notifications)**, on Android and iOS.

Keep the official [`braze_plugin`](https://pub.dev/packages/braze_plugin) for everything Braze
offers (users, attributes, in-app messages, content cards, analytics). This package only
changes how Braze's pushes are shown: with the core's channels, layouts, images, buttons and
events, while Braze's analytics, push events and deep links keep working.

<br>

### **Key Features:**

* **Every Braze campaign, the core's look:** title, body, image, buttons, color and badge.
* **Awesome payloads from Braze:** any layout of the core, through key-value pairs.
* **All app states**, including terminated.
* **Both plugins' events** for the same notification.

<br>

## 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>

## 🚀 Getting started

```yaml
dependencies:
  awesome_notifications: ^1.0.0
  awesome_notifications_braze: ^1.0.0-dev.12
  braze_plugin: ^24.0.0
```

Set up `braze_plugin` as its own documentation says (API key, endpoint, Firebase on Android),
then initialize the core, then this package:

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_braze/awesome_notifications_braze.dart';
import 'package:braze_plugin/braze_plugin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. The core, with the channel of your Braze pushes.
  await AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'braze',
      channelName: 'Braze campaigns',
      channelDescription: 'Notifications sent by Braze',
      importance: NotificationImportance.High,
    ),
  ]);
  await AwesomeNotifications().setListeners(
    onActionReceivedMethod: onActionReceived, // taps on Braze pushes too
  );

  // 2. This package, after the core: pushes without a channel use 'braze'.
  await AwesomeNotificationsBraze().initialize(defaultChannelKey: 'braze');

  // 3. braze_plugin, as before: its push events keep working.
  final braze = BrazePlugin(
    pushEventHandler: (event) => print('Braze: ${event.payloadType}'),
  );
  braze.initialize('<your API key>', '<your SDK endpoint>');

  runApp(const MyApp());
}

@pragma('vm:entry-point')
Future<void> onActionReceived(ReceivedAction action) async {
  if (AwesomeNotificationsBraze.isBrazeNotification(action)) {
    // A Braze campaign: its key-value pairs are in action.payload,
    // with 'cid' (the campaign) and 'uri' (its deep link).
  }
}
```

* `defaultChannelKey` is kept natively: pushes received while the app is terminated use it.
  Create the channel with `AwesomeNotifications().initialize` before.
* Ask the user's permission with the core
  (`AwesomeNotifications().requestPermissionToSendNotifications()`).
* `AwesomeNotificationsBraze.isPlatformSupported` is `false` on the other platforms, where
  `initialize` answers `false`.

<br>

## 🤖 Android setup

1. Set up Firebase Cloud Messaging for Braze as braze_plugin documents it: your project's
   `google-services.json`, the `com.google.gms.google-services` Gradle plugin and, in
   `res/values/braze.xml`:
   ```xml
   <bool translatable="false" name="com_braze_firebase_cloud_messaging_registration_enabled">true</bool>
   <string translatable="false" name="com_braze_firebase_cloud_messaging_sender_id">YOUR_SENDER_ID</string>
   ```
2. Nothing else: this package declares Braze's Firebase messaging service
   (`com.braze.push.BrazeFirebaseMessagingService`). The app's `minSdk` must be 24 or higher.

If your app sets its own `Braze.customBrazeNotificationFactory`, it replaces this package's:
remove it. This package sets its factory only when none is set.

<br>

## 🍎 iOS setup

### 1. The Notification Service Extension (required)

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
   `ios/Flutter/ephemeral/Packages/.packages/awesome_notifications_braze` (from pub.dev
   its name carries the version, e.g. `awesome_notifications_braze-1.0.0`) and add
   its product **`AwesomeNotificationsBrazeExtension`** to the extension.

   With CocoaPods, add the extension's target to `ios/Podfile` instead, below Runner's (which
   needs the `IosAwnCore` line of the
   [core's iOS setup](https://pub.dev/packages/awesome_notifications#-ios)), then run
   `pod install` in `ios/`:
   ```ruby
   target 'NotificationService' do
     use_frameworks!
     pod 'IosAwnCore', :path => '.symlinks/plugins/awesome_notifications/ios'
     pod 'AwesomeNotificationsBrazeExtension', :path => '.symlinks/plugins/awesome_notifications_braze/ios'
   end
   ```
4. Replace the content of the extension's `NotificationService.swift` with:
   ```swift
   import AwesomeNotificationsBrazeExtension

   class NotificationService: AwesomeBrazeServiceExtension {}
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

This extension replaces Braze's `BrazeNotificationService`: one extension handles each push.
Braze's rich-media image (JPEG, PNG, GIF, HEIC, WebP) becomes the core's big picture.

Turn on **Mutable content** in your Braze iOS push campaigns (the extension runs only for
pushes with `"mutable-content": 1`).

### 2. The app delegate

Give this package the Braze instance braze_plugin creates, and turn Braze's push automation
off (this package does what it would: the token, the received and opened pushes):

```swift
import BrazeKit
import awesome_notifications_braze
import braze_plugin

BrazePlugin.configure(
  { configuration in
    configuration.push.automation = false
  },
  postInitialization: { braze in
    AwesomeNotificationsBrazePlugin.attach(braze)
  }
)
```

Add the **Push Notifications** capability and **Background Modes → Remote notifications** to
Runner. The example app has everything set up (`example/ios`).

<br>

## 🗺️ How a Braze push is mapped

Awesome sections in the campaign's key-value pairs (JSON strings such as `content`, or
dot-flattened keys such as `content.title`) are merged over the Braze fields; `Android` / `iOS`
sections override them on their platform. The notification keeps the push's original keys.

### Android

| Braze (FCM data key) | Core |
|---|---|
| title (`t`), body (`a`), summary (`s`) | `title`, `body`, `summary` |
| image (`ab_iu`, or the legacy `appboy_image_url` key-value pair) | `bigPicture`, `BigPicture` layout (else `BigText`, as Braze) |
| large icon (`ab_li`), accent color (`ac`), badge (`ab_bc`) | `largeIcon`, `color`, `badge` |
| notification id (`n`) | `id` (else a hash of the title and body, as Braze) |
| duration (`nd`, ms) | `timeoutAfter` (seconds) |
| visibility (`ab_vs`: -1, 0, 1) | `privacy` (`Secret`, `Private`, `Public`) |
| channel (`ab_nc`) | `channelKey`, when that channel exists in the core |
| buttons (`ab_a0_t`…, up to 3) | `actionButtons`: the key is the Braze button id; a "close" button (`ab_none`) is a `SilentAction` |
| key-value pairs (`extra`) | `payload` |
| campaign (`cid`), deep link (`uri`), `ab_use_webview`, button fields | kept in `payload` (to report the actions to Braze) |
| — | `payload['_ab'] = 'true'` (see `isBrazeNotification`) |

The channel is the first that exists of: the awesome `content.channelKey`, the campaign's
channel (`ab_nc`), `defaultChannelKey`, the first channel of the core. With none, Braze shows
the push itself.

Braze's **push stories** (`ab_c`) and **conversational pushes** (`ab_cp`) are still shown by
Braze.

### iOS

| Braze (APNs payload) | Core |
|---|---|
| `aps.alert` (`title`, `body`, or a text) | `title`, `body` |
| `aps.badge` | `badge` |
| rich media image (`ab.att`) | `bigPicture`, `BigPicture` layout |
| category `ab_cat_accept_decline`, `ab_cat_yes_no`, `ab_cat_confirm_cancel`, `ab_cat_more` | `actionButtons` keyed `ab_pb_accept`, `ab_pb_decline`… (the negative one is a `SilentAction`) |
| key-value pairs (top-level keys), deep link (`ab_uri`) | `payload` |
| — | `payload['_ab'] = 'true'` |
| the whole push (`ab`, `aps`…) | kept in the notification, so Braze recognizes it when it is opened |

The id is a hash of the push's identifier. The channel is the awesome `content.channelKey`,
else `defaultChannelKey` (when it exists). With none, the push is shown as it arrived. Push
stories (`ab_cat_push_story_v2`) are shown as they arrived (Braze's content extension draws
them). Videos and audio aren't attached.

### An awesome payload from Braze

Add key-value pairs to the campaign, for example:

| Key | Value |
|---|---|
| `content` | `{"channelKey":"promos","layout":"BigPicture","bigPicture":"https://example.com/sale.jpg","wakeUpScreen":true}` |
| `actionButtons` | `[{"key":"SHOP","label":"Shop now"},{"key":"LATER","label":"Later","actionType":"SilentAction"}]` |

or flattened keys (`content.channelKey` = `promos`, `actionButtons.0.key` = `SHOP`…). The
title and body of the campaign are kept unless `content` sets them.

<br>

## 👆 Taps, buttons and Braze analytics

Both plugins receive what the user does. **When only one of them can answer, the core does.**

| Action | Core | Braze |
|---|---|---|
| Push shown | `onNotificationCreated`, `onNotificationDisplayed` | Android: delivery and campaign received logged, push received event. iOS: Braze sees the pushes presented while the app is in the foreground. |
| Tap | `onActionReceived`, `getInitialNotificationAction` | push opened (analytics, braze_plugin's `push_opened` event, the deep link when Braze handles them) |
| Button | `onActionReceived` with `buttonKeyPressed` | Android: button click logged, its deep link. iOS: Braze's response handling for its category buttons. |
| Swipe away | `onDismissActionReceived` | Android: push deleted event |

### What Braze doesn't get

* **Braze's presentation choice (iOS):** the core decides how a push is presented in the
  foreground, and answers iOS's completion handlers. Braze gets the callbacks with completion
  handlers of its own, which iOS ignores.
* **The tap's own intent (Android):** the core's intent opens the app first; Braze's deep link
  (when `com_braze_handle_push_deep_links_automatically` is on) opens after it, on top.
  Braze's trampoline activity isn't used.
* **Pushes the core doesn't show:** when the core can't show a push (notifications disabled,
  the channel off), Braze doesn't show it either and no received event or delivery is logged
  for it.
* **Initialize order (iOS):** call `AwesomeNotificationsBraze().initialize` after
  `AwesomeNotifications().initialize`. If the core is initialized again later, it takes the
  delegate back: taps still reach Braze (the core forwards them), but button clicks don't.
* **received event (iOS):** braze_plugin reports only `push_opened` events on iOS (its own
  behavior).

### Manual test checklist

Send a Braze campaign with a title, a body, an image, two buttons, a deep link and a
key-value pair, to Android and iOS. For each app state (**foreground**, **background**,
**terminated**):

- [ ] The notification is the core's (its channel, image, buttons); `onNotificationCreated`
      and `onNotificationDisplayed` fire, with the key-value pair and `_ab` in the payload
      (terminated: when the app opens).
- [ ] Tap: `onActionReceived` fires (terminated: also `getInitialNotificationAction`);
      braze_plugin's `push_opened` event arrives; Braze's dashboard counts the open; the deep
      link opens.
- [ ] Button: `onActionReceived` with the button key; Braze counts the click (Android).
- [ ] Swipe away: `onDismissActionReceived` fires.
- [ ] Foreground on iOS: the push is presented as the core's channel says.
- [ ] Android: Braze's dashboard counts the push's delivery.

<br>

## 🔁 Idempotency

* **Android:** the Braze SDK drops a push it already received (its push id) before this
  package sees it. A push with the same notification id (`n`, or the same title and body)
  replaces the one on screen.
* **iOS:** iOS shows every push the extension receives. A push redelivered with the same
  identifier replaces the one on screen (same id).
* Set `content.id` in the key-value pairs to replace a notification on purpose.

<br>

## 🧩 With the other push packages

**Not with `awesome_notifications_fcm` or `firebase_messaging`:** Android delivers each push
to only one Firebase messaging service, and this package declares Braze's. To send your own
FCM pushes too, send them through Braze, or route them in one service of your own.

<br>

## 🔀 Migrating from braze_plugin alone

* **Dart:** keep your braze_plugin code. Add the core's initialize and listeners, then
  `AwesomeNotificationsBraze().initialize(defaultChannelKey: …)`.
* **Android:** remove your declaration of `BrazeFirebaseMessagingService` (or of your own
  messaging service forwarding to Braze) and any `customBrazeNotificationFactory`. Keep
  `braze.xml`.
* **iOS:** set `configuration.push.automation = false`; remove your own push code from the app
  delegate (`register(deviceToken:)`, `handleUserNotification`, notification-center
  delegate); call `AwesomeNotificationsBrazePlugin.attach(braze)` in `postInitialization`;
  replace `BrazeNotificationService` with `AwesomeBrazeServiceExtension`.
* **Channels:** Braze's Android notification channels aren't used; your pushes use the core's
  channels.

<br>

## 📱 Platform support

| Feature | Android | iOS |
|---|:-:|:-:|
| Braze pushes shown by the core | 🧪 | 🧪 (Notification Service Extension) |
| App terminated | 🧪 | 🧪 |
| Braze fields mapped (title, body, image, buttons…) | 🧪 | 🧪 |
| Awesome payload in key-value pairs | 🧪 | 🧪 |
| Core events (created, displayed, action, dismissed, initial action) | 🧪 | 🧪 |
| Braze open and button analytics, push events, deep links | 🧪 | 🧪 |
| Braze delivery analytics | 🧪 | ❌ |
| Push stories, conversational pushes | ❌ (shown by Braze) | ❌ (shown as received) |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

<br>

## 🔗 See also

* [awesome_notifications](https://pub.dev/packages/awesome_notifications): channels, layouts,
  buttons, events.
* [braze_plugin](https://pub.dev/packages/braze_plugin) and
  [Braze's push documentation](https://www.braze.com/docs/user_guide/message_building_by_channel/push).
