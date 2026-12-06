#pragma once

#include <optional>
#include <string>

#include "awn/platform.h"

namespace awesome_notifications {

/// The keeper process: the app's own executable started with
/// `--awn-notification-keeper <app id>`. This library's constructor runs it
/// instead of the app (no GTK, no Flutter), before `main`.
///
/// It owns `<app id>.NotificationKeeper` on the session bus and shows the
/// notifications of every running instance of the app through a
/// NotificationKeeper, so they stay on screen after the app quits (GNOME
/// Shell destroys the ones whose sender left the bus). It passes their
/// activations and closes to the instance that showed them; with no instance
/// running, an activation that brings the app forward starts it with
/// `--awn-launch=<LaunchArgs>` (and `--awn-launch-input=<typed text>`); the
/// other activations and the dismissals are kept for the app (missed_events.h).
/// It also shows the notifications pushed while the app is closed (`Push`, from
/// a push receiver such as awesome_notifications_unifiedpush's), checked
/// against the channels the app saved, and keeps their creation and display
/// for the app. It quits once no instance is running and no notification is
/// left.
namespace keeper {

inline constexpr const char* kObjectPath = "/me/carda/AwesomeNotifications/Keeper";
inline constexpr const char* kInterface = "me.carda.AwesomeNotifications.Keeper";

/// The keeper's bus name for `appId`, or empty where it can't have one.
std::string BusName(const std::string& appId);

/// Starts the keeper of `appId`, detached from the app (its own session).
bool Spawn(const std::string& appId);

/// The activation this process was started with by its keeper, if any.
std::optional<awn::Activation> LaunchActivation();

}  // namespace keeper

}  // namespace awesome_notifications
