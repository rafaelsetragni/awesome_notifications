#include "keeper_process.h"

#include <gio/gio.h>
#include <unistd.h>

#include <algorithm>
#include <cstring>
#include <functional>
#include <map>
#include <memory>
#include <thread>
#include <vector>

#include "awn/awesome_notifications.h"
#include "awn/definitions.h"
#include "awn/json.h"
#include "awn/notification_store.h"
#include "awn/notification_builder.h"
#include "freedesktop_server.h"
#include "image_resolver.h"
#include "linux_platform.h"
#include "missed_events.h"
#include "notification_keeper.h"
#include "schedule_file.h"

namespace awesome_notifications {
namespace keeper {

namespace {

constexpr const char* kKeeperFlag = "--awn-notification-keeper";
constexpr const char* kLaunchFlag = "--awn-launch=";
constexpr const char* kLaunchInputFlag = "--awn-launch-input=";

/// How long the keeper waits, with nothing to keep, for an instance to call.
constexpr guint kIdleSeconds = 10;

/// The schedule timer never sleeps longer than this, so a suspend or a clock
/// change can't delay a schedule by more than it.
constexpr auto kMaxTimerSleep = std::chrono::seconds(30);

constexpr const char* kIntrospection =
    "<node>"
    "  <interface name='me.carda.AwesomeNotifications.Keeper'>"
    "    <method name='Hello'><arg type='ax' name='ids' direction='out'/></method>"
    "    <method name='Notify'>"
    "      <arg type='(x(susssasa{sv}i)sa{ss}as)' name='notification' direction='in'/>"
    "      <arg type='b' name='shown' direction='out'/>"
    "    </method>"
    "    <method name='Close'><arg type='x' name='id' direction='in'/></method>"
    "    <method name='CloseAll'/>"
    "    <method name='Push'>"
    "      <arg type='s' name='notification' direction='in'/>"
    "      <arg type='b' name='shown' direction='out'/>"
    "    </method>"
    "    <signal name='Activated'>"
    "      <arg type='x' name='id'/><arg type='s' name='arguments'/>"
    "      <arg type='a{ss}' name='inputs'/><arg type='s' name='token'/>"
    "    </signal>"
    "    <signal name='Closed'><arg type='x' name='id'/><arg type='b' name='byUser'/></signal>"
    "  </interface>"
    "</node>";

std::vector<std::string> CommandLine() {
  std::vector<std::string> args;
  gchar* contents = nullptr;
  gsize length = 0;
  if (!g_file_get_contents("/proc/self/cmdline", &contents, &length, nullptr)) return args;
  for (gsize start = 0; start < length;) {
    std::string arg(contents + start);
    start += arg.size() + 1;
    args.push_back(std::move(arg));
  }
  g_free(contents);
  return args;
}

std::string Executable() {
  gchar* path = g_file_read_link("/proc/self/exe", nullptr);
  std::string executable = path ? path : "";
  g_free(path);
  return executable;
}

void DetachChild(gpointer) { setsid(); }

/// The keeper process's D-Bus service.
class Service {
 public:
  Service(GDBusConnection* bus, GMainLoop* loop, std::string appId)
      : bus_(bus),
        loop_(loop),
        appId_(std::move(appId)),
        dataDirectory_(linux_platform::DataDirectory(appId_)),
        images_(dataDirectory_ / "images") {
    NotificationKeeper::Listener listener;
    listener.onActivated = [this](int64_t id, const awn::Activation& activation, bool silent,
                                  const std::string& token) {
      OnActivated(id, activation, silent, token);
    };
    listener.onClosed = [this](int64_t id, bool byUser) { OnClosed(id, byUser); };
    keeper_ = std::make_unique<NotificationKeeper>(bus_, std::move(listener));
  }

  void Register() {
    GDBusNodeInfo* node = g_dbus_node_info_new_for_xml(kIntrospection, nullptr);
    static const GDBusInterfaceVTable vtable = {&Service::OnCall, nullptr, nullptr, {nullptr}};
    g_dbus_connection_register_object(bus_, kObjectPath, node->interfaces[0], &vtable, this,
                                      nullptr, nullptr);
    g_dbus_node_info_unref(node);
    ArmIdleCheck();
  }

  ~Service() {
    if (scheduleTimer_ != 0) g_source_remove(scheduleTimer_);
  }

  /// This process is the app's keeper: with no instance running, it shows the
  /// schedules.
  void OnNameAcquired() {
    if (clients_.empty()) ResumeSchedules();
  }

