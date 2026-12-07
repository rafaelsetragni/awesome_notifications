#pragma once

#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <utility>

#include "awn/definitions.h"
#include "awn/export.h"
#include "awn/value.h"

namespace awn {

/// Remembers which notifications were displayed while the app was running, so
/// the later action / dismiss events report the real displayed lifecycle instead
/// of the one predicted at creation (a scheduled notification is stored as
/// terminated). Desktop apps see the display in the foreground and in the
/// background alike, so both are recorded.
class AWN_API DisplayedLifecycleTracker {
 public:
  void recordDisplay(int64_t id, const std::string& date, LifeCycle lifeCycle);
  /// `content` with the real displayed date/lifecycle when `id` was displayed
  /// while the app ran; unchanged otherwise. Consumes the record.
  ValueMap resolve(const ValueMap& content, std::optional<int64_t> id);
  void forget(int64_t id);
  void forgetAll();

 private:
  std::mutex mutex_;
  std::map<int64_t, std::pair<std::string, LifeCycle>> displayed_;
};

}  // namespace awn
