# Awesome Notifications — Monorepo

![Awesome Notifications](assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaelsetragni%2Fawesome_notifications%2Fmaster%2Fpackages%2Fawesome_notifications%2Fpubspec.yaml&query=%24.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications)
[![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml)
[![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg)](https://codecov.io/gh/rafaelsetragni/awesome_notifications)

Monorepo for the **Awesome Notifications** plugin family, managed with
[Melos](https://melos.invertase.dev) on top of Dart pub workspaces.

Awesome Notifications exists to make notifications simple: it works as a middleware
between your app and each platform's notification system, so the same call has the
same effect everywhere. The project was created and designed by
[Rafael Setragni](https://github.com/rafaelsetragni).

Starting with **1.0.0**, Awesome Notifications is split into a small **core** plus
opt-in **capability add-ons** that *decorate* the core — you depend only on what you use.

To help contribute to the project, please see the contribution rules in
[CONTRIBUTING.md](CONTRIBUTING.md).

## Packages

| Package | Role | Coverage |
|---|---|---|
| [`awesome_notifications`](packages/awesome_notifications) | **Core**: create / display / dismiss notifications, channels, images, action buttons, grouping, badge. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_schedules`](packages/awesome_notifications_schedules) | **Decorator**: schedule notifications by time interval or calendar date, once or repeating. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_schedules)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_localizations`](packages/awesome_notifications_localizations) | **Decorator**: show notifications in the user's language (per-language content + button labels). | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_localizations)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_chat`](packages/awesome_notifications_chat) | **Decorator**: chat / communication notifications (Android conversations, iOS communication notifications). | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_chat)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_media`](packages/awesome_notifications_media) | **Decorator**: the system's media controls (Android media notification, Now Playing, MPRIS, SMTC, Media Session). | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_media)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_calls`](packages/awesome_notifications_calls) | **Decorator**: the system's call UI (Android CallStyle + Telecom, iOS CallKit + VoIP pushes) and call notifications on desktop and Web. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_calls)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_live_activities`](packages/awesome_notifications_live_activities) | **Decorator**: live activities: iOS Live Activities (Lock Screen, Dynamic Island) with a widget it ships, Android 16 Live Updates, and progress notifications updated in place everywhere else. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_live_activities)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_fcm`](packages/awesome_notifications_fcm) | **Decorator**: Firebase Cloud Messaging — display pushes through the core, silent background data, FCM/APNs tokens, topics. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_fcm)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_unifiedpush`](packages/awesome_notifications_unifiedpush) | **Decorator**: Android and Linux push through UnifiedPush — the user's distributor, a Web Push subscription, end-to-end decryption, pushes displayed by the core. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_unifiedpush)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_wns`](packages/awesome_notifications_wns) | **Decorator**: Windows push through WNS (Windows App SDK) — the channel of your Azure app, pushes displayed by the core, raw data. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_wns)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_onesignal`](packages/awesome_notifications_onesignal) | **Decorator**: OneSignal pushes displayed by the core, next to the official `onesignal_flutter`, whose events keep firing. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_onesignal)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_braze`](packages/awesome_notifications_braze) | **Decorator**: Braze pushes displayed by the core, next to the official `braze_plugin`, whose events and analytics keep firing. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_braze)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_airship`](packages/awesome_notifications_airship) | **Decorator**: Airship pushes displayed by the core, next to the official `airship_flutter`, whose events, actions and analytics keep firing. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_airship)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |
| [`awesome_notifications_foreground_service`](packages/awesome_notifications_foreground_service) | **Feature**: Android foreground services shown as an awesome notification. | [![codecov](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_foreground_service)](https://codecov.io/gh/rafaelsetragni/awesome_notifications/flags) |

More capability add-ons (decorators of the core) are migrated in incrementally:
`_permissions` · `_progress`.

## Working in the monorepo

```sh
dart pub get                     # resolve the whole workspace at once
melos run analyze                # analyze every package
melos run test                   # run unit tests
melos run coverage --no-select   # run tests with coverage + print each package's %
```
