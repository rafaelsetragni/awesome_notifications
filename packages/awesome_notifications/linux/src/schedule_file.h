#pragma once

#include <cstdint>
#include <filesystem>
#include <map>
#include <string>
#include <vector>

#include "awn/date_utils.h"
#include "awn/value.h"

namespace awesome_notifications {

/// The scheduled notifications not shown yet, in the app's data folder. The
/// app keeps them while it runs; the keeper process shows them while it
/// doesn't, and starts at login while there are any (an XDG autostart entry).
namespace schedule_file {

struct Entry {
  std::vector<awn::TimePoint> dates;  // ascending
  awn::ValueMap model;
  /// The channel's sound and importance, for the keeper to show it.
  bool silent = false;
  std::string importance = "Default";
  /// The schedule of a repeating one: each next date comes from it
  /// (schedule_rules.h), for as long as it exists.
  awn::Value trigger;
};

std::map<int64_t, Entry> Load(const std::filesystem::path& directory);

/// Writes `entries` (atomically), then keeps the keeper's autostart entry of
/// `appId` while there are any.
void Save(const std::filesystem::path& directory, const std::map<int64_t, Entry>& entries,
          const std::string& appId);

/// Removes the occurrences due at `now` and answers them, one per id with the
/// latest date alone (missed occurrences replace each other on screen anyway).
/// A repeating entry gets its next date; an entry with no date left is removed.
std::map<int64_t, Entry> TakeDue(std::map<int64_t, Entry>& entries, awn::TimePoint now);

/// The autostart entry that starts `executable` as the keeper of `appId`.
std::string AutostartEntry(const std::string& executable, const std::string& appId);
std::filesystem::path AutostartPath(const std::string& appId);

}  // namespace schedule_file

}  // namespace awesome_notifications
