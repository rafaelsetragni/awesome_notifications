# <img src="https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/icons/awesome_notifications_schedules.png" width="40" height="40" align="top" alt=""> awesome_notifications_schedules

![Awesome Notifications](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/d6ae7863acbee85a8791e149324626181c8dcda4/assets/readme/awesome-notifications-banner.jpg)

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
[![Discord](https://img.shields.io/discord/888523488376279050.svg?style=for-the-badge&colorA=7289da&label=Chat%20on%20Discord)](https://discord.awesome-notifications.carda.me)

[![Open Source Love](https://badges.frapsoft.com/os/v1/open-source.svg?v=103)](#)
[![pub package](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fawesome_notifications_schedules&query=%24.versions%5B-1%3A%5D.version&label=pub&color=blue)](https://pub.dev/packages/awesome_notifications_schedules)
![Full tests workflow](https://github.com/rafaelsetragni/awesome_notifications/actions/workflows/dart.yml/badge.svg?branch=master)
![codecov badge](https://codecov.io/gh/rafaelsetragni/awesome_notifications/branch/development/graph/badge.svg?flag=awesome_notifications_schedules)

Notification scheduling for [awesome_notifications](https://pub.dev/packages/awesome_notifications).

Deliver notifications later, by a time interval or a calendar date, once or repeating: add
the schedule to the same `createNotification` call.

![A scheduled big picture notification on the iOS lock screen, in the app and in the Android notification shade](https://raw.githubusercontent.com/rafaelsetragni/awesome_notifications/675cc4c01382d53837619e94fd6c5274f31e2fb8/assets/readme/awesome-notifications-schedules.jpg)

*A big picture notification scheduled in the example app (center), delivered 10 seconds later
on the iOS lock screen (left) and in the Android notification shade (right).*

<br>

### **Key Features:**

* **Later, once or repeating:** by a time interval, a calendar date or a crontab expression.
* **One call:** the schedule goes in `extensions:` of `createNotification`.
* **Delivered with the app closed** on Android, iOS, macOS and Linux.
* **Pending schedules under control:** list, cancel and preview the next date.
* **Time zones** and daylight saving handled for you.

<br>

## 📦 The awesome_notifications family

This package works with the [awesome_notifications](https://pub.dev/packages/awesome_notifications) core. Every package of the family, and where each one runs, is in the core's [Platform support](https://pub.dev/packages/awesome_notifications#-platform-support).

<br>

## Getting started

```yaml
dependencies:
  awesome_notifications: ^1.0.0-dev.11
  awesome_notifications_schedules: ^1.0.0-dev.11
```

## Usage

Pass a `NotificationInterval` or a `NotificationCalendar` in `extensions:`:

```dart
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';

// Fire in 10 seconds.
await AwesomeNotifications().createNotification(
  content: NotificationContent(id: 1, channelKey: 'basic', title: 'Hi'),
  extensions: [
    NotificationInterval(interval: const Duration(seconds: 10), allowWhileIdle: true),
  ],
);

// Fire every day at 09:00.
await AwesomeNotifications().createNotification(
  content: NotificationContent(id: 2, channelKey: 'basic', title: 'Daily'),
  extensions: [
    NotificationCalendar(hour: 9, minute: 0, second: 0, repeats: true),
  ],
);
```

Manage pending schedules through `AwesomeNotificationsSchedules()`:

```dart
final schedules = AwesomeNotificationsSchedules();

await schedules.getNextDate(NotificationCalendar(hour: 9)); // preview next fire
await schedules.listScheduledNotifications();
await schedules.cancelSchedule(1);
await schedules.cancelAllSchedules();
```

See the `example/` app for a runnable, single‑file demo.

## 🌍 Time zones

Every schedule has a `timeZone` (an identifier such as `"America/Sao_Paulo"`,
`"Europe/London"`, `"GMT+01:00"` or `"UTC"`); without one, it uses the device's local time
zone. `AwesomeNotifications().getLocalTimeZoneIdentifier()` and `getUtcTimeZoneIdentifier()`
give you both.

* A UTC schedule fires at the same instant everywhere, unaffected by daylight saving.
* An offset (`"GMT-07:00"`) is unaffected by daylight saving.
* A region (`"Europe/Lisbon"`) follows its daylight saving rules: `NotificationCalendar(hour: 9)`
  stays at 9 o'clock local time all year.

```dart
// At an exact date
await AwesomeNotifications().createNotification(
  content: NotificationContent(id: 3, channelKey: 'basic', title: 'Just in time!'),
  extensions: [NotificationCalendar.fromDate(date: DateTime.now().add(const Duration(hours: 1)))],
);

// At second 0 of every minute, in the device's time zone
final localTimeZone = await AwesomeNotifications().getLocalTimeZoneIdentifier();
await AwesomeNotifications().createNotification(
  content: NotificationContent(id: 4, channelKey: 'basic', title: 'Every minute'),
  extensions: [NotificationCalendar(second: 0, timeZone: localTimeZone, repeats: true)],
);
```

## ⏰ Schedule precision

Systems may delay or skip schedules, mostly repeating ones, to save battery. When the time
matters:

* Categorize the notification: `NotificationCategory.Alarm`, `Reminder` or `Call`.
* Keep `preciseAlarm: true` (the default of the `NotificationInterval` and
  `NotificationCalendar` constructors; `NotificationCalendar.fromDate` defaults to `false`).
  On Android 12 and later it needs the exact alarms permission: add it to your
  `AndroidManifest.xml` and, on Android 14 and later (denied by default), request
  `NotificationPermission.PreciseAlarms` with `requestPermissionToSendNotifications`, or
  open the settings with `showAlarmPage()`.
* `allowWhileIdle: true` shows the notification even in the device's low-power idle mode.
* For sound in Do Not Disturb mode, use a critical channel (see the core's
  [Critical Alerts](https://pub.dev/packages/awesome_notifications#critical-alerts)).

The Android permissions, in `android/app/src/main/AndroidManifest.xml`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- Recreates the schedules after the device restarts -->
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <!-- Precise alarms -->
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
    <application>
        ...
    </application>
</manifest>
```

Notes:

1. Battery saving modes may delay or deny schedules, and some manufacturers (Xiaomi, Samsung
   and others) enable them for every new app. Ask your users to remove your app from battery
   optimization; see
   [Optimizing for Doze and App Standby](https://developer.android.com/training/monitoring-device-state/doze-standby).
2. iOS keeps up to 64 pending notifications per app; Android up to 500.
3. In debug mode, Android may erase the schedules when you close the app. To test schedules
   with the app closed, open it without the debugger.
4. If your app doesn't need precise schedules, set `preciseAlarm: false` and spare the
   battery.

## 🏗 Schedule structures

### NotificationInterval ("schedule" in Push data)

| Attribute      | Required | Description                                                                                       | Type     | Value Limits / Format                      | Default value         |
|----------------|----------|---------------------------------------------------------------------------------------------------|----------|--------------------------------------------|-----------------------|
| interval       | YES      | The time until the notification, and between repetitions (at least 60 seconds when repeating)     | Duration | Zero or positive (in pushes: seconds)      | -                     |
| allowWhileIdle | NO       | Displays the notification even when the device is in low-power idle mode                          | bool     | true or false                              | false                 |
| repeats        | NO       | Whether the notification repeats                                                                  | bool     | true or false                              | false                 |
| preciseAlarm   | NO       | Displays the notification at the exact time (Android 12+ needs the exact alarms permission)        | bool     | true or false                              | true                  |
| timeZone       | NO       | The time zone identifier of the schedule                                                          | String   | "America/Sao_Paulo", "GMT-08:00" or "UTC"  | the device's time zone |

### NotificationCalendar ("schedule" in Push data)

At least one date component is required. A component left `null` matches any value.

| Attribute      | Required | Description                                                       | Type   | Value Limits / Format                      | Default value         |
|----------------|----------|-------------------------------------------------------------------|--------|--------------------------------------------|-----------------------|
| era            | *YES     | The era (1 for AD, 0 for BC)                                      | int    | 0 - 99999                                  | -                     |
| year           | *YES     | The year                                                          | int    | 0 - 99999                                  | -                     |
| month          | *YES     | The month                                                         | int    | 1 - 12                                     | -                     |
| day            | *YES     | The day of the month                                              | int    | 1 - 31                                     | -                     |
| hour           | *YES     | The hour of the day                                               | int    | 0 - 23                                     | -                     |
| minute         | *YES     | The minute of the hour                                            | int    | 0 - 59                                     | -                     |
| second         | *YES     | The second of the minute                                          | int    | 0 - 59                                     | -                     |
| millisecond    | *YES     | The millisecond of the second                                     | int    | 0 - 999                                    | -                     |
| weekday        | *YES     | The day of the week                                               | int    | 1 - 7                                      | -                     |
| weekOfYear     | *YES     | The week of the year                                              | int    | 1 - 53                                     | -                     |
| allowWhileIdle | NO       | Displays the notification even when the device is in low-power idle mode | bool | true or false                         | false                 |
| repeats        | NO       | Whether the notification repeats                                  | bool   | true or false                              | false                 |
| preciseAlarm   | NO       | Displays the notification at the exact time                       | bool   | true or false                              | true (`fromDate`: false) |
| timeZone       | NO       | The time zone identifier of the schedule                          | String | "America/Sao_Paulo", "GMT-08:00" or "UTC"  | the device's time zone |

`weekOfMonth` is not available yet (it throws).

### NotificationAndroidCrontab ("schedule" in Push data)

A [Quartz cron expression](https://www.baeldung.com/cron-expressions)
(`<second> <minute> <hour> <day-of-month> <month> <day-of-week> <year>`), a list of precise
dates, or both: the earliest next date wins. `CronHelper` builds the common expressions.
Not available on iOS and macOS (it throws).

```dart
NotificationAndroidCrontab(
  crontabExpression: CronHelper().daily(referenceDateTime: DateTime(2026, 1, 1, 9)),
  repeats: true,
)
```

| Attribute          | Required | Description                                          | Type           | Default value          |
|--------------------|----------|------------------------------------------------------|----------------|------------------------|
| crontabExpression  | *YES     | The repetition rule, with seconds precision          | String         | -                      |
| preciseSchedules   | *YES     | Exact dates to deliver at (UTC)                      | List<DateTime> | -                      |
| initialDateTime    | NO       | No date before this one (UTC)                        | DateTime       | -                      |
| expirationDateTime | NO       | No date after this one (UTC)                         | DateTime       | -                      |
| repeats            | NO       | Whether the notification repeats                     | bool           | false                  |
| timeZone           | NO       | The time zone of the expression                      | String         | the device's time zone |

\* At least one of `crontabExpression` and `preciseSchedules`.

## Platform support

| Feature | Android | iOS | macOS | Windows | Linux | Web |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Interval and calendar schedules | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ |
| List / cancel / `getNextDate` | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ |
| Crontab schedules | ✅ | ❌ | ❌ | 🧪 | ✅ | ❌ |
| Delivered while the app is closed | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ |

✅ supported · 🧪 preview (implemented, still being validated) · ❌ not available on this platform

- **Web:** browsers have no API to schedule a local notification, and a page's timers stop
  when the tab closes; send a push from your server at the right time instead. There,
  `AwesomeNotificationsSchedules.isPlatformSupported` is `false`, the management calls
  answer "nothing scheduled" (no-op, an empty list, `null`) instead of throwing, and a
  `createNotification` carrying a schedule answers `false`, so the notification is never
  shown immediately by mistake.
- **Linux** has no system scheduler for notifications: the app shows its schedules while it
  runs, and a small background process (the app's own executable) while it is closed. That
  process starts again at login while there are schedules. A repeating schedule repeats for
  as long as it exists.
- Where Android and iOS behave differently, macOS follows iOS and Windows follows Android.