 private:
  static void OnCall(GDBusConnection*, const gchar* sender, const gchar*, const gchar*,
                     const gchar* method, GVariant* parameters, GDBusMethodInvocation* invocation,
                     gpointer data) {
    static_cast<Service*>(data)->Call(sender, method, parameters, invocation);
  }

  void Call(const gchar* sender, const gchar* method, GVariant* parameters,
            GDBusMethodInvocation* invocation) {
    std::string name = method;
    // A push received while the app is closed: its sender isn't an instance.
    if (name == "Push") {
      const gchar* json = nullptr;
      g_variant_get(parameters, "(&s)", &json);
      g_object_ref(invocation);
      ShowPushed(json ? json : "", [this, invocation](bool shown) {
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(b)", shown));
        g_object_unref(invocation);
        CheckExit();
      });
      return;
    }
    AddClient(sender);
    if (name == "Hello") {
      GVariantBuilder ids;
      g_variant_builder_init(&ids, G_VARIANT_TYPE("ax"));
      for (auto id : keeper_->Ids()) g_variant_builder_add(&ids, "x", static_cast<gint64>(id));
      g_dbus_method_invocation_return_value(invocation, g_variant_new("(ax)", &ids));
    } else if (name == "Notify") {
      GVariant* packed = g_variant_get_child_value(parameters, 0);
      int64_t id = 0;
      GVariant* notify = nullptr;
      NotificationKeeper::Extras extras;
      NotificationKeeper::Unpack(packed, &id, &notify, &extras);
      g_variant_unref(packed);
      owners_[id] = sender;
      g_object_ref(invocation);
      ++notifying_;
      keeper_->Notify(id, notify, std::move(extras), [this, invocation](bool shown) {
        --notifying_;
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(b)", shown));
        g_object_unref(invocation);
        CheckExit();
      });
    } else if (name == "Close") {
      gint64 id = 0;
      g_variant_get(parameters, "(x)", &id);
      keeper_->Close(id);
      g_dbus_method_invocation_return_value(invocation, nullptr);
    } else if (name == "CloseAll") {
      keeper_->CloseAll();
      g_dbus_method_invocation_return_value(invocation, nullptr);
    } else {
      g_dbus_method_invocation_return_error(invocation, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_METHOD,
                                            "Unknown method %s", method);
    }
  }

  void AddClient(const gchar* sender) {
    if (sender == nullptr || clients_.count(sender)) return;
    // A running instance shows the schedules itself.
    if (clients_.empty()) PauseSchedules();
    struct Watch {
      Service* service;
      std::string name;
    };
    auto* watch = new Watch{this, sender};
    clients_[sender] = g_bus_watch_name_on_connection(
        bus_, sender, G_BUS_NAME_WATCHER_FLAGS_NONE, nullptr,
        [](GDBusConnection*, const gchar*, gpointer data) {
          auto* watch = static_cast<Watch*>(data);
          watch->service->RemoveClient(watch->name);
        },
        watch, [](gpointer data) { delete static_cast<Watch*>(data); });
  }

  void RemoveClient(const std::string& name) {
    auto it = clients_.find(name);
    if (it == clients_.end()) return;
    guint watch = it->second;
    clients_.erase(it);
    g_bus_unwatch_name(watch);
    if (clients_.empty()) ResumeSchedules();
    CheckExit();
  }

  /// The instance an event of notification `id` goes to: the one that showed
  /// it, else any one running; empty when none is.
  std::string Recipient(int64_t id) const {
    auto owner = owners_.find(id);
    if (owner != owners_.end() && clients_.count(owner->second)) return owner->second;
    return clients_.empty() ? std::string() : clients_.rbegin()->first;
  }

  void OnActivated(int64_t id, const awn::Activation& activation, bool silent,
                   const std::string& token) {
    std::string recipient = Recipient(id);
    if (recipient.empty()) {
      // The app takes what doesn't bring it forward when it starts again.
      if (silent)
        missed_events::Keep(dataDirectory_, {activation, 0});
      else
        Launch(activation, token);
      return;
    }
    GVariantBuilder inputs;
    g_variant_builder_init(&inputs, G_VARIANT_TYPE("a{ss}"));
    for (const auto& [key, text] : activation.userInputs)
      g_variant_builder_add(&inputs, "{ss}", key.c_str(), text.c_str());
    g_dbus_connection_emit_signal(
        bus_, recipient.c_str(), kObjectPath, kInterface, "Activated",
        g_variant_new("(xsa{ss}s)", static_cast<gint64>(id), activation.arguments.c_str(),
                      &inputs, token.c_str()),
        nullptr);
  }

