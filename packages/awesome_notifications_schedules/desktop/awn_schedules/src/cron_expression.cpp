#include "awn_schedules/cron_expression.h"

#include <algorithm>
#include <cctype>
#include <vector>

#include "awn/date_utils.h"

namespace awn_schedules {

namespace {

// Quartz's markers, kept in the sets as it kept them.
constexpr int kAll = 99;     // '*'
constexpr int kNoSpec = 98;  // '?'

/// The month (1-12) or weekday (1 = Sunday) of a three-letter name, else -1.
/// No static objects: the keeper process uses this library before its static
/// constructors run.
int nameValue(const std::string& name, bool weekday) {
  static constexpr const char* kMonths[] = {"JAN", "FEB", "MAR", "APR", "MAY", "JUN",
                                            "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"};
  static constexpr const char* kWeekdays[] = {"SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"};
  const char* const* names = weekday ? kWeekdays : kMonths;
  int count = weekday ? 7 : 12;
  for (int i = 0; i < count; ++i)
    if (name == names[i]) return i + 1;
  return -1;
}

bool isDigit(char c) { return c >= '0' && c <= '9'; }

/// Java's Integer.parseInt of the whole of `text`.
std::optional<int> parseInt(const std::string& text) {
  if (text.empty() || text.size() > 9) return std::nullopt;
  size_t i = text[0] == '-' || text[0] == '+' ? 1 : 0;
  if (i == text.size()) return std::nullopt;
  int value = 0;
  for (; i < text.size(); ++i) {
    if (!isDigit(text[i])) return std::nullopt;
    value = value * 10 + (text[i] - '0');
  }
  return text[0] == '-' ? -value : value;
}

/// Quartz getValue: `prefix` followed by the digits at `i`; `i` moves past them.
int digitsAfter(int prefix, const std::string& s, size_t& i) {
  std::string number = std::to_string(prefix);
  while (i < s.size() && isDigit(s[i])) number += s[i++];
  return parseInt(number).value_or(0);
}

/// Quartz checkIncrementRange.
bool incrementInRange(int increment, int field) {
  switch (field) {
    case 0:
    case 1:
      return increment <= 59;
    case 2:
      return increment <= 23;
    case 3:
      return increment <= 31;
    case 5:
      return increment <= 7;
    case 4:
      return increment <= 12;
    default:
      return true;
  }
}

unsigned daysInMonth(int64_t year, unsigned month) {
  static const unsigned kDays[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
  bool leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
  return month == 2 && leap ? 29 : kDays[month - 1];
}

/// Quartz weekday (1 = Sunday) of a civil date.
int weekdayOf(int64_t year, unsigned month, unsigned day) {
  int64_t days = awn::DateUtils::daysFromCivil(year, month, day);
  int64_t mod = ((days % 7) + 7) % 7;  // 0 = Thursday
  return static_cast<int>((mod + 4) % 7) + 1;
}

int firstValue(const std::set<int>& set) {
  for (int value : set)
    if (value != kAll && value != kNoSpec) return value;
  return 0;
}

}  // namespace

std::set<int>& CronExpression::set(Field field) {
  switch (field) {
    case Second:
      return seconds_;
    case Minute:
      return minutes_;
    case Hour:
      return hours_;
    case DayOfMonth:
      return daysOfMonth_;
    case Month:
      return months_;
    case DayOfWeek:
      return daysOfWeek_;
    case Year:
    default:
      return years_;
  }
}

std::optional<CronExpression> CronExpression::parse(const std::string& expression,
                                                    int64_t currentYear) {
  CronExpression cron;
  cron.maxYear_ = static_cast<int>(currentYear + 100);
  std::string upper = expression;
  std::transform(upper.begin(), upper.end(), upper.begin(),
                 [](unsigned char c) { return static_cast<char>(std::toupper(c)); });

  std::vector<std::string> fields;
  std::string current;
  for (char c : upper) {
    if (c == ' ' || c == '\t') {
      if (!current.empty()) fields.push_back(current);
      current.clear();
    } else {
      current += c;
    }
  }
  if (!current.empty()) fields.push_back(current);

  int field = Second;
  // Quartz reads up to the year and ignores what follows.
  for (size_t f = 0; f < fields.size() && field <= Year; ++f, ++field) {
    const std::string& expr = fields[f];
    bool hasL = expr.find('L') != std::string::npos;
    bool hasComma = expr.find(',') != std::string::npos;
    if ((field == DayOfMonth || field == DayOfWeek) && hasL && expr.size() > 1 && hasComma)
      return std::nullopt;
    auto hash = expr.find('#');
    if (field == DayOfWeek && hash != std::string::npos &&
        expr.find('#', hash + 1) != std::string::npos)
      return std::nullopt;
    size_t start = 0;
    while (start <= expr.size()) {
      size_t comma = expr.find(',', start);
      std::string token =
          expr.substr(start, comma == std::string::npos ? std::string::npos : comma - start);
      if (!token.empty() && !cron.store(token, static_cast<Field>(field))) return std::nullopt;
      if (comma == std::string::npos) break;
      start = comma + 1;
    }
  }
  if (field <= DayOfWeek) return std::nullopt;  // unexpected end of expression
  if (field <= Year && !cron.store("*", Year)) return std::nullopt;

  // Exactly one of day-of-month and day-of-week is '?'.
  bool dayOfMonthSpec = !cron.daysOfMonth_.count(kNoSpec);
  bool dayOfWeekSpec = !cron.daysOfWeek_.count(kNoSpec);
  if (dayOfMonthSpec == dayOfWeekSpec) return std::nullopt;
  cron.noDayOfMonth_ = !dayOfMonthSpec;
  cron.noDayOfWeek_ = !dayOfWeekSpec;
  return cron;
}

/// Quartz storeExpressionVals (what it reads past the value is ignored).
bool CronExpression::store(const std::string& s, Field field) {
  size_t i = 0;
  if (i >= s.size()) return true;
  char c = s[i];

  bool lastDayForm = s == "L" || s == "LW";
  if (!lastDayForm && s.size() >= 2 && s[0] == 'L' && s[1] == '-') {
    size_t j = 2;
    while (j < s.size() && isDigit(s[j])) ++j;
    if (j < s.size() && s[j] == 'W') ++j;
    lastDayForm = j == s.size();
  }
  if (c >= 'A' && c <= 'Z' && !lastDayForm) {
    if (s.size() < i + 3) return false;
    std::string name = s.substr(i, 3);
    int start = -1, end = -1;
    if (field == Month) {
      start = nameValue(name, false);
      if (start < 0) return false;
      if (s.size() > i + 3 && s[i + 3] == '-') {
        i += 4;
        if (s.size() < i + 3) return false;
        end = nameValue(s.substr(i, 3), false);
        if (end < 0) return false;
      }
    } else if (field == DayOfWeek) {
      start = nameValue(name, true);
      if (start < 0) return false;
      if (s.size() > i + 3) {
        c = s[i + 3];
        if (c == '-') {
          i += 4;
          if (s.size() < i + 3) return false;
          end = nameValue(s.substr(i, 3), true);
          if (end < 0) return false;
        } else if (c == '#') {
          auto nth = parseInt(s.substr(i + 4));
          if (!nth || *nth < 1 || *nth > 5) return false;
          nthDayOfWeek_ = *nth;
        } else if (c == 'L') {
          lastDayOfWeek_ = true;
        }
      }
    } else {
      return false;
    }
    return add(start, end, end != -1 ? 1 : 0, field);
  }

  if (c == '?') {
    ++i;
    if (i + 1 < s.size() && s[i] != ' ' && s[i + 1] != '\t') return false;
    if (field != DayOfWeek && field != DayOfMonth) return false;
    if (field == DayOfWeek && !lastDayOfMonth_ &&
        (daysOfMonth_.empty() || *daysOfMonth_.rbegin() == kNoSpec))
      return false;
    return add(kNoSpec, -1, 0, field);
  }

  if (c == '*' || c == '/') {
    if (c == '*' && i + 1 >= s.size()) return add(kAll, -1, 0, field);
    if (c == '/' && (i + 1 >= s.size() || s[i + 1] == ' ' || s[i + 1] == '\t')) return false;
    if (c == '*') ++i;
    int increment = 1;
    if (s[i] == '/') {
      ++i;
      if (i >= s.size()) return false;
      size_t j = i;
      while (j < s.size() && isDigit(s[j])) ++j;
      auto value = parseInt(s.substr(i, j - i));
      if (!value) return false;
      increment = *value;
      if (!incrementInRange(increment, field)) return false;
    }
    return add(kAll, -1, increment, field);
  }

  if (c == 'L') {
    ++i;
    if (field == DayOfMonth) lastDayOfMonth_ = true;
    if (field == DayOfWeek && !add(7, 7, 0, field)) return false;
    if (field == DayOfMonth && s.size() > i) {
      if (s[i] == '-') {
        size_t j = i + 1;
        lastDayOffset_ = digitsAfter(0, s, j);
        if (lastDayOffset_ > 30) return false;
        i = j;
      }
      if (s.size() > i && s[i] == 'W') nearestWeekday_ = true;
    }
    return true;
  }

  if (isDigit(c)) {
    size_t j = i;
    int value = digitsAfter(0, s, j);
    return checkNext(s, j, value, field);
  }
  return false;
}

/// Quartz checkNext: what follows a number.
bool CronExpression::checkNext(const std::string& s, size_t i, int value, Field field) {
  if (i >= s.size()) return add(value, -1, -1, field);
  char c = s[i];
  if (c == 'L') {
    if (field != DayOfWeek || value < 1 || value > 7) return false;
    lastDayOfWeek_ = true;
    set(field).insert(value);
    return true;
  }
  if (c == 'W') {
    if (field != DayOfMonth || value > 31) return false;
    nearestWeekday_ = true;
    set(field).insert(value);
    return true;
  }
  if (c == '#') {
    if (field != DayOfWeek) return false;
    auto nth = parseInt(s.substr(i + 1));
    if (!nth || *nth < 1 || *nth > 5) return false;
    nthDayOfWeek_ = *nth;
    set(field).insert(value);
    return true;
  }
  if (c == '-') {
    ++i;
    if (i >= s.size() || !isDigit(s[i])) return false;
    int end = digitsAfter(0, s, i);
    if (i < s.size() && s[i] == '/') {
      ++i;
      if (i >= s.size() || !isDigit(s[i])) return false;
      int increment = digitsAfter(0, s, i);
      return add(value, end, increment, field);
    }
    return add(value, end, 1, field);
  }
  if (c == '/') {
    if (i + 1 >= s.size() || s[i + 1] == ' ' || s[i + 1] == '\t') return false;
    ++i;
    if (!isDigit(s[i])) return false;
    int increment = digitsAfter(0, s, i);
    if (i < s.size()) return false;  // unexpected character after '/'
    if (!incrementInRange(increment, field)) return false;
    return add(value, -1, increment, field);
  }
  return add(value, -1, 0, field);
}

/// Quartz addToSet.
bool CronExpression::add(int value, int end, int increment, Field field) {
  std::set<int>& target = set(field);
  switch (field) {
    case Second:
    case Minute:
      if ((value < 0 || value > 59 || end > 59) && value != kAll) return false;
      break;
    case Hour:
      if ((value < 0 || value > 23 || end > 23) && value != kAll) return false;
      break;
    case DayOfMonth:
      if ((value < 1 || value > 31 || end > 31) && value != kAll && value != kNoSpec) return false;
      break;
    case Month:
      if ((value < 1 || value > 12 || end > 12) && value != kAll) return false;
      break;
    case DayOfWeek:
      if ((value == 0 || value > 7 || end > 7) && value != kAll && value != kNoSpec) return false;
      break;
    case Year:
      break;
  }

  if ((increment == 0 || increment == -1) && value != kAll) {
    target.insert(value != -1 ? value : kNoSpec);
    return true;
  }

  int startAt = value;
  int stopAt = end;
  if (value == kAll && increment <= 0) {
    increment = 1;
    target.insert(kAll);
  }
  int min = 0, max = 0;
  switch (field) {
    case Second:
    case Minute:
      min = 0, max = 59;
      break;
    case Hour:
      min = 0, max = 23;
      break;
    case DayOfMonth:
      min = 1, max = 31;
      break;
    case Month:
      min = 1, max = 12;
      break;
    case DayOfWeek:
      min = 1, max = 7;
      break;
    case Year:
      min = 1970, max = maxYear_;
      break;
  }
  if (stopAt == -1) stopAt = max;
  if (startAt == -1 || startAt == kAll) startAt = min;

  // A range that ends before it starts wraps around.
  int wrap = -1;
  if (stopAt < startAt) {
    switch (field) {
      case Second:
      case Minute:
        wrap = 60;
        break;
      case Hour:
        wrap = 24;
        break;
      case Month:
        wrap = 12;
        break;
      case DayOfWeek:
        wrap = 7;
        break;
      case DayOfMonth:
        wrap = 31;
        break;
      case Year:
        return false;  // start year must be less than stop year
    }
    stopAt += wrap;
  }
  for (int i = startAt; i <= stopAt; i += increment) {
    if (wrap == -1) {
      target.insert(i);
    } else {
      int wrapped = i % wrap;
      if (wrapped == 0 && (field == Month || field == DayOfWeek || field == DayOfMonth)) wrapped = wrap;
      target.insert(wrapped);
    }
  }
  return true;
}

bool CronExpression::matchesDay(int64_t year, unsigned month, unsigned day, int weekday) const {
  unsigned lastDay = daysInMonth(year, month);
  auto nearestWeekdayTo = [&](int target) {
    int targetWeekday = weekdayOf(year, month, static_cast<unsigned>(target));
    if (targetWeekday == 7) return target == 1 ? target + 2 : target - 1;  // Saturday
    if (targetWeekday == 1)                                                 // Sunday
      return target == static_cast<int>(lastDay) ? target - 2 : target + 1;
    return target;
  };

  if (!noDayOfMonth_) {
    if (lastDayOfMonth_) {
      int target = static_cast<int>(lastDay) - lastDayOffset_;
      if (target < 1) return false;
      if (nearestWeekday_) target = nearestWeekdayTo(target);
      return static_cast<int>(day) == target;
    }
    if (nearestWeekday_) {
      int target = firstValue(daysOfMonth_);
      if (target < 1 || target > static_cast<int>(lastDay)) return false;
      return static_cast<int>(day) == nearestWeekdayTo(target);
    }
    return daysOfMonth_.count(static_cast<int>(day)) > 0;
  }

  if (lastDayOfWeek_) {
    return weekday == firstValue(daysOfWeek_) && day + 7 > lastDay;
  }
  if (nthDayOfWeek_ != 0) {
    return weekday == firstValue(daysOfWeek_) &&
           static_cast<int>((day - 1) / 7 + 1) == nthDayOfWeek_;
  }
  return daysOfWeek_.count(weekday) > 0;
}

std::optional<int64_t> CronExpression::lastYear() const {
  std::optional<int64_t> last;
  for (int year : years_)
    if (year != kAll && year != kNoSpec && year <= maxYear_) last = year;
  return last;
}

}  // namespace awn_schedules
