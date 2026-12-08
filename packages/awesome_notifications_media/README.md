# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/icons/awesome_notifications_media.png" width="40" height="40" align="top" alt=""> awesome_notifications_media

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications_media%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_media)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_media)

Media controls for [awesome_notifications](https://pub.dev/packages/awesome_notifications):
the system's own media player for your app, from one model.

**The package doesn't play audio:** your player (just_audio, audioplayers, your own)
plays; this package shows its state on the system controls and sends the user's commands
back to your app.

![The same player on the iOS lock screen, in the app and in the Android Quick Settings](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/30bf59533a2d324f2de0ded285511bef6ede2e98/assets/readme/awesome-notifications-media.jpg)

*The example app's player (center) and the same session on the iOS lock screen (left)
and in the Android Quick Settings (right).*

<br>

### **Key Features:**

* **The system's own media controls**, with cover art and a progress bar.
* **Play, pause, skip, seek, fast forward and rewind**, drawn by the system.
* **Commands even with the app killed** (Android).
* **Position kept in step** with your player, without re-sending every second.
* **One model** for every platform.

<br>
<br>

# 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>
<br>

# 📙 Table of Contents

- [📦 The awesome_notifications family](#-the-awesome_notifications-family)
- [📱 Platform support](#-platform-support)
- [⚠️ Breaking change from 0.12.1](#️-breaking-change-from-0121)
- [🛠 Getting started](#-getting-started)
  - [🤖 Configuring Android](#-configuring-android)
  - [🍎 Configuring iOS (required)](#-configuring-ios-required)
  - [🖥 Configuring macOS](#-configuring-macos)
  - [🪟 Windows, 🐧 Linux and 🌐 Web](#-windows--linux-and--web)
- [🎵 Showing what is playing](#-showing-what-is-playing)
  - [Controls](#controls)
  - [Receiving the commands](#receiving-the-commands)
  - [Keeping the position in step](#keeping-the-position-in-step)
  - [Stopping](#stopping)
- [⏳ Running in the background](#-running-in-the-background)
- [🔍 Platform notes](#-platform-notes)
- [🏗 Model reference](#-model-reference)
- [🩺 Troubleshooting](#-troubleshooting)

<br>
<br>

# 📱 Platform support

| Feature | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| System media controls | ✅ media notification + Quick Settings | ✅ Now Playing | ✅ Now Playing | ✅ media overlay | ✅ MPRIS | ✅ Media Session |
| Cover art | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ (http/asset only) |
| Progress bar / seek | ✅ (Android 10+) | ✅ | ✅ | ✅ | ✅ | ✅ |
| Custom buttons (`actionButtons`) | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Lock screen | ✅ | ✅ | ❌ | 🧪 | ❌ | ❌ |
| Commands with the app killed | ✅ | ❌ (see [background](#-running-in-the-background)) | ❌ | ❌ | ❌ | ❌ |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

`AwesomeNotificationsMedia().capabilities()` tells what the current platform shows.

<br>
<br>

# ⚠️ Breaking change from 0.12.1

With this package installed, the `NotificationLayout.MediaPlayer` layout **requires** a
`NotificationMedia` in `extensions`; without one it fails with `INVALID_ARGUMENTS`.
Without this package, the core shows the 0.12.1 layout as before.

| 0.12.1 content field | With this package |
|---|---|
| `title` (artist / band) | `NotificationMedia.artist` |
| `body` (track) | `NotificationMedia.title` |
| `largeIcon` / `bigPicture` (cover) | `NotificationMedia.artwork` |
| `duration`, `progress` (0–100) | `duration`, `position` (a `Duration`) |
| `playState`, `playbackSpeed` | `state`, `playbackSpeed` |
| buttons `MEDIA_PLAY`, `MEDIA_NEXT`… with app icons | `controls: {MediaControl.play, MediaControl.skipNext, …}`, drawn by the system |
| actions in `onActionReceivedMethod` by button key | the same handler, read with `AwesomeNotificationsMedia.commandOf` |

<br>
<br>

# 🛠 Getting started

1. Add the core and this package to your `pubspec.yaml`:

```yaml
dependencies:
  awesome_notifications: ^1.0.0        # the core
  awesome_notifications_media: ^1.0.0  # this package (same version line as the core)
```

2. Get the packages:

```bash
flutter pub get
```

3. Create a quiet channel for the player (Android shows the media notification in it):

```dart
NotificationChannel(
  channelKey: 'media_player',
  channelName: 'Media player',
  channelDescription: 'Media player controls',
  importance: NotificationImportance.Low,
  playSound: false,
  enableVibration: false,
)
```

<br>

## 🤖 Configuring Android

Nothing to add beyond the core's setup. To keep **playing** in the background, your
player needs a `mediaPlayback` foreground service (see [Running in the
background](#-running-in-the-background)).

<br>

## 🍎 Configuring iOS (required)

iOS shows Now Playing (lock screen, Control Center, Dynamic Island) only while your app
**plays audio** with an active audio session. Do these steps once per app:

**1. Enable background audio** (a capability, not a permission: the user is never
asked). Open `ios/Runner.xcworkspace`, select the **Runner** target, **Signing &
Capabilities** → **+ Capability** → **Background Modes** → check **Audio, AirPlay, and
Picture in Picture**. Xcode adds to `ios/Runner/Info.plist`:

```xml
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
</array>
```

**2. Activate the audio session while playing,** with the `playback` category. Player
packages do it (just_audio through audio_session:
`AudioSession.instance.configure(const AudioSessionConfiguration.music())`).

> App Review rejects the audio background mode in an app that doesn't play audible
> content. (The example app plays a silent loop only to show Now Playing; a real app
> plays its own audio.)

<br>

## 🖥 Configuring macOS

Nothing required. To load an `https` cover, keep `com.apple.security.network.client` in
both `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`.

<br>

## 🪟 Windows, 🐧 Linux and 🌐 Web

Nothing to configure.

- **Windows:** the controls belong to the app's window; `https` covers are downloaded
  to a temporary file first. Windows 10 shows the media overlay only for a few seconds,
  above the volume indicator, when a volume or media key is pressed; Windows 11 also
  shows it in Quick Settings (Win+A). Media keys and headset buttons send their commands
  even with the overlay hidden.
- **Linux:** the app becomes an MPRIS player on the session bus; GNOME, KDE and media
  keys pick it up.
- **Web:** browsers show the media session only while a media element of the page is
  playing; `file://` and `resource://` covers can't be loaded by a page.

<br>
<br>

# 🎵 Showing what is playing

A media player is a regular `createNotification` with the `MediaPlayer` layout and a
`NotificationMedia` in `extensions`. Send it again (same id) on every change of your
player: play, pause, seek, next track. Between changes the system advances the position
by itself.

```dart
await AwesomeNotifications().createNotification(
  content: NotificationContent(
    id: 100,                                  // one id per player
    channelKey: 'media_player',
    notificationLayout: NotificationLayout.MediaPlayer,
  ),
  extensions: [
    NotificationMedia(
      sessionId: 'main-player',               // one system session per id
      title: 'Champagne Supernova',
      artist: 'Bright Sharp',
      album: 'Rock Disc',
      artwork: 'https://example.com/rock-disc.jpg',
      duration: const Duration(minutes: 4, seconds: 21),
      position: const Duration(seconds: 37),
      state: NotificationPlayState.playing,
      controls: {
        MediaControl.skipPrevious,
        MediaControl.pause,
        MediaControl.skipNext,
        MediaControl.seekTo,
      },
    ),
  ],
);
```

The content's `title` and `body` can stay empty: the package fills them with the track
and the artist. A media model can't be **scheduled** or sent by **push**
(`INVALID_ARGUMENTS`): it mirrors a player that is playing now, in the app.

<br>

## Controls

| `MediaControl` | What the user sees |
|---|---|
| `play`, `pause` | play / pause (show the one that fits the state) |
| `stop` | stop |
| `skipNext`, `skipPrevious` | next / previous **track** |
| `skipForward`, `skipBackward` | jump forward / back by `skipInterval` (default 15 s) |
| `seekTo` | a draggable progress bar |
| `fastForward`, `rewind` | fast forward / rewind |

iOS and macOS have one button slot on each side of play: when a model has both track
skips and second skips, the **track** buttons are shown. On Windows, second skips use
the fast forward / rewind buttons when those are not in the model.

<br>

## Receiving the commands

Each session chooses where its commands go with `commandTarget`:

| `MediaCommandTarget` | Where | With the app killed |
|---|---|---|
| `actionEvent` (default) | `onActionReceivedMethod` | ✅ Android (background isolate) |
| `stream` | `AwesomeNotificationsMedia().commands` | ❌ only while the app runs |
| `both` | both | as above |

In your action listener:

```dart
@pragma('vm:entry-point')
static Future<void> onActionReceivedMethod(ReceivedAction action) async {
  final command = AwesomeNotificationsMedia.commandOf(action);
  if (command == null) return; // not a media command
  switch (command.control) {
    case MediaControl.play: await player.play();
    case MediaControl.pause: await player.pause();
    case MediaControl.skipNext: await player.seekToNext();
    case MediaControl.seekTo: await player.seek(command.position);
    default: break;
  }
}
```

Or with the stream (`commandTarget: MediaCommandTarget.stream`):

```dart
AwesomeNotificationsMedia().commands.listen((command) {
  // command.control, command.sessionId, command.position (seekTo)
});
```

A command arrives as an action with `buttonKeyPressed` = `awn.media.<control>` (for
example `awn.media.pause`), the target position in milliseconds in `buttonKeyInput`
for a seek, and the session in the payload (`mediaSessionId`). It never dismisses the
media notification.

<br>

## Keeping the position in step

Pick one per session:

- **In the model** (the default): send `position` with each change; the system advances
  it while playing.
- **From your player's stream** (at most one update per second, and a seek at once):

```dart
AwesomeNotificationsMedia().bindPosition('main-player', player.positionStream);
// …
AwesomeNotificationsMedia().unbindPosition('main-player');
```

<br>

## Stopping

```dart
await AwesomeNotificationsMedia().stop('main-player');
```

`stop` releases the session and removes its controls everywhere. Cancelling or
dismissing the media notification through the core (`cancel`, `dismiss`, `cancelAll`,
by channel or group) ends its session the same way, playing or not.

On Android 11+ the user can't swipe a media notification away, and hiding the player in
Quick Settings doesn't tell your app: the session ends only through `stop` or the core's
cancel / dismiss. Below Android 11, a swipe-away ends it too.

<br>
<br>

# ⏳ Running in the background

The system controls only reach a process that is alive, except on Android, where a
command can start a killed app.

| Platform | App killed or suspended | What your app needs |
|---|---|---|
| Android | Commands still reach `onActionReceivedMethod`, in a background isolate | A foreground service of type `mediaPlayback` to keep playing (Android 14+: the `FOREGROUND_SERVICE_MEDIA_PLAYBACK` permission); player packages such as audio_service provide it |
| iOS | Without background audio, iOS suspends the app: audio stops, Now Playing goes away, commands never arrive. A force-quit app is never relaunched for a command | The **Audio** background mode and an active `playback` audio session ([setup](#-configuring-ios-required)) |
| macOS | Runs while open; once quit, Now Playing is removed | Nothing |
| Windows, Linux | Commands reach only a running app | Nothing |
| Web | Commands reach only an open page that plays media | A media element playing |

On **Android 13+**, when the system kills your app's process the player disappears from
the shade and Quick Settings (even though the notification record remains); it comes
back when your app posts again.

<br>
<br>

# 🔍 Platform notes

- **Where it shows:** Android posts a real media notification; the other platforms show
  their media controls and post no notification. The core's created and displayed events
  fire everywhere, as for any notification.
- **Sessions:** Android keeps one system session per `sessionId`. The other platforms
  have one media player per app: the session updated last owns it.
- **Android:** below Android 13 play and pause share a slot; up to 3 controls show in the
  compact view; the controls' accessibility labels are in English.
- **Speed:** Linux and the Web report 1.0 while paused (the paused state stops their
  clock).
- **Playback state** (`NotificationPlayState`) as each system shows it:

| State | Android | iOS / macOS (rate) | Windows | Linux (MPRIS) | Web |
|---|---|---|---|---|---|
| `playing`, `forwarding`, `rewinding` | playing / fast forwarding / rewinding | playing (speed) | Playing | Playing | playing |
| `paused` | paused | paused (0) | Paused | Paused | paused |
| `buffering`, `connecting`, `previous`, `next`, `skippingToQueueItem` | the matching state | paused (0) | Changing | Paused | playing |
| `stopped`, `none`, `unknown`, `error` | the matching state | paused (0) | Stopped | Stopped | none |

<br>
<br>

# 🏗 Model reference

**`NotificationMedia`**

| Field | Type | Required | Notes |
|---|---|:-:|---|
| `sessionId` | String | yes | one system session per id |
| `title` | String | yes | the track |
| `artist` | String | no | |
| `album` | String | no | |
| `artwork` | String (media source) | no | `asset://`, `file://`, `https://`, `resource://` |
| `duration` | Duration | no | absent = live stream, no progress bar |
| `position` | Duration | no (0) | at the time of the call |
| `playbackSpeed` | double | no | 1.0 while playing, 0 otherwise |
| `state` | `NotificationPlayState` | yes | |
| `controls` | `Set<MediaControl>` | no (`{play, pause}`) | see [Controls](#controls) |
| `skipInterval` | Duration | no (15 s) | for `skipForward` / `skipBackward` |
| `commandTarget` | `MediaCommandTarget` | no (`actionEvent`) | see [Receiving the commands](#receiving-the-commands) |

Invalid models (empty session or title, negative position, position past the
duration, a zero duration, a negative speed, a zero skip interval) throw an
`AwesomeNotificationsException` in Dart before anything reaches the platform.

**`AwesomeNotificationsMedia`**

| Member | What it does |
|---|---|
| `commandOf(ReceivedAction)` | the `MediaCommand` of an action, or null |
| `commands` | the stream of commands (sessions with `stream` / `both`) |
| `bindPosition(sessionId, stream)` / `unbindPosition(sessionId)` | the position from your player's stream |
| `stop(sessionId)` | releases the session, removes its controls |
| `capabilities()` | what this platform shows |

<br>
<br>

# 🩺 Troubleshooting

**`INVALID_ARGUMENTS` / `arguments.invalid.notificationMedia…`**

| Detailed code | When |
|---|---|
| `arguments.invalid.notificationMedia` | `MediaPlayer` layout without a `NotificationMedia` |
| `arguments.invalid.notificationMedia.layout` | a `NotificationMedia` with another layout |
| `arguments.invalid.notificationMedia.schedule` | a media model with a schedule |
| `arguments.invalid.notificationMedia.push` | a media model that came by push |

**iOS shows nothing on the lock screen or in Control Center**
Your app isn't playing audio with an active `playback` audio session, or the Audio
background mode is missing. See [Configuring iOS](#-configuring-ios-required).

**The Web page shows no media controls**
Browsers show them only while a media element of the page is playing.

**Commands don't reach my app after it was killed (Android)**
Use `commandTarget: MediaCommandTarget.actionEvent` (or `both`) and a static
`onActionReceivedMethod` marked `@pragma('vm:entry-point')`; the stream only works
while the app runs.

**The player vanished from the Android shade**
On Android 13+ it goes away when the system kills your app's process. Keep your player
in a foreground service while it plays.

<br>

See the `example/` app for a runnable, single-file media player.