  void OnClosed(int64_t id, bool byUser) {
    std::string recipient = Recipient(id);
    owners_.erase(id);
    if (!recipient.empty()) {
      g_dbus_connection_emit_signal(bus_, recipient.c_str(), kObjectPath, kInterface, "Closed",
                                    g_variant_new("(xb)", static_cast<gint64>(id), byUser),
                                    nullptr);
    } else if (byUser) {
      missed_events::Keep(dataDirectory_, {std::nullopt, id});
    }
    CheckExit();
  }

  /// Starts the app for an activation that arrived while it wasn't running.
  void Launch(const awn::Activation& activation, const std::string& token) {
    std::string executable = Executable();
    if (executable.empty()) return;
    std::vector<std::string> args{executable, kLaunchFlag + activation.arguments};
    for (const auto& [key, text] : activation.userInputs) args.push_back(kLaunchInputFlag + text);
    std::vector<gchar*> argv;
    for (auto& arg : args) argv.push_back(arg.data());
    argv.push_back(nullptr);
    gchar** envp = g_get_environ();
    // Lets the app's window take the focus (Wayland, X11).
    if (!token.empty()) {
      envp = g_environ_setenv(envp, "XDG_ACTIVATION_TOKEN", token.c_str(), TRUE);
      envp = g_environ_setenv(envp, "DESKTOP_STARTUP_ID", token.c_str(), TRUE);
    }
    g_spawn_async(nullptr, argv.data(), envp, G_SPAWN_DEFAULT, &DetachChild, nullptr, nullptr,
                  nullptr);
    g_strfreev(envp);
  }

  /// Quits once nothing is left to keep or to schedule and no instance runs.
  void CheckExit() {
    if (clients_.empty() && keeper_->Empty() && notifying_ == 0 && schedules_.empty())
      g_main_loop_quit(loop_);
  }

  // MARK: - Schedules (while no instance runs)

  /// Takes the schedules as the last instance left them.
  void ResumeSchedules() {
    schedules_ = schedule_file::Load(dataDirectory_);
    OnScheduleTimer();
  }

  void PauseSchedules() {
    if (scheduleTimer_ != 0) g_source_remove(scheduleTimer_);
    scheduleTimer_ = 0;
  }

  void ArmScheduleTimer() {
    PauseSchedules();
    std::optional<awn::TimePoint> earliest;
    for (const auto& [id, entry] : schedules_)
      if (!entry.dates.empty() && (!earliest || entry.dates.front() < *earliest))
        earliest = entry.dates.front();
    if (!earliest) return;
    auto wait = std::chrono::duration_cast<std::chrono::milliseconds>(*earliest -
                                                                      awn::DateUtils::now());
    wait = std::clamp(wait, std::chrono::milliseconds(0),
                      std::chrono::duration_cast<std::chrono::milliseconds>(kMaxTimerSleep));
    scheduleTimer_ = g_timeout_add(
        static_cast<guint>(wait.count()),
        [](gpointer data) {
          auto* self = static_cast<Service*>(data);
          self->scheduleTimer_ = 0;
          self->OnScheduleTimer();
          return G_SOURCE_REMOVE;
        },
        this);
  }

  void OnScheduleTimer() {
    auto due = schedule_file::TakeDue(schedules_, awn::DateUtils::now());
    if (!due.empty()) schedule_file::Save(dataDirectory_, schedules_, appId_);
    ArmScheduleTimer();
    // Shown with the app closed (terminated): always, as 0.12.1.
    for (const auto& [id, entry] : due) ShowScheduled(id, entry);
    // The last one taken: nothing more to wait for (once it is shown).
    if (!due.empty()) CheckExit();
  }

  /// Shows a schedule's occurrence; the app hears of it when it starts again.
  void ShowScheduled(int64_t id, const schedule_file::Entry& entry) {
    if (!capabilities_) capabilities_ = freedesktop_server::Capabilities(bus_);
    if (!capabilities_) return;
    Show(id, entry, false, nullptr);
  }

