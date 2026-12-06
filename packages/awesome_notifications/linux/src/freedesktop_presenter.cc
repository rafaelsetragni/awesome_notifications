#include "freedesktop_presenter.h"

#include <unistd.h>

#include <algorithm>
#include <fstream>
#include <sstream>
#include <system_error>
#include <thread>

#include "awn/date_utils.h"
#include "awn/definitions.h"
#include "awn/json.h"
#include "awn/notification_builder.h"
#include "keeper_process.h"
#include "linux_platform.h"

namespace awesome_notifications {

namespace {

constexpr const char* kBusName = "org.freedesktop.Notifications";
constexpr const char* kObjectPath = "/org/freedesktop/Notifications";
constexpr const char* kInterface = "org.freedesktop.Notifications";

/// The timer never sleeps longer than this, so a suspend or a clock change
/// can't delay a schedule by more than it.
constexpr auto kMaxTimerSleep = std::chrono::seconds(30);

/// How long the app waits for the keeper process it started.
constexpr int kKeeperStartAttempts = 60;
constexpr gulong kKeeperStartInterval = 50000;  // µs

/// Keeps the presenter alive-check and the completion of an async D-Bus call.
struct CallContext {
  std::weak_ptr<FreedesktopPresenter> presenter;
  int64_t id = 0;
  std::function<void(bool)> done;
};

}  // namespace

FreedesktopPresenter::FreedesktopPresenter(std::filesystem::path dataDirectory, std::string appId,
                                           std::shared_ptr<GlibDispatcher> dispatcher,
                                           Callbacks callbacks)
    : dataDirectory_(std::move(dataDirectory)),
      appId_(std::move(appId)),
      dispatcher_(std::move(dispatcher)),
      callbacks_(std::move(callbacks)),
      images_(dataDirectory_ / "images") {
  std::error_code ec;
  std::filesystem::create_directories(dataDirectory_, ec);
  LoadPending();
}

FreedesktopPresenter::~FreedesktopPresenter() {
  if (timer_ != 0) dispatcher_->CancelDelayed(timer_);
  local_.reset();
  if (keeperWatch_ != 0) g_bus_unwatch_name(keeperWatch_);
  if (bus_ != nullptr) {
    if (keeperSubscription_ != 0) g_dbus_connection_signal_unsubscribe(bus_, keeperSubscription_);
    g_object_unref(bus_);
  }
}

void FreedesktopPresenter::Start() {
  Connect();
  OnTimer();
}

void FreedesktopPresenter::setBadge(int64_t count) {
  if (bus_ == nullptr) Connect();
  if (bus_ == nullptr || appId_.empty()) return;
  GVariantBuilder properties;
  g_variant_builder_init(&properties, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&properties, "{sv}", "count", g_variant_new_int64(count));
  g_variant_builder_add(&properties, "{sv}", "count-visible", g_variant_new_boolean(count > 0));
  std::string uri = "application://" + appId_ + ".desktop";
  std::string path = "/com/canonical/unity/launcherentry/" + std::to_string(g_str_hash(appId_.c_str()));
  g_dbus_connection_emit_signal(bus_, nullptr, path.c_str(), "com.canonical.Unity.LauncherEntry",
                                "Update", g_variant_new("(sa{sv})", uri.c_str(), &properties),
                                nullptr);
}

bool FreedesktopPresenter::openSettings() {
  // Each desktop's notification settings, by the XDG_CURRENT_DESKTOP names.
  struct Settings {
    std::vector<const char*> desktops;
    std::vector<const char*> command;
  };
  static const std::vector<Settings> kSettings = {
      {{"GNOME", "Unity", "Budgie", "Pantheon"}, {"gnome-control-center", "notifications"}},
      {{"KDE"}, {"systemsettings", "kcm_notifications"}},
      {{"KDE"}, {"kcmshell6", "kcm_notifications"}},
      {{"KDE"}, {"kcmshell5", "kcm_notifications"}},
      {{"XFCE"}, {"xfce4-notifyd-config"}},
      {{"X-Cinnamon", "Cinnamon"}, {"cinnamon-settings", "notifications"}},
      {{"MATE"}, {"mate-notification-properties"}},
  };
  std::vector<std::string> current;
  if (const char* desktops = g_getenv("XDG_CURRENT_DESKTOP")) {
    gchar** names = g_strsplit(desktops, ":", -1);
    for (gchar** name = names; *name; ++name) current.emplace_back(*name);
    g_strfreev(names);
  }
  auto launch = [](const Settings& settings) {
    g_autofree gchar* program = g_find_program_in_path(settings.command.front());
    if (program == nullptr) return false;
    std::vector<gchar*> argv{program};
    for (size_t i = 1; i < settings.command.size(); ++i)
      argv.push_back(const_cast<gchar*>(settings.command[i]));
    argv.push_back(nullptr);
    // The settings app's own messages don't belong in the app's output.
    auto flags = static_cast<GSpawnFlags>(G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL);
    return g_spawn_async(nullptr, argv.data(), nullptr, flags, nullptr, nullptr, nullptr,
                         nullptr) == TRUE;
  };
  // The current desktop's first, else any one installed.
  for (const auto& settings : kSettings)
    for (const char* desktop : settings.desktops)
      if (std::find(current.begin(), current.end(), desktop) != current.end() &&
          launch(settings))
        return true;
  for (const auto& settings : kSettings)
    if (launch(settings)) return true;
  return false;
}

bool FreedesktopPresenter::Connect() {
  if (bus_ == nullptr) {
    GError* error = nullptr;
    bus_ = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
    if (bus_ == nullptr) {
      g_clear_error(&error);
      return false;
    }
  }
  if (serverReachable_) {
    ConnectKeeper();
    return true;
  }

  // Also starts a D-Bus-activated server that is not running yet.
  GError* error = nullptr;
  GVariant* reply = g_dbus_connection_call_sync(
      bus_, kBusName, kObjectPath, kInterface, "GetCapabilities", nullptr,
      G_VARIANT_TYPE("(as)"), G_DBUS_CALL_FLAGS_NONE, 5000, nullptr, &error);
  if (reply == nullptr) {
    g_clear_error(&error);
    return false;
  }
  GVariantIter* iter = nullptr;
  const gchar* capability = nullptr;
  g_variant_get(reply, "(as)", &iter);
  while (g_variant_iter_loop(iter, "&s", &capability)) capabilities_.insert(capability);
  g_variant_iter_free(iter);
  g_variant_unref(reply);

  // What the server name tells: the spec has no capability for the "value"
  // hint (these servers draw it as a progress bar; elsewhere the body shows
  // it).
  GVariant* info = g_dbus_connection_call_sync(
      bus_, kBusName, kObjectPath, kInterface, "GetServerInformation", nullptr,
      G_VARIANT_TYPE("(ssss)"), G_DBUS_CALL_FLAGS_NONE, 5000, nullptr, nullptr);
  if (info != nullptr) {
    const gchar* name = nullptr;
    g_variant_get(info, "(&s&s&s&s)", &name, nullptr, nullptr, nullptr);
    static const std::set<std::string> kDrawProgress = {
        "Plasma", "dunst", "Xfce Notify Daemon", "mako", "SwayNotificationCenter"};
    if (name && kDrawProgress.count(name)) capabilities_.insert(awn::Freedesktop::kDrawsProgress);
    g_variant_unref(info);
  }
  serverReachable_ = true;
  ConnectKeeper();
  return true;
}

// MARK: - Keeper

bool FreedesktopPresenter::CallKeeper(const char* method, GVariant* parameters, GVariant** reply) {
  GVariant* answer = g_dbus_connection_call_sync(
      bus_, keeper_.c_str(), keeper::kObjectPath, keeper::kInterface, method, parameters, nullptr,
      G_DBUS_CALL_FLAGS_NO_AUTO_START, 1000, nullptr, nullptr);
  if (answer == nullptr) return false;
  if (reply)
    *reply = answer;
  else
    g_variant_unref(answer);
  return true;
}

void FreedesktopPresenter::ConnectKeeper() {
  if (!keeper_.empty() || local_) return;
  GVariant* hello = nullptr;
  keeper_ = keeper::BusName(appId_);
  if (!keeper_.empty()) {
    bool reached = CallKeeper("Hello", nullptr, &hello);
    if (!reached && keeper::Spawn(appId_)) {
      for (int attempt = 0; attempt < kKeeperStartAttempts && !reached; ++attempt) {
        g_usleep(kKeeperStartInterval);
        reached = CallKeeper("Hello", nullptr, &hello);
      }
    }
    if (!reached) keeper_.clear();
  }

  if (keeper_.empty()) {
    // No keeper process (no valid application id, or it can't start): the
    // notifications leave the screen with the app on GNOME.
    NotificationKeeper::Listener listener;
    listener.onActivated = [this](int64_t, const awn::Activation& activation, bool,
                                  const std::string& token) { OnActivated(activation, token); };
    listener.onClosed = [this](int64_t id, bool byUser) { OnClosed(id, byUser); };
    local_ = std::make_unique<NotificationKeeper>(bus_, std::move(listener));
    return;
  }

  // What is on screen already (shown before this instance started).
  GVariantIter* ids = nullptr;
  gint64 id = 0;
  g_variant_get(hello, "(ax)", &ids);
  while (g_variant_iter_loop(ids, "x", &id)) delivered_.insert(id);
  g_variant_iter_free(ids);
  g_variant_unref(hello);

  // The keeper sends its signals to this instance alone.
  keeperSubscription_ = g_dbus_connection_signal_subscribe(
      bus_, nullptr, keeper::kInterface, nullptr, keeper::kObjectPath, nullptr,
      G_DBUS_SIGNAL_FLAGS_NONE,
      [](GDBusConnection*, const gchar*, const gchar*, const gchar*, const gchar* signal,
         GVariant* parameters, gpointer self) {
        static_cast<FreedesktopPresenter*>(self)->OnKeeperSignal(signal, parameters);
      },
      this, nullptr);
  // Should it end (it never quits while this instance runs), the next
  // notification starts it again.
  keeperWatch_ = g_bus_watch_name_on_connection(
      bus_, keeper_.c_str(), G_BUS_NAME_WATCHER_FLAGS_NONE, nullptr,
      [](GDBusConnection*, const gchar*, gpointer data) {
        auto* self = static_cast<FreedesktopPresenter*>(data);
        if (self->keeper_.empty()) return;
        self->keeper_.clear();
        g_dbus_connection_signal_unsubscribe(self->bus_, self->keeperSubscription_);
        self->keeperSubscription_ = 0;
        g_bus_unwatch_name(self->keeperWatch_);
        self->keeperWatch_ = 0;
        self->delivered_.clear();
      },
      this, nullptr);
}

void FreedesktopPresenter::OnKeeperSignal(const gchar* signal, GVariant* parameters) {
  std::string name = signal;
  if (name == "Activated" && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(xsa{ss}s)"))) {
    gint64 id = 0;
    const gchar* arguments = nullptr;
    GVariantIter* inputs = nullptr;
    const gchar* token = nullptr;
    g_variant_get(parameters, "(x&sa{ss}&s)", &id, &arguments, &inputs, &token);
    awn::Activation activation;
    activation.arguments = arguments;
    const gchar *key = nullptr, *text = nullptr;
    while (g_variant_iter_loop(inputs, "{&s&s}", &key, &text)) activation.userInputs[key] = text;
    g_variant_iter_free(inputs);
    OnActivated(activation, token);
  } else if (name == "Closed" && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(xb)"))) {
    gint64 id = 0;
    gboolean byUser = FALSE;
    g_variant_get(parameters, "(xb)", &id, &byUser);
    OnClosed(id, byUser);
  }
}

void FreedesktopPresenter::OnActivated(const awn::Activation& activation,
                                       const std::string& token) {
  if (callbacks_.onActivated) callbacks_.onActivated(activation, token);
}

void FreedesktopPresenter::OnClosed(int64_t id, bool byUser) {
  delivered_.erase(id);
  if (byUser && callbacks_.onDismissed) callbacks_.onDismissed(id);
}

// MARK: - Present

void FreedesktopPresenter::present(const awn::BuiltNotification& built,
                                   std::function<void(bool)> done) {
  // Replace whatever this id scheduled before.
  removePending({built.id});

  auto now = awn::DateUtils::now();
  if (built.fireDate && *built.fireDate > now) {
    Pending pending;
    pending.model = built.model;
    pending.dates.push_back(*built.fireDate);
    for (const auto& date : built.repeatDates)
      if (date > now) pending.dates.push_back(date);
    std::sort(pending.dates.begin(), pending.dates.end());
    pending.dates.erase(std::unique(pending.dates.begin(), pending.dates.end()),
                        pending.dates.end());
    pending_[built.id] = std::move(pending);
    SavePending();
    ArmTimer();
    done(true);
    return;
  }
  Show(built.id, built.model, std::move(done));
}

void FreedesktopPresenter::Show(int64_t id, const awn::ValueMap& model,
                                std::function<void(bool)> done) {
  if (!Connect()) {
    done(false);
    return;
  }
  awn::ValueMap content = awn::NotificationBuilder::content(model);
  std::string largeIcon = awn::getString(content, awn::defs::NOTIFICATION_LARGE_ICON).value_or("");
  std::string bigPicture =
      awn::getString(content, awn::defs::NOTIFICATION_BIG_PICTURE).value_or("");
  bool silent = callbacks_.isSilent ? callbacks_.isSilent(model) : false;
  std::string importance = callbacks_.importance ? callbacks_.importance(model) : "Default";

  // Resolve (download) the images off the platform thread, then notify on it.
  std::weak_ptr<FreedesktopPresenter> weak = weak_from_this();
  std::thread([weak, id, model, largeIcon, bigPicture, silent, importance, done]() {
    awn::FreedesktopImages images;
    std::shared_ptr<GlibDispatcher> dispatcher;
    if (auto self = weak.lock()) {
      images.largeIcon = self->images_.Resolve(largeIcon);
      images.bigPicture = self->images_.Resolve(bigPicture);
      dispatcher = self->dispatcher_;
    }
    if (!dispatcher) return;
    dispatcher->post([weak, id, model, images, silent, importance, done]() {
      auto self = weak.lock();
      if (!self) return;
      self->Notify(id,
                   awn::Freedesktop::render(model, images, silent, importance,
                                            self->capabilities_),
                   done);
    });
  }).detach();
}

void FreedesktopPresenter::Notify(int64_t id, const awn::FreedesktopNotification& n,
                                  std::function<void(bool)> done) {
  GVariantBuilder actions;
  g_variant_builder_init(&actions, G_VARIANT_TYPE("as"));
  for (const auto& [key, label] : n.actions) {
    g_variant_builder_add(&actions, "s", key.c_str());
    g_variant_builder_add(&actions, "s", label.c_str());
  }

  GVariantBuilder hints;
  g_variant_builder_init(&hints, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&hints, "{sv}", "urgency",
                        g_variant_new_byte(static_cast<guchar>(n.urgency)));
  g_variant_builder_add(&hints, "{sv}", "desktop-entry", g_variant_new_string(appId_.c_str()));
  g_variant_builder_add(&hints, "{sv}", "sender-pid",
                        g_variant_new_int64(static_cast<gint64>(getpid())));
  if (!n.imagePath.empty())
    g_variant_builder_add(&hints, "{sv}", "image-path", g_variant_new_string(n.imagePath.c_str()));
  if (!n.category.empty())
    g_variant_builder_add(&hints, "{sv}", "category", g_variant_new_string(n.category.c_str()));
  if (n.suppressSound)
    g_variant_builder_add(&hints, "{sv}", "suppress-sound", g_variant_new_boolean(TRUE));
  if (!n.soundName.empty())
    g_variant_builder_add(&hints, "{sv}", "sound-name", g_variant_new_string(n.soundName.c_str()));
  if (n.resident) g_variant_builder_add(&hints, "{sv}", "resident", g_variant_new_boolean(TRUE));
  if (!n.inlineReplyAction.empty())
    g_variant_builder_add(&hints, "{sv}", "x-kde-reply-placeholder-text",
                          g_variant_new_string(n.inlineReplyPlaceholder.c_str()));
  if (n.progress >= 0)
    g_variant_builder_add(&hints, "{sv}", "value", g_variant_new_int32(n.progress));
  if (n.actionIcons)
    g_variant_builder_add(&hints, "{sv}", "action-icons", g_variant_new_boolean(TRUE));

  // The keeper sets replaces_id.
  GVariant* notify =
      g_variant_new("(susssasa{sv}i)", appId_.c_str(), 0u, n.appIcon.c_str(), n.summary.c_str(),
                    n.body.c_str(), &actions, &hints, -1);
  NotificationKeeper::Extras extras{n.inlineReplyAction, n.actionTargets, n.silentActions};

  std::weak_ptr<FreedesktopPresenter> weak = weak_from_this();
  if (local_) {
    local_->Notify(id, notify, std::move(extras), [weak, id, done](bool shown) {
      if (auto self = weak.lock(); self && shown) self->delivered_.insert(id);
      if (done) done(shown);
    });
    return;
  }
  auto* context = new CallContext{weak, id, std::move(done)};
  GVariant* packed = NotificationKeeper::Pack(id, notify, extras);
  g_dbus_connection_call(
      bus_, keeper_.c_str(), keeper::kObjectPath, keeper::kInterface, "Notify",
      g_variant_new_tuple(&packed, 1), G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, -1,
      nullptr,
      [](GObject* source, GAsyncResult* result, gpointer data) {
        std::unique_ptr<CallContext> context(static_cast<CallContext*>(data));
        GVariant* reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, nullptr);
        gboolean shown = FALSE;
        if (reply != nullptr) {
          g_variant_get(reply, "(b)", &shown);
          g_variant_unref(reply);
        }
        auto self = context->presenter.lock();
        if (self && shown) self->delivered_.insert(context->id);
        if (context->done) context->done(shown && self);
      },
      context);
}

