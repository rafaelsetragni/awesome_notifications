#include "push_inbox.h"

#include <fcntl.h>
#include <glib.h>
#include <sys/file.h>
#include <unistd.h>

#include "awn/json.h"

namespace awesome_notifications_unifiedpush {
namespace push_inbox {

namespace {

constexpr const char* kStateFile = "awesome_notifications_unifiedpush.json";
constexpr const char* kInboxFile = "awesome_notifications_unifiedpush.inbox";

std::string InboxPath(const std::string& appId) {
  gchar* path = g_build_filename(g_get_user_data_dir(), appId.c_str(), kInboxFile, nullptr);
  std::string result = path;
  g_free(path);
  return result;
}

std::string ReadAll(int fd) {
  std::string text;
  char buffer[4096];
  ssize_t count;
  while ((count = read(fd, buffer, sizeof buffer)) > 0) text.append(buffer, count);
  return text;
}

std::vector<awn::ValueMap> Parse(const std::string& text) {
  std::vector<awn::ValueMap> calls;
  for (size_t start = 0; start < text.size();) {
    size_t end = text.find('\n', start);
    if (end == std::string::npos) end = text.size();
    auto value = awn::Json::decode(text.substr(start, end - start));
    if (value && value->isMap()) calls.push_back(value->map());
    start = end + 1;
  }
  return calls;
}

std::vector<awn::ValueMap> Load(const std::string& appId, bool empty) {
  int fd = open(InboxPath(appId).c_str(), O_RDWR | O_CLOEXEC);
  if (fd < 0) return {};
  flock(fd, LOCK_EX);
  std::string text = ReadAll(fd);
  if (empty && ftruncate(fd, 0) != 0) {
    // Delivered again next time rather than never.
  }
  close(fd);
  return Parse(text);
}

}  // namespace

std::string StatePath(const std::string& appId) {
  gchar* path = g_build_filename(g_get_user_data_dir(), appId.c_str(), kStateFile, nullptr);
  std::string result = path;
  g_free(path);
  return result;
}

void Add(const std::string& appId, const awn::ValueMap& call) {
  std::string path = InboxPath(appId);
  gchar* folder = g_path_get_dirname(path.c_str());
  g_mkdir_with_parents(folder, 0700);
  g_free(folder);
  int fd = open(path.c_str(), O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
  if (fd < 0) return;
  flock(fd, LOCK_EX);
  std::string line = awn::Json::encode(awn::Value(call)) + "\n";
  for (size_t written = 0; written < line.size();) {
    ssize_t count = write(fd, line.data() + written, line.size() - written);
    if (count <= 0) break;
    written += static_cast<size_t>(count);
  }
  close(fd);
}

std::vector<awn::ValueMap> Take(const std::string& appId) { return Load(appId, true); }

std::vector<awn::ValueMap> Read(const std::string& appId) { return Load(appId, false); }

}  // namespace push_inbox
}  // namespace awesome_notifications_unifiedpush
