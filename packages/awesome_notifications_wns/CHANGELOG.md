## 1.0.0

* First stable version.
* Windows: the plugin builds with the current Visual Studio. C++/WinRT needs C++20, as the MSVC of Visual Studio 18 refuses the coroutines it used in C++17.

## 1.0.0-dev.11

* Windows: the plugin compiles, and work from other threads reaches the platform thread.
* README: shorter and clearer. Windows is supported; the Azure registration is multitenant.

## 1.0.0-dev.10

* Requires Flutter 3.44 (Dart 3.12) or later.
* First version (preview). Windows push notifications through the Windows Push Notification Services (WNS) of the Windows App SDK: the channel of your Azure app, pushes shown by the core, and raw data for the app.
* Idempotency: a push already received (the payload's `idempotencyKey`) creates no notification and emits no event again; the last 100 keys are kept across restarts.