void FreedesktopPresenter::Close(int64_t id) {
  delivered_.erase(id);
  if (local_) {
    local_->Close(id);
  } else if (!keeper_.empty()) {
    g_dbus_connection_call(bus_, keeper_.c_str(), keeper::kObjectPath, keeper::kInterface, "Close",
                           g_variant_new("(x)", static_cast<gint64>(id)), nullptr,
                           G_DBUS_CALL_FLAGS_NO_AUTO_START, -1, nullptr, nullptr, nullptr);
  }
}

// MARK: - Remove / query

void FreedesktopPresenter::removeDelivered(const std::vector<int64_t>& ids) {
  for (auto id : ids)
    if (delivered_.count(id)) Close(id);
}

void FreedesktopPresenter::removeAllDelivered() {
  delivered_.clear();
  if (local_) {
    local_->CloseAll();
  } else if (!keeper_.empty()) {
    g_dbus_connection_call(bus_, keeper_.c_str(), keeper::kObjectPath, keeper::kInterface,
                           "CloseAll", nullptr, nullptr, G_DBUS_CALL_FLAGS_NO_AUTO_START, -1,
                           nullptr, nullptr, nullptr);
  }
}

void FreedesktopPresenter::removePending(const std::vector<int64_t>& ids) {
  bool changed = false;
  for (auto id : ids) changed |= pending_.erase(id) > 0;
  if (!changed) return;
  SavePending();
  ArmTimer();
}

