#include "awn/exception.h"
#include "awn_schedules/schedule_math.h"
#include "awn_test.h"

using namespace awn;
using namespace awn_schedules;

namespace {

/// Fixed offsets: UTC, São Paulo (UTC-3), New York in summer (UTC-4) and a
/// zone that leaves DST (-2h → -3h) at 2026-11-01 05:00 UTC.
int64_t offsetOf(const std::string& zone, TimePoint utc) {
  if (zone == "America/Sao_Paulo") return -3 * 3600;
  if (zone == "America/New_York") return -4 * 3600;
  if (zone == "Test/Dst") {
    return utc < *DateUtils::parseUtc("2026-11-01 05:00:00") ? -2 * 3600 : -3 * 3600;
  }
  return 0;
}

Zones zones(const std::string& local = "UTC") {
  return Zones{local, offsetOf, [](const std::string& zone) { return zone != "Nowhere/City"; }};
}

const TimePoint kFixed = *DateUtils::parseUtc("2026-07-05 08:30:00");  // a Sunday

ValueMap utc(ValueMap schedule) {
  if (!schedule.count("timeZone")) schedule["timeZone"] = "UTC";
  return schedule;
}

/// The next date as getNextDate answers it (wall clock + zone), or "null".
std::string next(const ValueMap& schedule, TimePoint from = kFixed) {
  auto date = ScheduleMath::nextDate(schedule, from, zones());
  return date ? ScheduleMath::describe(schedule, *date, zones()) : "null";
}

std::string validation(const ValueMap& schedule) {
  try {
    ScheduleMath::validate(schedule, zones());
    return "ok";
  } catch (const AwesomeNotificationsException& e) {
    return e.code() + ": " + e.what() + " (" + e.details() + ")";
  }
}

}  // namespace

// MARK: - Type, by the keys present (0.12 getScheduleModelFromMap)

TEST(KindIsDecidedByTheKeysPresent) {
  EXPECT_TRUE(ScheduleMath::kindOf({}) == ScheduleMath::Kind::None);
  EXPECT_TRUE(ScheduleMath::kindOf({{"timeZone", "UTC"}}) == ScheduleMath::Kind::None);
  EXPECT_TRUE(ScheduleMath::kindOf({{"interval", 60}}) == ScheduleMath::Kind::Interval);
  // A Dart calendar sends every component key, null ones too.
  EXPECT_TRUE(ScheduleMath::kindOf({{"hour", nullptr}}) == ScheduleMath::Kind::Calendar);
  EXPECT_TRUE(ScheduleMath::kindOf({{"crontabExpression", "* * * * * ? *"}}) ==
              ScheduleMath::Kind::Crontab);
}

// MARK: - Validation (0.12 rules and messages)

TEST(CalendarValidation) {
  EXPECT_EQ(validation({{"hour", nullptr}, {"minute", nullptr}}),
            std::string("INVALID_ARGUMENTS: At least one time condition is required "
                        "(arguments.invalid.notificationCalendar)"));
  EXPECT_EQ(validation({{"hour", 24}}),
            std::string("INVALID_ARGUMENTS: The time conditions are invalid "
                        "(arguments.invalid.notificationCalendar)"));
  EXPECT_EQ(validation({{"weekday", 8}}),
            std::string("INVALID_ARGUMENTS: The time conditions are invalid "
                        "(arguments.invalid.notificationCalendar)"));
  EXPECT_EQ(validation({{"hour", 9}}), std::string("ok"));
}

TEST(IntervalValidation) {
  EXPECT_EQ(validation({{"interval", 0}}),
            std::string("INVALID_ARGUMENTS: Interval is required and must be greater than 5 "
                        "(arguments.invalid.notificationInterval.interval)"));
  EXPECT_EQ(validation({{"interval", 30}, {"repeats", true}}),
            std::string("INVALID_ARGUMENTS: time interval must be at least 60 if repeating "
                        "(arguments.invalid.notificationInterval.interval)"));
  EXPECT_EQ(validation({{"interval", 60}, {"repeats", true}}), std::string("ok"));
  EXPECT_EQ(validation({{"interval", 5}}), std::string("ok"));
}

