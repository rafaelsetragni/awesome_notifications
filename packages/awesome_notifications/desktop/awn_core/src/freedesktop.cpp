#include "awn/freedesktop.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <map>
#include <optional>
#include <set>
#include <vector>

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

std::vector<std::string> lines(const std::string& text) {
  std::vector<std::string> out;
  size_t start = 0;
  while (start <= text.size()) {
    size_t end = text.find('\n', start);
    if (end == std::string::npos) end = text.size();
    std::string line = text.substr(start, end - start);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    out.push_back(line);
    start = end + 1;
  }
  return out;
}

/// The themed icon name of a button's icon: `resource://drawable/<name>` (the
/// Android resource name) or a bare icon name; files and URLs aren't names.
std::string iconName(const std::string& source) {
  constexpr const char* kResource = "resource://";
  if (source.rfind(kResource, 0) == 0) return source.substr(source.find_last_of('/') + 1);
  if (source.find("://") != std::string::npos) return "";
  return source;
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

  std::string layout = getString(content, defs::NOTIFICATION_LAYOUT).value_or("");
  std::string title = getString(content, defs::NOTIFICATION_TITLE).value_or("");
  std::string body = getString(content, defs::NOTIFICATION_BODY).value_or("");
  // The spec has no summary line, so a summary is not shown, except as the
  // title of a conversation.
  std::string summary = getString(content, defs::NOTIFICATION_SUMMARY).value_or("");

  if (layout == "Inbox" && !body.empty()) {
    // One line per body line.
    auto inbox = lines(body);
    body.clear();
    for (const auto& line : inbox) body += (body.empty() ? "" : "\n") + line;
  } else if (layout == "Messaging" || layout == "MessagingGroup") {
    ValueList messages = getList(content, defs::NOTIFICATION_MESSAGES);
    if (messages.size() > kMaxMessages)
      messages.erase(messages.begin(), messages.end() - kMaxMessages);
    if (!messages.empty()) {
      body.clear();
      for (const auto& entry : messages) {
        if (!entry.isMap()) continue;
        std::string sender = getString(entry.map(), defs::NOTIFICATION_MESSAGE_TITLE).value_or("");
        std::string text = getString(entry.map(), defs::NOTIFICATION_MESSAGE_TEXT).value_or("");
        if (!body.empty()) body += "\n";
        body += sender.empty() ? text : "<b>" + sender + "</b>: " + text;
      }
      // The summary is the conversation's title.
      if (!summary.empty()) title = summary;
    }
  } else if (layout == "ProgressBar") {
    // 0.12.1: 0-100; without a progress, an indeterminate bar (which the
    // spec can't draw). A server that draws no bar leaves it out.
    ValueMap::const_iterator value = content.find(defs::NOTIFICATION_PROGRESS);
    std::optional<double> progress =
        value == content.end() ? std::nullopt : value->second.asDouble();
    if (progress) out.progress = static_cast<int>(std::clamp(*progress, 0.0, 100.0));
  }
  out.summary = HtmlText::plain(title);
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

  auto isSilent = [](ActionType type) {
    return type == ActionType::SilentAction || type == ActionType::SilentBackgroundAction ||
           type == ActionType::DismissAction;
  };
  if (isSilent(NotificationBuilder::buttonActionType(content)))
    out.silentActions.insert(LaunchArgs::encode(id));

  if (capabilities.count("actions") == 0) return out;

  out.actions.emplace_back(kDefaultAction, "");
  // The buttons, in order: (action key, label, icon name). The action key is
  // the button's LaunchArgs, or kInlineReplyAction for the typed reply.
  struct Button {
    std::string action, label, icon;
  };
  std::vector<Button> buttons;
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
    if (isSilent(type)) out.silentActions.insert(action);
    if (requiresText) {
      // A reply is typed in place, where the server can (one per
      // notification); where it can't, the button is not shown.
      if (out.inlineReplyAction.empty() && capabilities.count("inline-reply")) {
        out.inlineReplyAction = action;
        out.inlineReplyPlaceholder = label;
        buttons.push_back({kInlineReplyAction, label, ""});
      }
      continue;
    }
    buttons.push_back(
        {action, label, iconName(getString(button, defs::NOTIFICATION_BUTTON_ICON).value_or(""))});
  }

  // Icons replace the action keys of the whole notification, so they are used
  // only when every button has its own one (a typed reply has none).
  std::set<std::string> icons;
  for (const auto& button : buttons)
    if (!button.icon.empty() && button.icon != kDefaultAction) icons.insert(button.icon);
  out.actionIcons = capabilities.count("action-icons") > 0 && !buttons.empty() &&
                    icons.size() == buttons.size();
  for (const auto& button : buttons) {
    if (out.actionIcons) {
      out.actions.emplace_back(button.icon, button.label);
      out.actionTargets[button.icon] = button.action;
    } else {
      out.actions.emplace_back(button.action, button.label);
    }
  }
  return out;
}

}  // namespace awn
