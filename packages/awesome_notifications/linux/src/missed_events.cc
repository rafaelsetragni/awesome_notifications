#include "missed_events.h"

#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

#include <string>
#include <system_error>

#include "awn/json.h"

namespace awesome_notifications {
namespace missed_events {

namespace {

/// Where the keeper adds events, one JSON object a line.
constexpr const char* kFile = "missed_events";
/// What the app took and hasn't delivered yet.
constexpr const char* kTakenFile = "missed_events.taken";

std::string Encode(const awn::AwesomeNotifications::MissedEvent& event) {
  awn::ValueMap map;
  if (event.activation) {
    awn::ValueMap inputs;
    for (const auto& [key, text] : event.activation->userInputs) inputs[key] = awn::Value(text);
    map["arguments"] = awn::Value(event.activation->arguments);
    map["inputs"] = awn::Value(inputs);
  } else if (event.displayedId != 0) {
    map["displayed"] = awn::Value(event.displayedId);
    map["date"] = awn::Value(event.displayedDate);
    if (event.created) map["created"] = awn::Value(true);
  } else {
    map["dismissed"] = awn::Value(event.dismissedId);
  }
  return awn::Json::encode(awn::Value(map)) + "\n";
}

std::optional<awn::AwesomeNotifications::MissedEvent> Decode(const std::string& line) {
  auto value = awn::Json::decode(line);
  if (!value || !value->isMap()) return std::nullopt;
  const awn::ValueMap& map = value->map();
  awn::AwesomeNotifications::MissedEvent event;
  if (auto arguments = awn::getString(map, "arguments")) {
    awn::Activation activation;
    activation.arguments = *arguments;
    for (const auto& [key, text] : awn::getMap(map, "inputs"))
      activation.userInputs[key] = text.asString().value_or("");
    event.activation = activation;
  } else if (auto id = awn::getInt(map, "displayed")) {
    event.displayedId = *id;
    event.displayedDate = awn::getString(map, "date").value_or("");
    event.created = awn::getBool(map, "created").value_or(false);
  } else if (auto id = awn::getInt(map, "dismissed")) {
    event.dismissedId = *id;
  } else {
    return std::nullopt;
  }
  return event;
}

std::string ReadAll(int fd) {
  std::string text;
  char buffer[4096];
  ssize_t count;
  while ((count = read(fd, buffer, sizeof buffer)) > 0) text.append(buffer, count);
  return text;
}

bool WriteAll(int fd, const std::string& text) {
  for (size_t written = 0; written < text.size();) {
    ssize_t count = write(fd, text.data() + written, text.size() - written);
    if (count <= 0) return false;
    written += count;
  }
  return true;
}

}  // namespace

void Keep(const std::filesystem::path& directory,
          const awn::AwesomeNotifications::MissedEvent& event) {
  std::error_code ec;
  std::filesystem::create_directories(directory, ec);
  int fd = open((directory / kFile).c_str(), O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
  if (fd < 0) return;
  flock(fd, LOCK_EX);
  WriteAll(fd, Encode(event));
  close(fd);
}

std::vector<awn::AwesomeNotifications::MissedEvent> Take(const std::filesystem::path& directory) {
  // Moves the keeper's events to the taken ones, under the keeper's lock. If
  // emptying the keeper's file fails, they are delivered again next time
  // rather than never.
  int fd = open((directory / kFile).c_str(), O_RDWR | O_CLOEXEC);
  if (fd >= 0) {
    flock(fd, LOCK_EX);
    std::string added = ReadAll(fd);
    int taken =
        open((directory / kTakenFile).c_str(), O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    bool moved = taken >= 0 && WriteAll(taken, added);
    if (taken >= 0) close(taken);
    if (moved && ftruncate(fd, 0) != 0) {
      // Still in both files.
    }
    close(fd);
  }

  std::vector<awn::AwesomeNotifications::MissedEvent> events;
  int taken = open((directory / kTakenFile).c_str(), O_RDONLY | O_CLOEXEC);
  if (taken < 0) return events;
  std::string text = ReadAll(taken);
  close(taken);
  for (size_t start = 0; start < text.size();) {
    size_t end = text.find('\n', start);
    if (end == std::string::npos) end = text.size();
    if (auto event = Decode(text.substr(start, end - start))) events.push_back(*event);
    start = end + 1;
  }
  return events;
}

void Delivered(const std::filesystem::path& directory) {
  std::error_code ec;
  std::filesystem::remove(directory / kTakenFile, ec);
}

}  // namespace missed_events
}  // namespace awesome_notifications