void FreedesktopPresenter::removeAllPending() {
  if (pending_.empty()) return;
  pending_.clear();
  SavePending();
  ArmTimer();
}

std::vector<int64_t> FreedesktopPresenter::deliveredIds() {
  return std::vector<int64_t>(delivered_.begin(), delivered_.end());
}

std::vector<int64_t> FreedesktopPresenter::pendingIds() {
  // One entry per armed occurrence, as the schedules top-up counts them.
  std::vector<int64_t> ids;
  for (const auto& [id, pending] : pending_) ids.insert(ids.end(), pending.dates.size(), id);
  return ids;
}

// MARK: - Schedules (this presenter's own timer)

void FreedesktopPresenter::ArmTimer() {
  if (timer_ != 0) {
    dispatcher_->CancelDelayed(timer_);
    timer_ = 0;
  }
  std::optional<awn::TimePoint> earliest;
  for (const auto& [id, pending] : pending_) {
    if (!pending.dates.empty() && (!earliest || pending.dates.front() < *earliest))
      earliest = pending.dates.front();
  }
  if (!earliest) return;
  auto wait = std::chrono::duration_cast<std::chrono::milliseconds>(*earliest -
                                                                    awn::DateUtils::now());
  wait = std::clamp(wait, std::chrono::milliseconds(0),
                    std::chrono::duration_cast<std::chrono::milliseconds>(kMaxTimerSleep));
  std::weak_ptr<FreedesktopPresenter> weak = weak_from_this();
  timer_ = dispatcher_->PostDelayed(wait, [weak]() {
    if (auto self = weak.lock()) {
      self->timer_ = 0;
      self->OnTimer();
    }
  });
}

