#pragma once

#include <gio/gio.h>

#include <filesystem>
#include <functional>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

#include "awn/date_utils.h"
#include "awn/freedesktop.h"
#include "awn/platform.h"
#include "glib_dispatcher.h"
#include "image_resolver.h"
#include "notification_keeper.h"
#include "schedule_file.h"

namespace awesome_notifications {

/// `awn::NotificationPresenter` over the Desktop Notifications Specification
/// (org.freedesktop.Notifications on the session bus): GNOME, KDE, XFCE,
/// dunst, mako, …
///
/// The notifications are shown through the app's keeper process (see
/// keeper_process.h), so they stay on screen after the app quits and a click
/// on one starts the app again; where the keeper can't run, through a
/// NotificationKeeper of its own.
///
/// Linux has no system scheduler for notifications, so scheduled ones are kept
/// in the app's data folder (schedule_file.h): this presenter's timer shows
/// them while the app runs, the keeper process while it doesn't. Occurrences
/// that came due with neither running are shown as soon as one starts again
/// (the latest one per id).
class FreedesktopPresenter : public awn::NotificationPresenter,
                             public std::enable_shared_from_this<FreedesktopPresenter> {
 public:
  struct Callbacks {
    /// The user dismissed a notification (platform thread).
    std::function<void(int64_t)> onDismissed;
    /// A scheduled notification was shown (platform thread).
    std::function<void(int64_t)> onDisplayed;
    /// Whether a scheduled notification is shown in the app's lifecycle; its
    /// displayed event is emitted all the same.
    std::function<bool(const awn::ValueMap&)> shouldDisplay;
    /// A notification, or one of its buttons, was activated (platform thread),
    /// with the server's activation token (focus on Wayland), or empty.
    std::function<void(const awn::Activation&, const std::string& token)> onActivated;
    /// Whether the model's channel plays no sound.
    std::function<bool(const awn::ValueMap&)> isSilent;
    /// The model's channel importance (None/Min/Low/Default/High/Max).
    std::function<std::string(const awn::ValueMap&)> importance;
  };

  FreedesktopPresenter(std::filesystem::path dataDirectory, std::string appId,
                       std::shared_ptr<GlibDispatcher> dispatcher, Callbacks callbacks);
  ~FreedesktopPresenter() override;

  /// Connects to the notification server, then shows the occurrences that
  /// came due while the app was closed and arms the timer for the next ones.
  void Start();

  // awn::NotificationPresenter
  void present(const awn::BuiltNotification& built, std::function<void(bool)> done) override;
  void removeDelivered(const std::vector<int64_t>& ids) override;
  void removeAllDelivered() override;
  void removePending(const std::vector<int64_t>& ids) override;
  void removeAllPending() override;
  std::vector<int64_t> deliveredIds() override;
  std::vector<int64_t> pendingIds() override;
  /// The app (and its keeper while it is closed) finds each next occurrence.
  bool repeatsSchedules() const override { return true; }
  bool isAllowed() override;
  void requestPermission(std::function<void(bool)> done) override;
  std::string localTimeZone() override;
  bool isKnownTimeZone(const std::string& zone) override;
  int64_t utcOffset(const std::string& zone, awn::TimePoint utc) override;
  std::string systemLanguage() override;
  std::filesystem::path dataDirectory() override { return dataDirectory_; }
  /// The count on the app's icon in the dock, through the Unity LauncherEntry
  /// API (Ubuntu Dock, Dash to Dock, KDE Plasma, …), for the desktop entry
  /// named after the application id. The dock forgets it when the app quits:
  /// the plugin sends the stored count again at start.
  void setBadge(int64_t count) override;
  /// Opens the desktop's notification settings (GNOME, KDE Plasma, Xfce,
  /// Cinnamon, MATE), where the user also turns Do Not Disturb on and off.
  bool openSettings() override;

 private:
  /// What came due before it was missed with the app closed.
  awn::TimePoint started_ = awn::DateUtils::now();

  bool Connect();
  /// Reaches the keeper process (starting it if needed), else hosts a keeper.
  void ConnectKeeper();
  bool CallKeeper(const char* method, GVariant* parameters, GVariant** reply);
  void Show(int64_t id, const awn::ValueMap& model, std::function<void(bool)> done);
  void Notify(int64_t id, const awn::FreedesktopNotification& notification,
              std::function<void(bool)> done);
  void Close(int64_t id);

  void OnKeeperSignal(const gchar* signal, GVariant* parameters);
  void OnActivated(const awn::Activation& activation, const std::string& token);
  void OnClosed(int64_t id, bool byUser);

  void ArmTimer();
  void OnTimer();
  void LoadPending();
  void SavePending();

  std::filesystem::path dataDirectory_;
  std::string appId_;
  std::shared_ptr<GlibDispatcher> dispatcher_;
  Callbacks callbacks_;
  ImageResolver images_;

  GDBusConnection* bus_ = nullptr;
  bool serverReachable_ = false;
  std::set<std::string> capabilities_;

  /// The keeper process's bus name while it is reachable, else empty.
  std::string keeper_;
  guint keeperSubscription_ = 0;
  guint keeperWatch_ = 0;
  /// The keeper this app hosts where the process can't run.
  std::unique_ptr<NotificationKeeper> local_;
  /// The ids on screen.
  std::set<int64_t> delivered_;

  std::map<int64_t, schedule_file::Entry> pending_;
  guint timer_ = 0;
};

}  // namespace awesome_notifications
