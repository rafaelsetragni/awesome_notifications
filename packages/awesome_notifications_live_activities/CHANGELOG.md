## 1.0.0-dev.8

* Depends on `awesome_notifications: ^1.0.0-dev.8`.

## 1.0.0-dev.7

* Depends on `awesome_notifications: ^1.0.0-dev.7`.

## 1.0.0-dev.6

* Depends on `awesome_notifications: ^1.0.0-dev.6`, with the core APIs of 0.12.1 that were missing: the badge, channel removal, permissions and settings pages, display rules.

## 1.0.0-dev.5

* Depends on `awesome_notifications: ^1.0.0-dev.5`, which shows notifications on the web.

## 1.0.0-dev.4

* The pub.dev screenshot is square, so the search thumbnail shows it whole.
* Depends on `awesome_notifications: ^1.0.0-dev.4`.

## 1.0.0-dev.3

* pub.dev shows a screenshot of the final notification on iOS and on Android.
* Depends on `awesome_notifications: ^1.0.0-dev.3`, compatible with WebAssembly.
* The README opens with the key features and the whole package family.
* Code formatted for the current Dart formatter, with no analyzer warnings.

## 1.0.0-dev.2

* Depends on `awesome_notifications: ^1.0.0-dev.2`, with the event delivery fixes below.
* The README shows the example app's icon, the community badges and a showcase image from real devices; its images load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev.1

* Depends on `awesome_notifications: ^1.0.0-dev.1`.
* The README images (banner and screenshots) load from a fixed commit, so they show on pub.dev.

## 1.0.0-dev

* Live activities package (in development).
* `LiveActivityLayout.versus`: a scoreboard layout (two sides with their images, the
  short text and the clock between them, the latest play below).
* `customLayout`: the app's own layout (an Android layout resource filled by view id; on
  iOS the app's own widget, reusing the package's public views).
* `androidLiveUpdate`: on Android 16+, a Live Update (default) or the package's own
  layout.
