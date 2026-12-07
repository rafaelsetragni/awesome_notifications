#include "schedule_file.h"

#include <glib.h>

#include <algorithm>
#include <fstream>
#include <sstream>
#include <system_error>

#include "awn/json.h"
#include "schedule_rules.h"

namespace awesome_notifications {
namespace schedule_file {

namespace {

constexpr const char* kFile = "schedules.json";

std::string ReadFile(const std::filesystem::path& path) {
  std::ifstream file(path);
  if (!file) return "";
  std::stringstream text;
  text << file.rdbuf();
  return text.str();
}

/// Writes through a temporary file, so a reader never sees half of it.
void WriteFile(const std::filesystem::path& path, const std::string& text) {
  std::error_code ec;
  std::filesystem::create_directories(path.parent_path(), ec);
  auto partial = path;
  partial += ".part";
  {
    std::ofstream file(partial, std::ios::trunc);
    if (!file) return;
    file << text;
  }
  std::filesystem::rename(partial, path, ec);
}

std::string Executable() {
  gchar* path = g_file_read_link("/proc/self/exe", nullptr);
  std::string executable = path ? path : "";
  g_free(path);
  return executable;
}

/// One argument of an Exec key, quoted where the desktop entry spec asks.
std::string ExecArgument(const std::string& argument) {
  bool plain = !argument.empty() && std::all_of(argument.begin(), argument.end(), [](char c) {
    return g_ascii_isalnum(c) || c == '/' || c == '.' || c == '_' || c == '-' || c == '+';
  });
  if (plain) return argument;
  std::string quoted = "\"";
  for (char c : argument) {
    if (c == '"' || c == '`' || c == '$' || c == '\\') quoted += '\\';
    quoted += c;
  }
  return quoted + "\"";
}

/// A desktop entry string value: backslashes escaped, and `%` (an Exec field
/// code) doubled.
std::string ExecValue(const std::string& command) {
  std::string value;
  for (char c : command) {
    if (c == '\\') value += '\\';
    if (c == '%') value += '%';
    value += c;
  }
  return value;
}

void SyncAutostart(const std::string& appId, bool wanted) {
  if (appId.empty()) return;
  auto path = AutostartPath(appId);
  std::error_code ec;
  if (!wanted) {
    std::filesystem::remove(path, ec);
    return;
  }
  std::string executable = Executable();
  if (executable.empty()) return;
  std::string entry = AutostartEntry(executable, appId);
  if (ReadFile(path) != entry) WriteFile(path, entry);
}

}  // namespace

std::map<int64_t, Entry> Load(const std::filesystem::path& directory) {
  std::map<int64_t, Entry> entries;
  auto decoded = awn::Json::decode(ReadFile(directory / kFile));
  if (!decoded || !decoded->isMap()) return entries;
  for (const auto& [key, value] : decoded->map()) {
    auto id = awn::Value(key).asInt();
    if (!id || !value.isMap()) continue;
    const awn::ValueMap& map = value.map();
    Entry entry;
    entry.model = awn::getMap(map, "model");
    entry.silent = awn::getBool(map, "silent").value_or(false);
    entry.importance = awn::getString(map, "importance").value_or("Default");
    if (auto trigger = map.find("trigger"); trigger != map.end()) entry.trigger = trigger->second;
    for (const auto& date : awn::getList(map, "dates")) {
      if (auto text = date.asString())
        if (auto parsed = awn::DateUtils::parseUtc(*text)) entry.dates.push_back(*parsed);
    }
    std::sort(entry.dates.begin(), entry.dates.end());
    if (!entry.dates.empty()) entries[*id] = std::move(entry);
  }
  return entries;
}

void Save(const std::filesystem::path& directory, const std::map<int64_t, Entry>& entries,
          const std::string& appId) {
  awn::ValueMap root;
  for (const auto& [id, entry] : entries) {
    awn::ValueList dates;
    for (const auto& date : entry.dates) dates.push_back(awn::DateUtils::formatUtc(date));
    awn::ValueMap stored{{"dates", dates},
                         {"model", entry.model},
                         {"silent", entry.silent},
                         {"importance", entry.importance}};
    if (!entry.trigger.isNull()) stored["trigger"] = entry.trigger;
    root[std::to_string(id)] = std::move(stored);
  }
  WriteFile(directory / kFile, awn::Json::encode(awn::Value(root)));
  SyncAutostart(appId, !entries.empty());
}

std::map<int64_t, Entry> TakeDue(std::map<int64_t, Entry>& entries, awn::TimePoint now) {
  std::map<int64_t, Entry> due;
  for (auto it = entries.begin(); it != entries.end();) {
    auto& dates = it->second.dates;
    auto firstFuture = std::upper_bound(dates.begin(), dates.end(), now);
    if (firstFuture != dates.begin()) {
      awn::TimePoint last = *std::prev(firstFuture);
      Entry taken = it->second;
      taken.dates = {last};
      due[it->first] = std::move(taken);
      dates.erase(dates.begin(), firstFuture);
      if (dates.empty() && schedule_rules::Repeats(it->second.trigger)) {
        // On time, the next one follows this one; missed (the computer slept
        // or nothing ran), it follows now.
        awn::TimePoint reference = now - last <= std::chrono::seconds(1) ? last : now;
        auto next = schedule_rules::NextDate(it->second.trigger, reference);
        if (next && *next <= now) next = schedule_rules::NextDate(it->second.trigger, now);
        if (next) dates.push_back(*next);
      }
    }
    it = dates.empty() ? entries.erase(it) : std::next(it);
  }
  return due;
}

std::string AutostartEntry(const std::string& executable, const std::string& appId) {
  return "[Desktop Entry]\n"
         "Type=Application\n"
         "Name=" + appId + " notifications\n"
         "Comment=Shows the scheduled notifications of " + appId + " while it is closed\n"
         "Exec=" + ExecValue(ExecArgument(executable) + " --awn-notification-keeper " +
                             ExecArgument(appId)) + "\n"
         "NoDisplay=true\n"
         "X-GNOME-Autostart-enabled=true\n";
}

std::filesystem::path AutostartPath(const std::string& appId) {
  return std::filesystem::path(g_get_user_config_dir()) / "autostart" /
         (appId + ".notification-keeper.desktop");
}

}  // namespace schedule_file
}  // namespace awesome_notifications