  /// Shows `entry` (with its images) and keeps its display for the app;
  /// `created`: it was also created while the app was closed.
  void Show(int64_t id, const schedule_file::Entry& entry, bool created,
            std::function<void(bool)> done) {
    awn::ValueMap content = awn::NotificationBuilder::content(entry.model);
    std::string largeIcon =
        awn::getString(content, awn::defs::NOTIFICATION_LARGE_ICON).value_or("");
    std::string bigPicture =
        awn::getString(content, awn::defs::NOTIFICATION_BIG_PICTURE).value_or("");
    struct Shown {
      Service* service;
      int64_t id;
      schedule_file::Entry entry;
      bool created;
      std::function<void(bool)> done;
      awn::FreedesktopImages images;
    };
    auto* shown = new Shown{this, id, entry, created, std::move(done), {}};
    // Downloads the images off the main loop; the keeper waits for it.
    ++notifying_;
    std::thread([shown, largeIcon, bigPicture]() {
      shown->images.largeIcon = shown->service->images_.Resolve(largeIcon);
      shown->images.bigPicture = shown->service->images_.Resolve(bigPicture);
      g_main_context_invoke(
          nullptr,
          [](gpointer data) {
            std::unique_ptr<Shown> shown(static_cast<Shown*>(data));
            shown->service->Notify(shown->id, shown->entry, shown->images, shown->created,
                                   std::move(shown->done));
            return G_SOURCE_REMOVE;
          },
          shown);
    }).detach();
  }

  // MARK: - Pushes (while no instance runs)

  /// The model of a pushed notification (the JSON of a notification, as
  /// createNotificationFromJsonData takes it), checked as the app checks a
  /// new one; nullopt when the app wouldn't show it.
  std::optional<awn::ValueMap> PushedModel(const std::string& json, awn::ValueMap* channel) const {
    auto value = awn::Json::decode(json);
    if (!value || !value->isMap()) return std::nullopt;
    awn::ValueMap model = value->map();
    // Values sent as JSON text (as data messages carry them).
    for (auto& [key, field] : model) {
      if (!field.isString()) continue;
      auto decoded = awn::Json::decode(*field.asString());
      if (decoded && (decoded->isMap() || decoded->isList())) field = *decoded;
    }
    awn::ValueMap content = awn::NotificationBuilder::content(model);
    if (!awn::NotificationBuilder::readId(content)) return std::nullopt;
    auto key = awn::getString(content, awn::defs::NOTIFICATION_CHANNEL_KEY);
    auto saved = key ? awn::AwesomeNotifications::savedChannel(dataDirectory_, *key) : std::nullopt;
    if (!saved ||
        awn::getString(*saved, awn::defs::NOTIFICATION_IMPORTANCE).value_or("") == "None")
      return std::nullopt;
    for (const auto& button : awn::NotificationBuilder::actionButtons(model)) {
      if (!button.isMap() ||
          awn::getString(button.map(), awn::defs::NOTIFICATION_BUTTON_KEY).value_or("").empty() ||
          awn::getString(button.map(), awn::defs::NOTIFICATION_BUTTON_LABEL).value_or("").empty())
        return std::nullopt;
    }
    *channel = *saved;
    return awn::NotificationBuilder::stampCreatedLifecycle(model, awn::LifeCycle::Terminated);
  }

  /// Shows a notification pushed while the app is closed; the app hears of
  /// its creation and display when it starts again.
  void ShowPushed(const std::string& json, std::function<void(bool)> done) {
    awn::ValueMap channel;
    auto model = PushedModel(json, &channel);
    if (!capabilities_) capabilities_ = freedesktop_server::Capabilities(bus_);
    if (!model || !capabilities_) {
      done(false);
      return;
    }
    awn::ValueMap content = awn::NotificationBuilder::content(*model);
    // 0.12.1: without a title and a body it is never shown.
    if (awn::getString(content, awn::defs::NOTIFICATION_TITLE).value_or("").empty() &&
        awn::getString(content, awn::defs::NOTIFICATION_BODY).value_or("").empty()) {
      done(false);
      return;
    }
    int64_t id = *awn::NotificationBuilder::readId(content);
    schedule_file::Entry entry;
    entry.model = *model;
    entry.silent = !awn::getBool(channel, awn::defs::NOTIFICATION_PLAY_SOUND).value_or(true);
    entry.importance =
        awn::getString(channel, awn::defs::NOTIFICATION_IMPORTANCE).value_or("Default");
    // The app reads it from its store when it starts (missed events).
    awn::NotificationStore(dataDirectory_ / "notifications.json").put(id, entry.model);
    Show(id, entry, true, std::move(done));
  }

