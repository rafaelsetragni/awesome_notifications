#pragma once

#include <gio/gio.h>

#include <functional>
#include <map>
#include <set>
#include <string>
#include <vector>

#include "awn/platform.h"

namespace awesome_notifications {

/// Shows an app's notifications on the notification server
/// (org.freedesktop.Notifications) and turns the server's signals into
/// activations and closes, by the app's notification id.
///
/// It runs in the keeper process (see keeper_process.h), which outlives the
/// app: GNOME Shell destroys a notification when the D-Bus connection that
/// sent it leaves the bus, and the keeper's stays as long as notifications
/// are on screen. Where the keeper can't be started, the app hosts one itself.
class NotificationKeeper {
 public:
  struct Listener {
    /// A notification or one of its buttons was activated. `silent`: the
    /// action doesn't bring the app forward (silent or dismiss action).
    /// `token`: the server's activation token (focus on Wayland), or empty.
    std::function<void(int64_t id, const awn::Activation& activation, bool silent,
                       const std::string& token)>
        onActivated;
    /// A notification left the screen; `byUser`: the user dismissed it.
    std::function<void(int64_t id, bool byUser)> onClosed;
  };

  /// What Notify takes besides the Notify call itself.
  struct Extras {
    /// The button whose text is typed in place, by its LaunchArgs.
    std::string inlineReplyAction;
    /// Action key -> LaunchArgs, for the keys that aren't LaunchArgs (icons).
    std::map<std::string, std::string> actionTargets;
    /// The LaunchArgs of the actions that don't bring the app forward.
    std::set<std::string> silentActions;
  };

  NotificationKeeper(GDBusConnection* bus, Listener listener);
  ~NotificationKeeper();
  NotificationKeeper(const NotificationKeeper&) = delete;
  NotificationKeeper& operator=(const NotificationKeeper&) = delete;

  /// Shows (or replaces) notification `id`. `notify` is the server's Notify
  /// parameters, "(susssasa{sv}i)" (its replaces_id is set here); floating
  /// references are sunk.
  void Notify(int64_t id, GVariant* notify, Extras extras, std::function<void(bool)> done);
  void Close(int64_t id);
  void CloseAll();
  std::vector<int64_t> Ids() const;
  bool Empty() const { return serverIds_.empty(); }

  /// The Notify parameters "(susssasa{sv}i)" and the extras as one value
  /// "(x(susssasa{sv}i)sa{ss}as)", the keeper's D-Bus Notify.
  static GVariant* Pack(int64_t id, GVariant* notify, const Extras& extras);
  static void Unpack(GVariant* packed, int64_t* id, GVariant** notify, Extras* extras);

 private:
  struct Shown {
    int64_t id = 0;
    Extras extras;
    std::string token;
    bool closing = false;  // closed by the app or after an action: no dismissal
  };

  static void SignalThunk(GDBusConnection*, const gchar*, const gchar*, const gchar*,
                          const gchar* signal, GVariant* parameters, gpointer self);
  void OnSignal(const gchar* signal, GVariant* parameters);
  void Activate(uint32_t serverId, const std::string& arguments,
                const std::map<std::string, std::string>& inputs);

  GDBusConnection* bus_;
  Listener listener_;
  guint subscription_ = 0;
  std::map<int64_t, uint32_t> serverIds_;
  std::map<uint32_t, Shown> shown_;
  /// Tokens that arrived before their notification's id was known.
  std::map<uint32_t, std::string> tokens_;
  std::shared_ptr<bool> alive_ = std::make_shared<bool>(true);
};

}  // namespace awesome_notifications
