#include "push_receiver.h"

#include <gio/gio.h>
#include <unistd.h>

#include <cstring>
#include <fstream>
#include <functional>
#include <iterator>
#include <string>
#include <vector>

#include "awn/json.h"
#include "push_inbox.h"
#include "web_push.h"

namespace awesome_notifications_unifiedpush {

namespace {

constexpr const char* kConnectorPath = "/org/unifiedpush/Connector";
constexpr const char* kKeeperFlag = "--awn-notification-keeper";
constexpr const char* kKeeperPath = "/me/carda/AwesomeNotifications/Keeper";
constexpr const char* kKeeperInterface = "me.carda.AwesomeNotifications.Keeper";

/// How long the receiver waits for another call before it quits.
constexpr guint kIdleSeconds = 10;
/// How long the keeper has to start.
constexpr guint kKeeperStartSeconds = 5;

constexpr const char* kConnectorXml =
    "<node>"
    "  <interface name='org.unifiedpush.Connector2'>"
    "    <method name='Message'>"
    "      <arg type='a{sv}' name='args' direction='in'/>"
    "      <arg type='a{sv}' name='result' direction='out'/>"
    "    </method>"
    "    <method name='NewEndpoint'>"
    "      <arg type='a{sv}' name='args' direction='in'/>"
    "      <arg type='a{sv}' name='result' direction='out'/>"
    "    </method>"
    "    <method name='Unregistered'>"
    "      <arg type='a{sv}' name='args' direction='in'/>"
    "      <arg type='a{sv}' name='result' direction='out'/>"
    "    </method>"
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

void DetachChild(gpointer) { setsid(); }

const gchar* LookupString(GVariant* dict, const gchar* key) {
  const gchar* value = nullptr;
  if (!g_variant_lookup(dict, key, "&s", &value)) return nullptr;
  return value;
}

awn::ValueMap ReadState(const std::string& appId) {
  std::ifstream in(push_inbox::StatePath(appId));
  if (!in) return {};
  std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
  auto state = awn::Json::decode(text);
  return state && state->isMap() ? state->map() : awn::ValueMap();
}

std::optional<WebPushKeys> KeysOf(const awn::ValueMap& state) {
  awn::ValueMap map = awn::getMap(state, "keys");
  auto privateKey = Base64UrlDecode(awn::getString(map, "privateKey").value_or(""));
  auto publicKey = Base64UrlDecode(awn::getString(map, "publicKey").value_or(""));
  auto auth = Base64UrlDecode(awn::getString(map, "auth").value_or(""));
  if (!privateKey || !publicKey || !auth) return std::nullopt;
  return WebPushKeys{*privateKey, *publicKey, *auth};
}

/// As PushPayload.isNotification in Dart.
bool IsNotification(const std::optional<awn::Value>& json) {
  if (!json || !json->isMap() || !json->map().count("content")) return false;
  const awn::Value& silent = (*json)["isSilentData"];
  return !(silent == awn::Value(true) || silent == awn::Value("true"));
}

/// As IdempotencyKeys.keyOf in Dart: the payload's key, else the message id.
std::string KeyOf(const std::optional<awn::Value>& json, const std::string& id) {
  if (json && json->isMap()) {
    auto own = awn::getString(json->map(), "idempotencyKey");
    if (own && own->find_first_not_of(" \t\r\n\f\v") != std::string::npos) return *own;
  }
  return id;
}

class Receiver {
 public:
  Receiver(GDBusConnection* bus, GMainLoop* loop, std::string appId)
      : bus_(bus), loop_(loop), appId_(std::move(appId)) {}

  bool Register() {
    GDBusNodeInfo* node = g_dbus_node_info_new_for_xml(kConnectorXml, nullptr);
    if (node == nullptr) return false;
    static const GDBusInterfaceVTable vtable = {&Receiver::OnCall, nullptr, nullptr, {nullptr}};
    guint object = g_dbus_connection_register_object(bus_, kConnectorPath, node->interfaces[0],
                                                     &vtable, this, nullptr, nullptr);
    g_dbus_node_info_unref(node);
    ArmIdle();
    return object != 0;
  }

  /// The app started and took its id over: what is under way still ends.
  void OnNameLost() {
    lost_ = true;
    CheckExit();
  }

 private:
  static void OnCall(GDBusConnection*, const gchar*, const gchar*, const gchar*,
                     const gchar* method, GVariant* parameters, GDBusMethodInvocation* invocation,
                     gpointer data) {
    static_cast<Receiver*>(data)->Call(method, parameters, invocation);
  }

