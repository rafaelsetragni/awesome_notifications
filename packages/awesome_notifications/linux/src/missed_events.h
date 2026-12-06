#pragma once

#include <filesystem>
#include <vector>

#include "awn/awesome_notifications.h"

namespace awesome_notifications {

/// The events of the app's notifications that happened while the app was
/// closed (silent and dismiss actions, scheduled notifications shown,
/// dismissals): the keeper keeps them in the app's data folder, and the app
/// takes them when it starts again.
namespace missed_events {

/// Adds `event` (the keeper, with no instance of the app running).
void Keep(const std::filesystem::path& directory,
          const awn::AwesomeNotifications::MissedEvent& event);
/// The kept events. They stay on disk until Delivered, so a run that quits
/// before delivering them hands them to the next one.
std::vector<awn::AwesomeNotifications::MissedEvent> Take(const std::filesystem::path& directory);
void Delivered(const std::filesystem::path& directory);

}  // namespace missed_events

}  // namespace awesome_notifications