  void Notify(int64_t id, const schedule_file::Entry& entry,
              const awn::FreedesktopImages& images, bool created,
              std::function<void(bool)> done) {
    NotificationKeeper::Extras extras;
    GVariant* notify = freedesktop_server::NotifyParameters(
        appId_,
        awn::Freedesktop::render(entry.model, images, entry.silent, entry.importance,
                                 *capabilities_),
        &extras);
    owners_.erase(id);
    keeper_->Notify(id, notify, std::move(extras), [this, id, created, done](bool shown) {
      --notifying_;
      if (shown) {
        awn::AwesomeNotifications::MissedEvent event{std::nullopt, 0, id,
                                                     awn::DateUtils::nowUtc()};
        event.created = created;
        missed_events::Keep(dataDirectory_, event);
      }
      if (done) done(shown);
      CheckExit();
    });
  }

  void ArmIdleCheck() {
    g_timeout_add_seconds(
        kIdleSeconds,
        [](gpointer data) {
          static_cast<Service*>(data)->CheckExit();
          return G_SOURCE_REMOVE;
        },
        this);
  }

  GDBusConnection* bus_;
  GMainLoop* loop_;
  std::string appId_;
  std::filesystem::path dataDirectory_;
  ImageResolver images_;
  std::unique_ptr<NotificationKeeper> keeper_;
  std::optional<std::set<std::string>> capabilities_;
  /// The schedules the keeper shows while no instance runs.
  std::map<int64_t, schedule_file::Entry> schedules_;
  guint scheduleTimer_ = 0;
  /// The running instances (unique bus names) and their name watches.
  std::map<std::string, guint> clients_;
  /// The instance that showed each notification.
  std::map<int64_t, std::string> owners_;
  /// Notify calls (and their image downloads) waiting for the server.
  int notifying_ = 0;
};

int Run(const std::string& appId) {
  std::string name = BusName(appId);
  if (name.empty()) return 1;
  GDBusConnection* bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return 1;
  GMainLoop* loop = g_main_loop_new(nullptr, FALSE);
  {
    Service service(bus, loop, appId);
    service.Register();
    struct Owner {
      Service* service;
      GMainLoop* loop;
    } owner{&service, loop};
    // Another keeper already runs for this app: leave it the work.
    guint ownerId = g_bus_own_name_on_connection(
        bus, name.c_str(), G_BUS_NAME_OWNER_FLAGS_DO_NOT_QUEUE,
        [](GDBusConnection*, const gchar*, gpointer data) {
          static_cast<Owner*>(data)->service->OnNameAcquired();
        },
        [](GDBusConnection*, const gchar*, gpointer data) {
          g_main_loop_quit(static_cast<Owner*>(data)->loop);
        },
        &owner, nullptr);
    g_main_loop_run(loop);
    g_bus_unown_name(ownerId);
  }
  g_dbus_connection_flush_sync(bus, nullptr, nullptr);
  g_main_loop_unref(loop);
  g_object_unref(bus);
  return 0;
}

}  // namespace

std::string BusName(const std::string& appId) {
  if (appId.empty()) return "";
  std::string name = appId + ".NotificationKeeper";
  return g_dbus_is_name(name.c_str()) && !g_dbus_is_unique_name(name.c_str()) ? name : "";
}

bool Spawn(const std::string& appId) {
  std::string executable = Executable();
  if (executable.empty() || BusName(appId).empty()) return false;
  std::string flag = kKeeperFlag;
  std::string id = appId;
  gchar* argv[] = {executable.data(), flag.data(), id.data(), nullptr};
  auto flags =
      static_cast<GSpawnFlags>(G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL);
  return g_spawn_async(nullptr, argv, nullptr, flags, &DetachChild, nullptr, nullptr, nullptr) ==
         TRUE;
}

std::optional<awn::Activation> LaunchActivation() {
  std::optional<awn::Activation> activation;
  std::string input;
  bool hasInput = false;
  for (const auto& arg : CommandLine()) {
    if (arg.rfind(kLaunchFlag, 0) == 0) {
      activation = awn::Activation{};
      activation->arguments = arg.substr(std::strlen(kLaunchFlag));
    } else if (arg.rfind(kLaunchInputFlag, 0) == 0) {
      input = arg.substr(std::strlen(kLaunchInputFlag));
      hasInput = true;
    }
  }
  if (activation && hasInput) {
    if (auto args = awn::LaunchArgs::decode(activation->arguments))
      activation->userInputs[args->buttonKey] = input;
  }
  return activation;
}

}  // namespace keeper
}  // namespace awesome_notifications

/// Runs the keeper instead of the app when the executable was started as one.
__attribute__((constructor)) static void AwesomeNotificationsKeeperEntry() {
  auto args = awesome_notifications::keeper::CommandLine();
  if (args.size() < 3 || args[1] != awesome_notifications::keeper::kKeeperFlag) return;
  _exit(awesome_notifications::keeper::Run(args[2]));
}