void FreedesktopPresenter::OnTimer() {
  auto now = awn::DateUtils::now();
  std::vector<std::pair<int64_t, awn::ValueMap>> due;
  std::vector<int64_t> hidden;
  for (auto it = pending_.begin(); it != pending_.end();) {
    auto& dates = it->second.dates;
    auto firstFuture = std::upper_bound(dates.begin(), dates.end(), now);
    if (firstFuture != dates.begin()) {
      // Occurrences missed together (the app was closed) replace each other on
      // screen anyway: show the latest once.
      // Missed with the app closed (terminated): always shown, as 0.12.1.
      bool missed = *std::prev(firstFuture) < started_;
      if (!missed && callbacks_.shouldDisplay && !callbacks_.shouldDisplay(it->second.model))
        hidden.push_back(it->first);
      else
        due.emplace_back(it->first, it->second.model);
      dates.erase(dates.begin(), firstFuture);
    }
    it = dates.empty() ? pending_.erase(it) : std::next(it);
  }
  if (!due.empty() || !hidden.empty()) SavePending();
  ArmTimer();

  for (int64_t id : hidden)
    if (callbacks_.onDisplayed) callbacks_.onDisplayed(id);
  std::weak_ptr<FreedesktopPresenter> weak = weak_from_this();
  for (const auto& [id, model] : due) {
    int64_t shownId = id;
    Show(id, model, [weak, shownId](bool shown) {
      auto self = weak.lock();
      if (shown && self && self->callbacks_.onDisplayed) self->callbacks_.onDisplayed(shownId);
    });
  }
}

