#pragma once

#include <optional>

#include "awn/date_utils.h"
#include "awn/value.h"

namespace awesome_notifications {

/// The next occurrence of a repeating schedule (BuiltNotification::trigger),
/// from the scheduling package (awesome_notifications_schedules) when it is
/// part of the app: its `awn_schedules_next_date`, found at run time, so the
/// app and its keeper process repeat a schedule for as long as it exists.
namespace schedule_rules {

/// Whether `trigger` is a schedule that repeats.
bool Repeats(const awn::Value& trigger);

/// Its next date strictly after `after`; nullopt when it has none (or the
/// scheduling package isn't part of the app).
std::optional<awn::TimePoint> NextDate(const awn::Value& trigger, awn::TimePoint after);

}  // namespace schedule_rules

}  // namespace awesome_notifications
