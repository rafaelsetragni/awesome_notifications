#pragma once

namespace awesome_notifications_unifiedpush {

/// The push receiver: the app's own executable started by the session bus
/// with `--awn-unifiedpush-receiver <app id>` (the Exec of the app's D-Bus
/// service file) for a call of the distributor while the app is closed. This
/// library's constructor runs it instead of the app, before `main`: no window,
/// no Flutter.
///
/// It owns the app id on the session bus (the app takes it over when it
/// starts) and answers the distributor as the app would:
///  - a notification pushed (a JSON with `content`, not `isSilentData`) is
///    decrypted here and shown by the app's notification keeper process,
///    which keeps its creation and display for the app;
///  - every other call (a data message, a new endpoint, the unregistration)
///    waits in the inbox (push_inbox.h) for the app's next start, as on
///    Android, where the data message reaches `onMessage`.
/// It quits once idle.
inline constexpr const char* kReceiverFlag = "--awn-unifiedpush-receiver";

}  // namespace awesome_notifications_unifiedpush
