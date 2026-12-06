#include "schedule_rules.h"

#include <dlfcn.h>

#include "awn/json.h"
#include "linux_platform.h"

namespace awesome_notifications {
namespace schedule_rules {

namespace {

using NextDateFunction = int (*)(const char*, int64_t, const char*, int64_t (*)(const char*, int64_t),
                                 int (*)(const char*), int64_t*);

int64_t UtcOffsetOf(const char* zone, int64_t utcSeconds) {
  return linux_platform::UtcOffset(zone, awn::TimePoint{std::chrono::seconds(utcSeconds)});
}

int IsKnownZone(const char* zone) { return linux_platform::IsKnownTimeZone(zone) ? 1 : 0; }

NextDateFunction Function() {
  // The scheduling package's library, already loaded with the app.
  static NextDateFunction function =
      reinterpret_cast<NextDateFunction>(dlsym(RTLD_DEFAULT, "awn_schedules_next_date"));
  return function;
}

}  // namespace

bool Repeats(const awn::Value& trigger) {
  return trigger.isMap() && awn::getBool(trigger.map(), "repeats").value_or(false);
}

std::optional<awn::TimePoint> NextDate(const awn::Value& trigger, awn::TimePoint after) {
  NextDateFunction function = Function();
  if (function == nullptr || !trigger.isMap()) return std::nullopt;
  std::string json = awn::Json::encode(trigger);
  std::string local = linux_platform::LocalTimeZone();
  int64_t next = 0;
  int64_t afterSeconds =
      std::chrono::duration_cast<std::chrono::seconds>(after.time_since_epoch()).count();
  if (!function(json.c_str(), afterSeconds, local.c_str(), &UtcOffsetOf, &IsKnownZone, &next))
    return std::nullopt;
  return awn::TimePoint{std::chrono::seconds(next)};
}

}  // namespace schedule_rules
}  // namespace awesome_notifications