// MARK: - Next date (the compat suite's 0.12 Android table)

TEST(IntervalIsTheReferencePlusTheInterval) {
  EXPECT_EQ(next(utc({{"interval", 90}})), std::string("2026-07-05 08:31:30 UTC"));
  // Answered in UTC whatever the schedule's zone (0.12 kept the reference's).
  EXPECT_EQ(next({{"interval", 90}, {"timeZone", "America/Sao_Paulo"}}),
            std::string("2026-07-05 08:31:30 UTC"));
}

TEST(CalendarAnswersTheWallClockOfItsZone) {
  EXPECT_EQ(next(utc({{"hour", 9}, {"minute", 0}, {"second", 0}})),
            std::string("2026-07-05 09:00:00 UTC"));
  EXPECT_EQ(next({{"hour", 9}, {"minute", 0}, {"second", 0}, {"timeZone", "America/Sao_Paulo"}}),
            std::string("2026-07-05 09:00:00 America/Sao_Paulo"));
  EXPECT_EQ(next({{"hour", 9}, {"minute", 0}, {"second", 0}, {"timeZone", "America/New_York"}}),
            std::string("2026-07-05 09:00:00 America/New_York"));
}

TEST(FreeComponentsAreCronWildcards) {
  EXPECT_EQ(next(utc({{"hour", 9}})), std::string("2026-07-05 09:00:00 UTC"));
  // A free second still matches one second after the reference.
  EXPECT_EQ(next(utc({{"minute", 30}})), std::string("2026-07-05 08:30:01 UTC"));
  EXPECT_EQ(next(utc({{"second", 15}})), std::string("2026-07-05 08:30:15 UTC"));
  EXPECT_EQ(next(utc({{"day", 10}})), std::string("2026-07-10 00:00:00 UTC"));
  EXPECT_EQ(next(utc({{"month", 9}})), std::string("2026-09-01 00:00:00 UTC"));
  EXPECT_EQ(next(utc({{"hour", 9}, {"minute", 15}})), std::string("2026-07-05 09:15:00 UTC"));
}

TEST(NextDateIsStrictlyAfterTheReference) {
  EXPECT_EQ(next(utc({{"hour", 8}, {"minute", 30}, {"second", 0}})),
            std::string("2026-07-06 08:30:00 UTC"));
}

TEST(WeekdayIsIsoAndWinsOverTheDay) {
  EXPECT_EQ(next(utc({{"weekday", 1}, {"hour", 10}})), std::string("2026-07-06 10:00:00 UTC"));
  EXPECT_EQ(next(utc({{"weekday", 7}, {"hour", 10}})), std::string("2026-07-05 10:00:00 UTC"));
  // weekOfYear is ignored, like 0.12 (only the weekday counts).
  EXPECT_EQ(next(utc({{"weekOfYear", 28}, {"weekday", 3}})),
            std::string("2026-07-08 00:00:00 UTC"));
  // The day of the month is "?" when a weekday is given.
  EXPECT_EQ(next(utc({{"day", 20}, {"weekday", 1}, {"hour", 10}})),
            std::string("2026-07-06 10:00:00 UTC"));
}

TEST(PastAndFutureDates) {
  EXPECT_EQ(next(utc({{"year", 2020}, {"month", 1}, {"day", 1}, {"hour", 0}})),
            std::string("null"));
  EXPECT_EQ(next(utc({{"year", 2027}, {"month", 2}, {"day", 1}, {"hour", 8}})),
            std::string("2027-02-01 08:00:00 UTC"));
  EXPECT_EQ(next(utc({{"month", 2}, {"day", 29}, {"hour", 12}})),
            std::string("2028-02-29 12:00:00 UTC"));
}

TEST(OutOfRangeComponentsNeverMatch) {
  EXPECT_EQ(next(utc({{"hour", 24}})), std::string("null"));
}

