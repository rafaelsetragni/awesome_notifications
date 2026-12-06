#include "keeper_process.h"

#include <gio/gio.h>
#include <unistd.h>

#include <cstring>
#include <map>
#include <memory>
#include <vector>

#include "linux_platform.h"
#include "missed_events.h"
#include "notification_keeper.h"

namespace awesome_notifications {
namespace keeper {

namespace {

constexpr const char* kKeeperFlag = "--awn-notification-keeper";
constexpr const char* kLaunchFlag = "--awn-launch=";
constexpr const char* kLaunchInputFlag = "--awn-launch-input=";

/// How long the keeper waits, with nothing to keep, for an instance to call.
constexpr guint kIdleSeconds = 10;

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
  Service(GDBusConnection* bus, GMainLoop* loop, std::filesystem::path dataDirectory)
      : bus_(bus), loop_(loop), dataDirectory_(std::move(dataDirectory)) {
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

 private:
  static void OnCall(GDBusConnection*, const gchar* sender, const gchar*, const gchar*,
                     const gchar* method, GVariant* parameters, GDBusMethodInvocation* invocation,
                     gpointer data) {
    static_cast<Service*>(data)->Call(sender, method, parameters, invocation);
  }

  void Call(const gchar* sender, const gchar* method, GVariant* parameters,
            GDBusMethodInvocation* invocation) {
    AddClient(sender);
    std::string name = method;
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

  /// Quits once nothing is left to keep and no instance runs.
  void CheckExit() {
    if (clients_.empty() && keeper_->Empty() && notifying_ == 0) g_main_loop_quit(loop_);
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
  std::filesystem::path dataDirectory_;
  std::unique_ptr<NotificationKeeper> keeper_;
  /// The running instances (unique bus names) and their name watches.
  std::map<std::string, guint> clients_;
  /// The instance that showed each notification.
  std::map<int64_t, std::string> owners_;
  /// Notify calls waiting for the server.
  int notifying_ = 0;
};

int Run(const std::string& appId) {
  std::string name = BusName(appId);
  if (name.empty()) return 1;
  GDBusConnection* bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return 1;
  GMainLoop* loop = g_main_loop_new(nullptr, FALSE);
  {
    Service service(bus, loop, linux_platform::DataDirectory(appId));
    service.Register();
    // Another keeper already runs for this app: leave it the work.
    guint owner = g_bus_own_name_on_connection(
        bus, name.c_str(), G_BUS_NAME_OWNER_FLAGS_DO_NOT_QUEUE, nullptr,
        [](GDBusConnection*, const gchar*, gpointer loop) {
          g_main_loop_quit(static_cast<GMainLoop*>(loop));
        },
        loop, nullptr);
    g_main_loop_run(loop);
    g_bus_unown_name(owner);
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
