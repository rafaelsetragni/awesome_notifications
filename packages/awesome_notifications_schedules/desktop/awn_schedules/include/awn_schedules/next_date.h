#pragma once

#include <cstdint>

#if defined(_WIN32)
#define AWN_SCHEDULES_EXPORT __declspec(dllexport)
#else
#define AWN_SCHEDULES_EXPORT __attribute__((visibility("default")))
#endif

/// The next date of a schedule, for a presenter that repeats schedules itself
/// (NotificationPresenter::repeatsSchedules). A C function, so the core
/// plugin finds it at run time where this library is part of the app: also in
/// a helper process of the app's own executable that runs before `main`, so it
/// relies on no static object of this library.
///
/// `scheduleJson`: the `schedule` block, as JSON. The next date strictly after
/// `afterUtcSeconds` (seconds since the epoch) goes to `nextUtcSeconds`.
/// `utcOffset` answers the offset (seconds east of UTC) of a zone at an
/// instant; `isKnownZone` whether the zone exists. Answers 1 when there is a
/// next date, 0 when there is none (or the schedule is invalid).
extern "C" AWN_SCHEDULES_EXPORT int awn_schedules_next_date(
    const char* scheduleJson, int64_t afterUtcSeconds, const char* localZone,
    int64_t (*utcOffset)(const char* zone, int64_t utcSeconds), int (*isKnownZone)(const char* zone),
    int64_t* nextUtcSeconds);