void FreedesktopPresenter::LoadPending() {
  std::ifstream file(dataDirectory_ / "schedules.json");
  if (!file) return;
  std::stringstream text;
  text << file.rdbuf();
  auto decoded = awn::Json::decode(text.str());
  if (!decoded) return;
  for (const auto& [key, entry] : decoded->map()) {
    auto id = awn::Value(key).asInt();
    if (!id) continue;
    Pending pending;
    pending.model = awn::getMap(entry.map(), "model");
    for (const auto& date : awn::getList(entry.map(), "dates")) {
      if (auto text = date.asString())
        if (auto parsed = awn::DateUtils::parseUtc(*text)) pending.dates.push_back(*parsed);
    }
    std::sort(pending.dates.begin(), pending.dates.end());
    if (!pending.dates.empty()) pending_[*id] = std::move(pending);
  }
}

void FreedesktopPresenter::SavePending() const {
  awn::ValueMap root;
  for (const auto& [id, pending] : pending_) {
    awn::ValueList dates;
    for (const auto& date : pending.dates) dates.push_back(awn::DateUtils::formatUtc(date));
    root[std::to_string(id)] = awn::ValueMap{{"dates", dates}, {"model", pending.model}};
  }
  std::error_code ec;
  std::filesystem::create_directories(dataDirectory_, ec);
  auto target = dataDirectory_ / "schedules.json";
  auto partial = target;
  partial += ".part";
  {
    std::ofstream file(partial, std::ios::trunc);
    if (!file) return;
    file << awn::Json::encode(awn::Value(root));
  }
  std::filesystem::rename(partial, target, ec);
}

// MARK: - Permission / platform

bool FreedesktopPresenter::isAllowed() {
  // Linux has no per-app notification permission an app can read: allowed is
  // having a notification server to talk to.
  return Connect();
}

void FreedesktopPresenter::requestPermission(std::function<void(bool)> done) {
  done(isAllowed());
}

std::string FreedesktopPresenter::localTimeZone() {
  static const std::string zone = linux_platform::LocalTimeZone();
  return zone;
}

bool FreedesktopPresenter::isKnownTimeZone(const std::string& zone) {
  return linux_platform::IsKnownTimeZone(zone);
}

int64_t FreedesktopPresenter::utcOffset(const std::string& zone, awn::TimePoint utc) {
  return linux_platform::UtcOffset(zone, utc);
}

std::string FreedesktopPresenter::systemLanguage() { return linux_platform::SystemLanguage(); }

}  // namespace awesome_notifications