  void Call(const gchar* method, GVariant* parameters, GDBusMethodInvocation* invocation) {
    GVariant* args = g_variant_get_child_value(parameters, 0);
    GVariantBuilder result;
    g_variant_builder_init(&result, G_VARIANT_TYPE("a{sv}"));
    const gchar* id = LookupString(args, "id");
    if (g_strcmp0(method, "Message") == 0 && id != nullptr)
      g_variant_builder_add(&result, "{sv}", "id", g_variant_new_string(id));
    // The distributor doesn't wait for the work.
    g_dbus_method_invocation_return_value(invocation, g_variant_new("(a{sv})", &result));

    const gchar* token = LookupString(args, "token");
    if (token != nullptr && g_utf8_validate(token, -1, nullptr) && strlen(token) <= 100) {
      awn::ValueMap arguments{{"token", awn::Value(token)}};
      if (g_strcmp0(method, "NewEndpoint") == 0) {
        const gchar* endpoint = LookupString(args, "endpoint");
        if (endpoint != nullptr && strlen(endpoint) <= 1000) {
          arguments["endpoint"] = awn::Value(endpoint);
          Keep("newEndpoint", arguments);
        }
      } else if (g_strcmp0(method, "Unregistered") == 0) {
        Keep("unregistered", arguments);
      } else if (g_strcmp0(method, "Message") == 0) {
        GVariant* message = g_variant_lookup_value(args, "message", G_VARIANT_TYPE_BYTESTRING);
        gsize size = 0;
        const auto* bytes =
            message ? static_cast<const uint8_t*>(g_variant_get_fixed_array(message, &size, 1))
                    : nullptr;
        if (bytes != nullptr && size >= 1 && size <= 4096)
          OnMessage(token, Bytes(bytes, bytes + size), id ? id : "");
        if (message != nullptr) g_variant_unref(message);
      }
    }
    g_variant_unref(args);
    ArmIdle();
  }

  void Keep(const char* method, const awn::ValueMap& arguments) {
    push_inbox::Add(appId_, {{"method", awn::Value(method)}, {"arguments", awn::Value(arguments)}});
  }

  /// Leaves the message for the app, which decrypts it in Dart.
  void KeepMessage(const std::string& token, const Bytes& body, const std::string& id) {
    gchar* encoded = g_base64_encode(body.data(), body.size());
    awn::ValueMap arguments{{"token", awn::Value(token)}, {"message", awn::Value(encoded)}};
    g_free(encoded);
    if (!id.empty()) arguments["id"] = awn::Value(id);
    Keep("message", arguments);
  }

  void OnMessage(const std::string& token, const Bytes& body, const std::string& id) {
    awn::ValueMap state = ReadState(appId_);
    // The spec: calls with another token are ignored.
    if (awn::getString(state, "token").value_or("") != token) return;
    auto keys = KeysOf(state);
    if (!keys || !Available()) {
      KeepMessage(token, body, id);
      return;
    }
    auto plain = Decrypt(*keys, body);
    if (!plain) return;  // Not for these keys: the app ignores it too.
    std::string text(plain->begin(), plain->end());
    auto json = awn::Json::decode(text);
    bool scheduled = json && json->isMap() && !awn::getMap(json->map(), "schedule").empty();
    // A data message, or a schedule, which the app's scheduling sets.
    if (!IsNotification(json) || scheduled) {
      KeepMessage(token, body, id);
      return;
    }
    std::string key = KeyOf(json, id);
    if (IsDuplicate(state, key)) return;
    ++busy_;
    ShowThroughKeeper(text, [this, token, key](bool) {
      if (!key.empty()) Keep("shown", {{"token", awn::Value(token)}, {"key", awn::Value(key)}});
      --busy_;
      ArmIdle();
    });
  }

  /// Whether the app (its recent keys) or this inbox already took `key`.
  bool IsDuplicate(const awn::ValueMap& state, const std::string& key) {
    if (key.empty()) return false;
    for (const auto& recent : awn::getList(state, "recentKeys"))
      if (recent.asString() == key) return true;
    for (const auto& call : push_inbox::Read(appId_))
      if (awn::getString(call, "method") == std::string("shown") &&
          awn::getString(awn::getMap(call, "arguments"), "key") == key)
        return true;
    return false;
  }

  // MARK: - The notification keeper

  struct KeeperCall {
    Receiver* receiver;
    std::string json;
    std::function<void(bool)> done;
    guint watch = 0;
    guint timeout = 0;
  };

  std::string KeeperName() const { return appId_ + ".NotificationKeeper"; }

  /// Has the app's keeper show `json`, starting the keeper if it isn't running.
  void ShowThroughKeeper(const std::string& json, std::function<void(bool)> done) {
    auto* call = new KeeperCall{this, json, std::move(done)};
    std::string name = KeeperName();
    if (!g_dbus_is_name(name.c_str())) {
      Finish(call, false);
      return;
    }
    call->watch = g_bus_watch_name_on_connection(
        bus_, name.c_str(), G_BUS_NAME_WATCHER_FLAGS_NONE,
        [](GDBusConnection*, const gchar*, const gchar*, gpointer data) {
          auto* call = static_cast<KeeperCall*>(data);
          if (call->watch == 0) return;
          call->receiver->SendToKeeper(call);
        },
        [](GDBusConnection*, const gchar*, gpointer data) {
          auto* call = static_cast<KeeperCall*>(data);
          if (call->watch != 0 && call->timeout == 0) call->receiver->StartKeeper(call);
        },
        call, nullptr);
  }

