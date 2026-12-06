#pragma once

#include <cstdint>
#include <optional>
#include <set>
#include <string>

namespace awn_schedules {

/// A Quartz cron expression, as 0.12's Android CronExpression parsed it:
/// `<second> <minute> <hour> <day-of-month> <month> <day-of-week> [<year>]`,
/// with `*`, `?`, ranges, lists, increments, month and weekday names, `L`,
/// `L-n`, `W`, `LW`, `nL` and `n#k`. Weekdays run from 1 (Sunday) to 7.
class CronExpression {
 public:
  /// The expression, or nullopt where 0.12 threw a ParseException.
  /// `currentYear` sets the last year of `*` (100 years ahead, as Quartz).
  static std::optional<CronExpression> parse(const std::string& expression, int64_t currentYear);

  /// Whether the wall-clock day matches (weekday: 1 = Sunday).
  bool matchesDay(int64_t year, unsigned month, unsigned day, int weekday) const;

  const std::set<int>& seconds() const { return seconds_; }
  const std::set<int>& minutes() const { return minutes_; }
  const std::set<int>& hours() const { return hours_; }
  bool matchesYear(int64_t year) const { return years_.count(static_cast<int>(year)) > 0; }
  bool matchesMonth(unsigned month) const { return months_.count(static_cast<int>(month)) > 0; }
  /// The last year it can match, or nullopt when none.
  std::optional<int64_t> lastYear() const;

 private:
  enum Field { Second, Minute, Hour, DayOfMonth, Month, DayOfWeek, Year };

  bool store(const std::string& token, Field field);
  bool checkNext(const std::string& s, size_t i, int value, Field field);
  bool add(int start, int end, int increment, Field field);
  std::set<int>& set(Field field);

  std::set<int> seconds_, minutes_, hours_, daysOfMonth_, months_, daysOfWeek_, years_;
  bool noDayOfMonth_ = false;  // '?'
  bool noDayOfWeek_ = false;
  bool lastDayOfWeek_ = false;
  int nthDayOfWeek_ = 0;
  bool lastDayOfMonth_ = false;
  bool nearestWeekday_ = false;
  int lastDayOffset_ = 0;
  int maxYear_ = 0;
};

}  // namespace awn_schedules
