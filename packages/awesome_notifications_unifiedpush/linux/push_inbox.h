#pragma once

#include <string>
#include <vector>

#include "awn/value.h"

namespace awesome_notifications_unifiedpush {

/// The calls of the distributor that the push receiver (push_receiver.h) took
/// while the app was closed, for the app's Dart side when it starts: each a
/// method of handleMethod and its arguments ({"method": ..., "arguments": {...}}).
/// A message it could show is there as `shown`, with its idempotency key.
/// One JSON object a line, in the app's data folder, only the user's.
namespace push_inbox {

std::string StatePath(const std::string& appId);

void Add(const std::string& appId, const awn::ValueMap& call);

/// The calls kept, which leave the inbox.
std::vector<awn::ValueMap> Take(const std::string& appId);

/// The calls kept, which stay in it.
std::vector<awn::ValueMap> Read(const std::string& appId);

}  // namespace push_inbox

}  // namespace awesome_notifications_unifiedpush