TEST(UnknownZoneFailsLike012) {
  try {
    ScheduleMath::nextDate({{"hour", 9}, {"timeZone", "Nowhere/City"}}, kFixed, zones());
    EXPECT_TRUE(false);
  } catch (const AwesomeNotificationsException& e) {
    EXPECT_EQ(e.details(), std::string("arguments.invalid.notificationCalendar.timeZone"));
  }
}

TEST(FixedOffsetZones) {
  EXPECT_EQ(next({{"hour", 9}, {"minute", 0}, {"second", 0}, {"timeZone", "-03:00"}}),
            std::string("2026-07-05 09:00:00 GMT-03:00"));
}

TEST(CalendarFollowsDstChanges) {
  ValueMap nine{{"hour", 9}, {"minute", 0}, {"second", 0}, {"timeZone", "Test/Dst"}};
  auto a = ScheduleMath::nextDate(nine, *DateUtils::parseUtc("2026-10-31 12:00:00"), zones());
  EXPECT_EQ(DateUtils::formatUtc(*a), std::string("2026-11-01 12:00:00"));  // -3h by then
  auto b = ScheduleMath::nextDate(nine, *DateUtils::parseUtc("2026-10-30 12:00:00"), zones());
  EXPECT_EQ(DateUtils::formatUtc(*b), std::string("2026-10-31 11:00:00"));  // still -2h
}

TEST(DefaultZoneAppliesWithoutTimeZone) {
  auto date = ScheduleMath::nextDate({{"hour", 9}, {"minute", 0}, {"second", 0}}, kFixed,
                                     zones("America/Sao_Paulo"));
  EXPECT_EQ(DateUtils::formatUtc(*date), std::string("2026-07-05 12:00:00"));
}

TEST(NextDatesListsRepeatsUpToLimitAndHorizon) {
  ValueMap daily = utc({{"hour", 9}, {"minute", 0}, {"second", 0}, {"repeats", true}});
  auto dates = ScheduleMath::nextDates(daily, kFixed, 3, kFixed + std::chrono::hours(24 * 30),
                                       zones());
  EXPECT_EQ(dates.size(), size_t(3));
  EXPECT_EQ(DateUtils::formatUtc(dates[2]), std::string("2026-07-07 09:00:00"));

  auto capped = ScheduleMath::nextDates(daily, kFixed, 10, kFixed + std::chrono::hours(30),
                                        zones());
  EXPECT_EQ(capped.size(), size_t(2));

  auto once = ScheduleMath::nextDates(utc({{"interval", 60}}), kFixed, 10,
                                      kFixed + std::chrono::hours(1), zones());
  EXPECT_EQ(once.size(), size_t(1));
}

TEST(NormalizedIsThe012StoredShape) {
  ValueMap calendar{{"hour", 9}, {"minute", nullptr}, {"weekday", 1}, {"repeats", true}};
  ValueMap stored = ScheduleMath::normalized(calendar, zones("America/Sao_Paulo"));
  EXPECT_EQ(getString(stored, "timeZone").value_or(""), std::string("America/Sao_Paulo"));
  EXPECT_EQ(getInt(stored, "hour").value_or(-1), 9);
  EXPECT_EQ(getInt(stored, "weekday").value_or(-1), 1);
  EXPECT_FALSE(stored.count("minute") > 0);
  EXPECT_EQ(getBool(stored, "repeats").value_or(false), true);
  EXPECT_EQ(getBool(stored, "allowWhileIdle").value_or(true), false);
  EXPECT_EQ(getInt(stored, "delayTolerance").value_or(-1), 0);
}

int main() { return awn_test::runAll(); }

// MARK: - Crontab (0.12 NotificationAndroidCrontab, Quartz CronExpression)

namespace {
ValueMap cron(const std::string& expression, ValueMap extra = {}) {
  ValueMap schedule = utc({{"crontabExpression", expression}});
  for (auto& [key, value] : extra) schedule[key] = value;
  return schedule;
}
}  // namespace