  void StartKeeper(KeeperCall* call) {
    gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
    if (exe == nullptr) {
      StopWatching(call);
      Finish(call, false);
      return;
    }
    gchar* argv[] = {exe, const_cast<gchar*>(kKeeperFlag), const_cast<gchar*>(appId_.c_str()),
                     nullptr};
    auto flags =
        static_cast<GSpawnFlags>(G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL);
    gboolean spawned =
        g_spawn_async(nullptr, argv, nullptr, flags, &DetachChild, nullptr, nullptr, nullptr);
    g_free(exe);
    if (!spawned) {
      StopWatching(call);
      Finish(call, false);
      return;
    }
    call->timeout = g_timeout_add_seconds(
        kKeeperStartSeconds,
        [](gpointer data) {
          auto* call = static_cast<KeeperCall*>(data);
          call->timeout = 0;
          call->receiver->StopWatching(call);
          call->receiver->Finish(call, false);
          return G_SOURCE_REMOVE;
        },
        call);
  }

  void StopWatching(KeeperCall* call) {
    if (call->watch != 0) g_bus_unwatch_name(call->watch);
    call->watch = 0;
    if (call->timeout != 0) g_source_remove(call->timeout);
    call->timeout = 0;
  }

  void SendToKeeper(KeeperCall* call) {
    StopWatching(call);
    g_dbus_connection_call(
        bus_, KeeperName().c_str(), kKeeperPath, kKeeperInterface, "Push",
        g_variant_new("(s)", call->json.c_str()), G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE,
        60000, nullptr,
        [](GObject* source, GAsyncResult* result, gpointer data) {
          auto* call = static_cast<KeeperCall*>(data);
          GVariant* reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result,
                                                          nullptr);
          gboolean shown = FALSE;
          if (reply != nullptr) {
            g_variant_get(reply, "(b)", &shown);
            g_variant_unref(reply);
          }
          call->receiver->Finish(call, shown);
        },
        call);
  }

  void Finish(KeeperCall* call, bool shown) {
    auto done = std::move(call->done);
    delete call;
    if (done) done(shown);
  }

  // MARK: - Exit

  void ArmIdle() {
    if (idle_ != 0) g_source_remove(idle_);
    idle_ = g_timeout_add_seconds(
        kIdleSeconds,
        [](gpointer data) {
          auto* self = static_cast<Receiver*>(data);
          self->idle_ = 0;
          self->idleOver_ = true;
          self->CheckExit();
          return G_SOURCE_REMOVE;
        },
        this);
    idleOver_ = false;
    CheckExit();
  }

  void CheckExit() {
    if (busy_ == 0 && (lost_ || idleOver_)) g_main_loop_quit(loop_);
  }

  GDBusConnection* bus_;
  GMainLoop* loop_;
  std::string appId_;
  int busy_ = 0;
  bool lost_ = false;
  bool idleOver_ = false;
  guint idle_ = 0;
};

int Run(const std::string& appId) {
  if (!g_dbus_is_name(appId.c_str()) || g_dbus_is_unique_name(appId.c_str())) return 1;
  GDBusConnection* bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return 1;
  GMainLoop* loop = g_main_loop_new(nullptr, FALSE);
  {
    Receiver receiver(bus, loop, appId);
    if (receiver.Register()) {
      // The app replaces it when it starts; a running app already owns it.
      guint owner = g_bus_own_name_on_connection(
          bus, appId.c_str(),
          static_cast<GBusNameOwnerFlags>(G_BUS_NAME_OWNER_FLAGS_ALLOW_REPLACEMENT |
                                          G_BUS_NAME_OWNER_FLAGS_DO_NOT_QUEUE),
          nullptr,
          [](GDBusConnection*, const gchar*, gpointer data) {
            static_cast<Receiver*>(data)->OnNameLost();
          },
          &receiver, nullptr);
      g_main_loop_run(loop);
      g_bus_unown_name(owner);
    }
  }
  g_dbus_connection_flush_sync(bus, nullptr, nullptr);
  g_main_loop_unref(loop);
  g_object_unref(bus);
  return 0;
}

}  // namespace

}  // namespace awesome_notifications_unifiedpush

/// Runs the push receiver instead of the app when the bus started the
/// executable as one.
__attribute__((constructor)) static void AwesomeNotificationsUnifiedPushReceiverEntry() {
  auto args = awesome_notifications_unifiedpush::CommandLine();
  if (args.size() < 3 || args[1] != awesome_notifications_unifiedpush::kReceiverFlag) return;
  _exit(awesome_notifications_unifiedpush::Run(args[2]));
}
