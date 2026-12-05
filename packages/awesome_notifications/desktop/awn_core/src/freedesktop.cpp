#include "awn/freedesktop.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <map>

#include "awn/definitions.h"
#include "awn/html_text.h"
#include "awn/notification_builder.h"
#include "awn/platform.h"

namespace awn {

namespace {

constexpr const char* kLocked = "locked";

/// The spec's categories closest to the Dart NotificationCategory values;
/// unmapped ones send no category.
const std::map<std::string, std::string>& categories() {
  static const std::map<std::string, std::string> map = {
      {"Email", "email.arrived"},   {"Message", "im.received"},
      {"Social", "im.received"},    {"Error", "device.error"},
      {"Transport", "transfer"},    {"Progress", "transfer"},
  };
  return map;
}

}  // namespace

int Freedesktop::urgencyOf(const std::string& importance) {
  if (importance == "None" || importance == "Min" || importance == "Low") return 0;
  if (importance == "Max") return 2;
  return 1;
}

std::string Freedesktop::fileUri(const std::string& path) {
  std::string out = "file://";
  for (unsigned char c : path) {
    if (std::isalnum(c) || c == '/' || c == '-' || c == '_' || c == '.' || c == '~') {
      out += static_cast<char>(c);
    } else {
      char buf[4];
      std::snprintf(buf, sizeof(buf), "%%%02X", c);
      out += buf;
    }
  }
  return out;
}

FreedesktopNotification Freedesktop::render(const ValueMap& model, const FreedesktopImages& images,
                                            bool silent, const std::string& importance,
                                            const std::set<std::string>& capabilities) {
  FreedesktopNotification out;
  ValueMap content = NotificationBuilder::content(model);
  int64_t id = NotificationBuilder::readId(content).value_or(0);
  bool markup = capabilities.count("body-markup") > 0;

  out.summary = HtmlText::plain(getString(content, defs::NOTIFICATION_TITLE).value_or(""));
  std::string body = getString(content, defs::NOTIFICATION_BODY).value_or("");
  std::string summary = getString(content, defs::NOTIFICATION_SUMMARY).value_or("");
  // The spec has no summary line: it goes below the body, as a subtext.
  if (!summary.empty()) body += body.empty() ? summary : "\n" + summary;
  out.body = markup ? HtmlText::basicMarkup(body) : HtmlText::plain(body);

  // One image slot is shown by every server: the big picture wins; the large
  // icon then becomes the app icon.
  if (!images.bigPicture.empty()) {
    out.imagePath = fileUri(images.bigPicture);
    if (!images.largeIcon.empty()) out.appIcon = fileUri(images.largeIcon);
  } else if (!images.largeIcon.empty()) {
    out.imagePath = fileUri(images.largeIcon);
  }

  out.urgency = urgencyOf(importance);
  out.suppressSound = silent;
  auto category = categories().find(getString(content, defs::NOTIFICATION_CATEGORY).value_or(""));
  if (category != categories().end()) out.category = category->second;
  out.resident = getBool(content, kLocked).value_or(false);

  // A decorator's presentation hints (defs::presentation), when it set some.
  ValueMap hints = getMap(model, presentation::BLOCK);
  if (auto urgency = getInt(hints, presentation::URGENCY))
    out.urgency = static_cast<int>(std::clamp<int64_t>(*urgency, 0, 2));
  if (getBool(hints, presentation::RESIDENT).value_or(false)) out.resident = true;
  if (getBool(hints, presentation::SILENT).value_or(false)) out.suppressSound = true;
  if (!out.suppressSound) out.soundName = getString(hints, presentation::SOUND_NAME).value_or("");

  if (capabilities.count("actions") == 0) return out;

  out.actions.emplace_back(kDefaultAction, "");
  for (const auto& entry : NotificationBuilder::actionButtons(model)) {
    const ValueMap& button = entry.map();
    std::string key = getString(button, defs::NOTIFICATION_BUTTON_KEY).value_or("");
    if (key.empty()) continue;
    if (!getBool(button, defs::NOTIFICATION_BUTTON_ENABLED).value_or(true)) continue;
    std::string label =
        HtmlText::plain(getString(button, defs::NOTIFICATION_BUTTON_LABEL).value_or(key));
    ActionType type = NotificationBuilder::buttonActionType(button);
    if (type == ActionType::KeepOnTop) out.resident = true;
    bool requiresText = getBool(button, defs::NOTIFICATION_REQUIRE_INPUT_TEXT).value_or(false) ||
                        type == ActionType::InputField;

    std::string action = LaunchArgs::encode(id, key);
    // Only one button can be typed in place, and only where the server can.
    if (requiresText && out.inlineReplyAction.empty() && capabilities.count("inline-reply")) {
      out.inlineReplyAction = action;
      out.inlineReplyPlaceholder = label;
      out.actions.emplace_back(kInlineReplyAction, label);
      continue;
    }
    out.actions.emplace_back(action, label);
  }
  return out;
}

}  // namespace awn