TEST(CrontabFactoriesOf012) {
  // kFixed is Sunday 2026-07-05 08:30:00 UTC.
  EXPECT_EQ(next(cron("0 30 15 * * ? *")), std::string("2026-07-05 15:30:00 UTC"));      // daily
  EXPECT_EQ(next(cron("0 30 15 ? * TUE *")), std::string("2026-07-07 15:30:00 UTC"));    // weekly
  EXPECT_EQ(next(cron("0 0 9 ? * MON-FRI *")), std::string("2026-07-06 09:00:00 UTC"));  // workweek
  EXPECT_EQ(next(cron("0 0 9 ? * SAT,SUN *")), std::string("2026-07-05 09:00:00 UTC"));  // weekend
  EXPECT_EQ(next(cron("10 * * * * ? *")), std::string("2026-07-05 08:30:10 UTC"));       // minutely
  EXPECT_EQ(next(cron("0 45 * * * ? *")), std::string("2026-07-05 08:45:00 UTC"));       // hourly
  EXPECT_EQ(next(cron("0 0 10 15 * ? *")), std::string("2026-07-15 10:00:00 UTC"));      // monthly
  EXPECT_EQ(next(cron("0 0 7 25 12 ? *")), std::string("2026-12-25 07:00:00 UTC"));      // yearly
  EXPECT_EQ(next(cron("0 0 9 1 1 ? 2027")), std::string("2027-01-01 09:00:00 UTC"));     // atDate
  EXPECT_EQ(next(cron("0 0 9 1 1 ? 2020")), std::string("null"));
}

TEST(CrontabSpecialCharacters) {
  EXPECT_EQ(next(cron("0 */15 * * * ?")), std::string("2026-07-05 08:45:00 UTC"));
  EXPECT_EQ(next(cron("0 5/20 * * * ?")), std::string("2026-07-05 08:45:00 UTC"));
  EXPECT_EQ(next(cron("0 0 22-2 * * ?")), std::string("2026-07-05 22:00:00 UTC"));  // wraps
  EXPECT_EQ(next(cron("0 0 12 ? jul,aug sun")), std::string("2026-07-05 12:00:00 UTC"));
  EXPECT_EQ(next(cron("0 0 12 L * ?")), std::string("2026-07-31 12:00:00 UTC"));
  EXPECT_EQ(next(cron("0 0 12 L-2 * ?")), std::string("2026-07-29 12:00:00 UTC"));
  // 2026-10-31 is a Saturday: the last weekday is Friday the 30th.
  EXPECT_EQ(next(cron("0 0 12 LW * ?"), *DateUtils::parseUtc("2026-10-01 00:00:00")),
            std::string("2026-10-30 12:00:00 UTC"));
  // 2026-08-01 is a Saturday: the nearest weekday in August is Monday the 3rd.
  EXPECT_EQ(next(cron("0 0 12 1W * ?")), std::string("2026-08-03 12:00:00 UTC"));
  EXPECT_EQ(next(cron("0 0 12 ? * 6L")), std::string("2026-07-31 12:00:00 UTC"));   // last Friday
  EXPECT_EQ(next(cron("0 0 12 ? * 2#1")), std::string("2026-07-06 12:00:00 UTC"));   // 1st Monday
  EXPECT_EQ(next(cron("0 0 12 ? * MON#2")), std::string("2026-07-13 12:00:00 UTC"));
  EXPECT_EQ(next(cron("0 0 12 ? * L")), std::string("2026-07-11 12:00:00 UTC"));     // Saturday
}

