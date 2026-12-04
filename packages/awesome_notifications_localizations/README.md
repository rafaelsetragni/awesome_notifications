# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/icons/awesome_notifications_localizations.png" width="40" height="40" align="top" alt=""> awesome_notifications_localizations

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_localizations&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_localizations)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_localizations)

Multi-language support for [awesome_notifications](https://pub.dev/packages/awesome_notifications).

Show your notifications in the user's language: translate the title, body,
summary, large icon, big picture and action button labels — all from a single
`createNotification` call.

![The same notification in German on iOS and in Chinese on Android](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/awesome-notifications-localizations.jpg)

*The same notification, declared once in the example app (center), shown in German on iOS
(left) and in Chinese on Android (right), with its picture and buttons translated too.*

<br>

### **Key Features:**

* **Everything translated:** title, body, summary, large icon, big picture and
  button labels.
* **Every language in one call:** the translations go in `extensions:` of the same
  `createNotification`.
* **The language you choose,** with `setLocalization`, or the device's own language.
* **Safe fallbacks:** a field you don't translate keeps the default, and a language
  that isn't in the map shows the default content.

<br>

## 📦 The awesome_notifications family

Every package of the family, and where each one runs:

| Package | Push | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| [`awesome_notifications`](https://pub.dev/packages/awesome_notifications) (the core) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 |🧪 |
| [`awesome_notifications_schedules`](https://pub.dev/packages/awesome_notifications_schedules) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | ❌ |
| `awesome_notifications_localizations` (this package) | 🔗 | ✅ | ✅ | ✅ | 🧪 | 🧪 | 🧪 |
| [`awesome_notifications_fcm`](https://pub.dev/packages/awesome_notifications_fcm) | ✅ | ✅ | ✅ | ✅ | ❌ | ❌ | 🧪 |
| [`awesome_notifications_wns`](https://pub.dev/packages/awesome_notifications_wns) | ✅ | ❌ | ❌ | ❌ | 🧪 | ❌ | ❌ |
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

Add this package together with `awesome_notifications` to your `pubspec.yaml`:

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.10
  awesome_notifications_localizations: ^1.0.0-dev.10
```

Initialize Awesome Notifications as usual (see the
[awesome_notifications](https://pub.dev/packages/awesome_notifications) docs).
Nothing else to configure.

<br>

## 🚀 Usage

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_localizations/awesome_notifications_localizations.dart';
```

### Choosing the language

Set the language your notifications should be shown in with `setLocalization`. It
takes a case-insensitive language code (e.g. `"en"`, `"pt-br"`, `"es"`). Pass
`null` to use the device's system language.

```dart
await AwesomeNotificationsLocalizations().setLocalization(languageCode: 'pt-br');
```

Read the language currently in use:

```dart
String currentLanguageCode =
    await AwesomeNotificationsLocalizations().getLocalization();
```

### Creating a translated notification

Create the notification as usual with `AwesomeNotifications().createNotification`,
and attach the translations through `extensions` with a `NotificationLocalizations`
holding a map keyed by language code. Each entry is a `NotificationLocalization`
with the translated content for that language. The notification is shown in the
current language; any field you don't translate keeps the default, and if the
current language isn't in the map the default content is used.

```dart
await AwesomeNotifications().createNotification(
  content: NotificationContent(
    id: 1,
    channelKey: 'basic_channel',
    title: 'This title is written in english',
    body: 'Now it is really easy to translate a notification content, '
        'including images and buttons!',
    summary: 'Awesome Notifications Translations',
    notificationLayout: NotificationLayout.BigPicture,
    bigPicture: 'asset://assets/images/awn-rocks-en.jpg',
    largeIcon: 'asset://assets/images/american.jpg',
    payload: {'uuid': 'user-profile-uuid'},
  ),
  actionButtons: [
    NotificationActionButton(key: 'AGREED1', label: 'I agree'),
    NotificationActionButton(key: 'AGREED2', label: 'I agree too'),
  ],
  extensions: [
    NotificationLocalizations({
      'pt-br': NotificationLocalization(
        title: 'Este título está escrito em português do Brasil!',
        body: 'Agora é muito fácil traduzir o conteúdo das notificações, '
            'incluindo imagens e botões!',
        summary: 'Traduções Awesome Notifications',
        bigPicture: 'asset://assets/images/awn-rocks-pt-br.jpg',
        largeIcon: 'asset://assets/images/brazilian.jpg',
        buttonLabels: {'AGREED1': 'Eu concordo!', 'AGREED2': 'Eu concordo também!'},
      ),
      'zh': NotificationLocalization(
        title: '这个标题是用中文写的',
        body: '现在，轻松翻译通知内容，包括图像和按钮！',
        bigPicture: 'asset://assets/images/awn-rocks-zh.jpg',
        largeIcon: 'asset://assets/images/chinese.jpg',
        buttonLabels: {'AGREED1': '我同意', 'AGREED2': '我也同意'},
      ),
      'ko': NotificationLocalization(
        title: '이 타이틀은 한국어로 작성되었습니다',
        body: '이제 이미지 및 버튼을 포함한 알림 콘텐츠를 쉽게 번역할 수 있습니다!',
        bigPicture: 'asset://assets/images/awn-rocks-ko.jpg',
        largeIcon: 'asset://assets/images/korean.jpg',
        buttonLabels: {'AGREED1': '동의합니다', 'AGREED2': '저도 동의합니다'},
      ),
    }),
  ],
);
```

> Notifications that don't need translation are created the same way, just
> without the `NotificationLocalizations` extension.

<br>

### `NotificationLocalization` fields

| Field          | Type                   | Description                                         |
| -------------- | ---------------------- | --------------------------------------------------- |
| `title`        | `String?`              | Translated title                                    |
| `body`         | `String?`              | Translated body                                     |
| `summary`      | `String?`              | Translated summary / subtitle                       |
| `largeIcon`    | `String?`              | Translated large icon (for images that hold text)   |
| `bigPicture`   | `String?`              | Translated big picture (for images that hold text)  |
| `buttonLabels` | `Map<String, String>?` | Translated action button labels, keyed by button key |

<br>

## 🔑 Localization keys

Instead of inlining the translated text, you can point to your app's own
string resources with `titleLocKey` / `bodyLocKey` (and arguments with
`titleLocArgs` / `bodyLocArgs`). The strings of the current language are used.

```dart
await AwesomeNotifications().createNotification(
  content: NotificationContent(
    id: 1,
    channelKey: 'basic_channel',
    titleLocKey: 'notification_title',
    bodyLocKey: 'notification_body',
    titleLocArgs: ['title'],
    bodyLocArgs: ['body'],
  ),
  extensions: [
    // optional per-language images / button labels
    NotificationLocalizations({/* ... */}),
  ],
);
```

Add the strings to your Android resource folders, e.g.
`android/app/src/main/res/values-pt-rBR/strings.xml`:

```xml
<resources>
    <string name="notification_title">Este %@ está em Português do Brasil</string>
</resources>
```

On iOS, add the same keys to `ios/Runner/pt-BR.lproj/Localizable.strings` (add
the language to the Runner project in Xcode so the file is bundled). The
`<language>-<REGION>.lproj` folder is tried first, then `<language>.lproj`:

```
"notification_title" = "Este %@ está em Português do Brasil";
```

On Windows, Linux and Web, add one JSON file per language to the folder
`awesome_notifications/strings/` of your app and declare it as an asset in
`pubspec.yaml`. They work like Android's `values*` folders: `pt-BR.json`
first, then `pt.json`, then `default.json`. The texts use the same
placeholders (`%@` / `%s`):

```yaml
flutter:
  assets:
    - awesome_notifications/strings/
```

```json
{ "notification_title": "Este %@ está em Português do Brasil" }
```

When both are present, the `localizations` map wins over the loc-key text for any
field it provides.

<br>

## 📱 Platform support

| Feature                                            | Android | iOS | macOS | Windows | Linux | Web |
| -------------------------------------------------- | :-----: | :-: | :---: | :-----: | :---: | :-: |
| Translated title / body / summary / images         |   ✅    | ✅  |  ✅   |   🧪    |  🧪   | 🧪  |
| Translated action button labels                    |   ✅    | ✅  |  ✅   |   🧪    |  🧪   | 🧪  |
| `titleLocKey` / `bodyLocKey` from string resources |   ✅    | ✅  |  ✅   |   🧪    |  🧪   | 🧪  |

✅ supported · 🧪 preview (implemented, still being validated) · ⏳ planned · ❌ not available on this platform

On macOS, add the strings to `macos/Runner/<language>.lproj/Localizable.strings`
just like on iOS. On Windows, Linux and Web, the strings come from the JSON assets
described in [Localization keys](#-localization-keys).

On Web, the language is kept by the browser (each browser profile has its own),
and the default is the browser's language. The browser shows the title, the body
and the images, with the translated button labels; it has no place for the
summary.

Where Android and iOS behave differently (a missing key, several
arguments), macOS follows iOS, and Windows, Linux and Web follow Android.

<br>

## 🔗 See also

- [awesome_notifications](https://pub.dev/packages/awesome_notifications) — the
  notifications plugin this package adds translations to.
