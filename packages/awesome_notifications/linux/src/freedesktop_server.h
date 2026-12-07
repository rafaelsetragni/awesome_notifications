#pragma once

#include <gio/gio.h>

#include <optional>
#include <set>
#include <string>

#include "awn/freedesktop.h"
#include "notification_keeper.h"

namespace awesome_notifications {

/// What the app and its keeper process both say to the notification server.
namespace freedesktop_server {

/// The server's capabilities, plus what its name tells; nullopt when no server
/// answers (also starts a D-Bus-activated server that is not running yet).
std::optional<std::set<std::string>> Capabilities(GDBusConnection* bus);

/// The parameters of a Notify call for `notification`, shown as `appId`
/// (replaces_id 0: the keeper sets it), and what the keeper needs to map its
/// activations back. Floating reference.
GVariant* NotifyParameters(const std::string& appId,
                           const awn::FreedesktopNotification& notification,
                           NotificationKeeper::Extras* extras);

}  // namespace freedesktop_server

}  // namespace awesome_notifications
