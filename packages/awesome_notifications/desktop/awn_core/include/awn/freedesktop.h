#pragma once

#include <map>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "awn/export.h"
#include "awn/value.h"

namespace awn {

/// Local files a freedesktop notification may show (the Linux presenter
/// downloads / resolves the model's image sources into these).
struct FreedesktopImages {
  std::string largeIcon;   // local file path, or empty
  std::string bigPicture;  // local file path, or empty
};

/// A notification as the Desktop Notifications Specification
/// (org.freedesktop.Notifications.Notify) takes it.
struct FreedesktopNotification {
  std::string appIcon;
  std::string summary;
  std::string body;
  /// (action key, label) pairs, flattened into Notify's `actions` array. The
  /// content tap is the spec's "default" action; a button's key is its
  /// LaunchArgs activation string.
  std::vector<std::pair<std::string, std::string>> actions;

  // Hints
  int urgency = 1;  // 0 low, 1 normal, 2 critical
  std::string imagePath;  // file:// URI
  std::string category;
  bool suppressSound = false;
  /// "sound-name" hint (freedesktop sound naming spec), or empty.
  std::string soundName;
  /// Stays on screen after an action is invoked (KeepOnTop / locked).
  bool resident = false;
  /// The button whose text is typed in place (servers with "inline-reply").
  std::string inlineReplyAction;
  std::string inlineReplyPlaceholder;
  /// "value" hint: the ProgressBar layout's progress (0-100), or -1.
  int progress = -1;
  /// "action-icons" hint: every button's action key is the name of its icon,
  /// and `actionTargets` maps it back to the button's LaunchArgs.
  bool actionIcons = false;
  std::map<std::string, std::string> actionTargets;
};

/// Renders a notification model into a freedesktop notification. Pure, so it
/// is unit-tested on every platform.
class AWN_API Freedesktop {
 public:
  /// The spec's action key of a click on the notification itself.
  static constexpr const char* kDefaultAction = "default";
  /// The action key KDE reports typed text for (NotificationReplied).
  static constexpr const char* kInlineReplyAction = "inline-reply";
  /// Not a server capability: the presenter adds it for the servers known to
  /// draw the "value" hint as a progress bar; elsewhere the bar is written in
  /// the body.
  static constexpr const char* kDrawsProgress = "x-awn-draws-progress";
  /// Not a server capability: the presenter adds it for the servers that turn
  /// the body's line breaks into spaces (GNOME Shell); the body's lines are
  /// then broken with U+2028 (LINE SEPARATOR), which Pango breaks on.
  static constexpr const char* kFlattensNewlines = "x-awn-flattens-newlines";
  /// Most messages a Messaging notification shows (Android's MessagingStyle
  /// keeps 25).
  static constexpr size_t kMaxMessages = 25;

  /// `capabilities` are the server's (GetCapabilities): "actions",
  /// "action-icons", "body-markup", "inline-reply", … plus kDrawsProgress and
  /// kFlattensNewlines.
  /// Unsupported features are left out.
  ///
  /// Layouts, as 0.12.1 Android built them: BigText shows the whole body;
  /// Inbox one line per body line, over the summary (else "+ N more");
  /// ProgressBar the content's progress; Messaging / MessagingGroup the
  /// content's `messages` (the engine stacks a group's messages there), each
  /// "sender: text", under the summary as the conversation title.
  /// `importance` is the channel's (None/Min/Low/Default/High/Max).
  static FreedesktopNotification render(const ValueMap& model, const FreedesktopImages& images,
                                        bool silent, const std::string& importance,
                                        const std::set<std::string>& capabilities);

  /// Urgency of a channel importance: None/Min/Low → low, Default/High →
  /// normal, Max → critical.
  static int urgencyOf(const std::string& importance);
  /// "/a b/c.png" -> "file:///a%20b/c.png"
  static std::string fileUri(const std::string& path);
};

}  // namespace awn
