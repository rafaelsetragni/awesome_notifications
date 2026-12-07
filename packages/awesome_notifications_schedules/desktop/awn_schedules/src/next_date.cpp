#include "awn_schedules/next_date.h"

#include "awn/json.h"
#include "awn_schedules/schedule_math.h"

extern "C" AWN_SCHEDULES_EXPORT int awn_schedules_next_date(
    const char* scheduleJson, int64_t afterUtcSeconds, const char* localZone,
    int64_t (*utcOffset)(const char* zone, int64_t utcSeconds), int (*isKnownZone)(const char* zone),
    int64_t* nextUtcSeconds) {
  if (scheduleJson == nullptr || nextUtcSeconds == nullptr) return 0;
  try {
    auto schedule = awn::Json::decode(scheduleJson);
    if (!schedule || !schedule->isMap()) return 0;
    awn_schedules::Zones zones;
    zones.local = localZone ? localZone : "";
    if (utcOffset) {
      zones.offsets = [utcOffset](const std::string& zone, awn::TimePoint utc) {
        return utcOffset(zone.c_str(), utc.time_since_epoch().count());
      };
    }
    if (isKnownZone) {
      zones.isKnown = [isKnownZone](const std::string& zone) {
        return isKnownZone(zone.c_str()) != 0;
      };
    }
    auto next = awn_schedules::ScheduleMath::nextDate(
        schedule->map(), awn::TimePoint{std::chrono::seconds(afterUtcSeconds)}, zones);
    if (!next) return 0;
    *nextUtcSeconds = std::chrono::duration_cast<std::chrono::seconds>(next->time_since_epoch())
                          .count();
    return 1;
  } catch (...) {
    return 0;
  }
}