TEST(CrontabInvalidExpressionsAre012ParseErrors) {
  const std::string invalid =
      "INVALID_ARGUMENTS: Schedule cron expression is invalid "
      "(arguments.invalid.crontabExpression)";
  for (const char* expression :
       {"0 0 12 * * MON", "0 0 12 ? * ?", "0 0 12 * *", "60 * * * * ?", "0 0 24 * * ?",
        "0 0 12 ? * 8", "0 0 12 ? * MON#6", "0 0 12 L,5 * ?", "0 0 12 32 * ?", "0 0 12 ? FOO *",
        "a b c d e f", "0 0 12 ? * MON#1,TUE#2"}) {
    EXPECT_EQ(validation(cron(expression)), invalid);
  }
  EXPECT_EQ(validation(cron("0 30 15 * * ? *")), std::string("ok"));
  EXPECT_EQ(validation(cron("0 0 12 ? * MON-FRI")), std::string("ok"));
}

TEST(CrontabValidationOf012) {
  EXPECT_EQ(validation(utc({{"crontabExpression", Value()}, {"preciseSchedules", Value()}})),
            std::string("INVALID_ARGUMENTS: At least one schedule parameter is required "
                        "(arguments.required)"));
  EXPECT_EQ(validation(cron("0 0 9 * * ?", {{"initialDateTime", "2026-07-10 00:00:00"},
                                            {"expirationDateTime", "2026-07-01 00:00:00"}})),
            std::string("INVALID_ARGUMENTS: Expiration date must be greater than initial date "
                        "(arguments.invalid.periodOrder)"));
}

TEST(CrontabFollowsItsTimeZone) {
  ValueMap saoPaulo = cron("0 0 9 * * ? *", {{"timeZone", "America/Sao_Paulo"}});
  EXPECT_EQ(next(saoPaulo), std::string("2026-07-05 09:00:00 America/Sao_Paulo"));
  auto date = ScheduleMath::nextDate(saoPaulo, kFixed, zones());
  EXPECT_EQ(DateUtils::formatUtc(*date), std::string("2026-07-05 12:00:00"));
}

TEST(CrontabPreciseSchedulesInitialAndExpiration) {
  ValueList precise{"2026-07-05 10:00:00", "2026-07-05 09:00:00", "2026-07-05 08:00:00"};
  EXPECT_EQ(next(utc({{"preciseSchedules", precise}})), std::string("2026-07-05 09:00:00 UTC"));
  // The earliest of the precise dates and the expression.
  EXPECT_EQ(next(cron("0 30 15 * * ? *", {{"preciseSchedules", precise}})),
            std::string("2026-07-05 09:00:00 UTC"));
  EXPECT_EQ(next(cron("0 45 8 * * ? *", {{"preciseSchedules", precise}})),
            std::string("2026-07-05 08:45:00 UTC"));
  // Not before the initial date (which itself counts).
  EXPECT_EQ(next(cron("0 30 15 * * ? *", {{"initialDateTime", "2026-07-10 00:00:00"}})),
            std::string("2026-07-10 15:30:00 UTC"));
  EXPECT_EQ(next(cron("0 30 15 * * ? *", {{"initialDateTime", "2026-07-10 15:30:00"}})),
            std::string("2026-07-10 15:30:00 UTC"));
  EXPECT_EQ(next(utc({{"preciseSchedules", precise}, {"initialDateTime", "2026-07-05 09:30:00"}})),
            std::string("2026-07-05 10:00:00 UTC"));
  // Nothing after the expiration date.
  EXPECT_EQ(next(cron("0 30 15 * * ? *", {{"expirationDateTime", "2026-07-05 12:00:00"}})),
            std::string("null"));
  EXPECT_EQ(next(cron("0 30 15 * * ? *", {{"expirationDateTime", "2026-07-05 08:00:00"}})),
            std::string("null"));
}

TEST(RepeatingCrontabGoesOn) {
  ValueMap daily = cron("0 0 9 * * ? *", {{"repeats", true}});
  auto dates = ScheduleMath::nextDates(daily, kFixed, 3, kFixed + std::chrono::hours(24 * 30),
                                       zones());
  EXPECT_EQ(dates.size(), size_t(3));
  EXPECT_EQ(DateUtils::formatUtc(dates[2]), std::string("2026-07-07 09:00:00"));
}
