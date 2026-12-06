#include "include/awesome_notifications_unifiedpush/awesome_notifications_unifiedpush_plugin.h"

#include <flutter_linux/flutter_linux.h>
#include <gio/gio.h>
#include <glib/gstdio.h>

#include <cstring>
#include <set>
#include <string>

#include "awn/value.h"
#include "push_inbox.h"
#include "push_receiver.h"

// The connector side of UnifiedPush over D-Bus (spec DBUS_0.3.0):
//  - this app owns its application id on the session bus and exports
//    org.unifiedpush.Connector2 at /org/unifiedpush/Connector, which the
//    distributor calls (NewEndpoint, Message, Unregistered);
//  - it calls org.unifiedpush.Distributor2 at /org/unifiedpush/Distributor of
//    the chosen distributor (Register, Unregister).
// Everything else (the choice of distributor, the token, the Web Push keys
// and the decryption) is done in Dart; this side passes the calls through,
// keeping the ones that arrive before Dart listens, then the ones the push
// receiver (push_receiver.h) kept while the app was closed.

#define AWESOME_NOTIFICATIONS_UNIFIEDPUSH_PLUGIN(obj)                                     \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), awesome_notifications_unifiedpush_plugin_get_type(), \
                              AwesomeNotificationsUnifiedpushPlugin))

namespace {

constexpr const char* kChannel = "awesome_notifications_unifiedpush";
constexpr const char* kConnectorPath = "/org/unifiedpush/Connector";
constexpr const char* kConnectorInterface = "org.unifiedpush.Connector2";
constexpr const char* kDistributorPath = "/org/unifiedpush/Distributor";
constexpr const char* kDistributorInterface = "org.unifiedpush.Distributor2";
constexpr const char* kDistributorPrefix = "org.unifiedpush.Distributor.";
constexpr const char* kStateFile = "awesome_notifications_unifiedpush.json";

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

}  // namespace

struct _AwesomeNotificationsUnifiedpushPlugin {
  GObject parent_instance;
  FlMethodChannel* channel;
  GDBusConnection* bus;
  guint object_id;
  guint name_id;
  gchar* app_id;
  gboolean dart_ready;
  // Calls of the distributor kept until Dart listens: (method, arguments).
  GPtrArray* pending_methods;
  GPtrArray* pending_arguments;
};

G_DEFINE_TYPE(AwesomeNotificationsUnifiedpushPlugin, awesome_notifications_unifiedpush_plugin,
              g_object_get_type())

namespace {

/// The application id: GApplication's, else the executable's name.
gchar* ApplicationId() {
  GApplication* app = g_application_get_default();
  const gchar* id = app ? g_application_get_application_id(app) : nullptr;
  if (id != nullptr && g_dbus_is_name(id)) return g_strdup(id);
  gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  gchar* base = exe ? g_path_get_basename(exe) : g_strdup("flutter_app");
  g_free(exe);
  gchar* fallback = g_strconcat("org.flutter.", base, nullptr);
  g_free(base);
  for (gchar* c = fallback; *c; c++) {
    if (!g_ascii_isalnum(*c) && *c != '.' && *c != '_') *c = '_';
  }
  return fallback;
}

gchar* StatePath(const gchar* app_id) {
  return g_build_filename(g_get_user_data_dir(), app_id, kStateFile, nullptr);
}

/// A string of an a{sv}, or nullptr.
const gchar* LookupString(GVariant* dict, const gchar* key) {
  const gchar* value = nullptr;
  if (!g_variant_lookup(dict, key, "&s", &value)) return nullptr;
  return value;
}

void Forward(AwesomeNotificationsUnifiedpushPlugin* self, const gchar* method,
             FlValue* arguments) {
  if (!self->dart_ready) {
    g_ptr_array_add(self->pending_methods, g_strdup(method));
    g_ptr_array_add(self->pending_arguments, fl_value_ref(arguments));
    return;
  }
  fl_method_channel_invoke_method(self->channel, method, arguments, nullptr, nullptr, nullptr);
}

/// The calls the push receiver kept while the app was closed, to Dart.
void ForwardInbox(AwesomeNotificationsUnifiedpushPlugin* self) {
  for (const auto& call : awesome_notifications_unifiedpush::push_inbox::Take(self->app_id)) {
    auto method = awn::getString(call, "method");
    if (!method) continue;
    g_autoptr(FlValue) arguments = fl_value_new_map();
    for (const auto& [key, value] : awn::getMap(call, "arguments")) {
      auto text = value.asString();
      if (!text) continue;
      if (key == "message") {
        gsize size = 0;
        g_autofree guchar* bytes = g_base64_decode(text->c_str(), &size);
        fl_value_set_string_take(arguments, "message", fl_value_new_uint8_list(bytes, size));
      } else {
        fl_value_set_string_take(arguments, key.c_str(), fl_value_new_string(text->c_str()));
      }
    }
    Forward(self, method->c_str(), arguments);
  }
}

/// The distributor calls this app (it must not wait for the answer).
void OnConnectorCall(GDBusConnection*, const gchar*, const gchar*, const gchar*,
                     const gchar* method, GVariant* parameters,
                     GDBusMethodInvocation* invocation, gpointer user_data) {
  auto* self = AWESOME_NOTIFICATIONS_UNIFIEDPUSH_PLUGIN(user_data);
  GVariant* args = g_variant_get_child_value(parameters, 0);
  GVariantBuilder result;
  g_variant_builder_init(&result, G_VARIANT_TYPE("a{sv}"));

  const gchar* token = LookupString(args, "token");
  if (token != nullptr && g_utf8_validate(token, -1, nullptr) && strlen(token) <= 100) {
    g_autoptr(FlValue) value = fl_value_new_map();
    fl_value_set_string_take(value, "token", fl_value_new_string(token));
    if (g_strcmp0(method, "NewEndpoint") == 0) {
      const gchar* endpoint = LookupString(args, "endpoint");
      if (endpoint != nullptr && strlen(endpoint) <= 1000) {
        fl_value_set_string_take(value, "endpoint", fl_value_new_string(endpoint));
        Forward(self, "newEndpoint", value);
      }
    } else if (g_strcmp0(method, "Message") == 0) {
      g_autoptr(GVariant) message =
          g_variant_lookup_value(args, "message", G_VARIANT_TYPE_BYTESTRING);
      const gchar* id = LookupString(args, "id");
      gsize size = 0;
      const guint8* bytes =
          message ? static_cast<const guint8*>(g_variant_get_fixed_array(message, &size, 1))
                  : nullptr;
      if (bytes != nullptr && size >= 1 && size <= 4096) {
        fl_value_set_string_take(value, "message", fl_value_new_uint8_list(bytes, size));
        if (id != nullptr) fl_value_set_string_take(value, "id", fl_value_new_string(id));
        Forward(self, "message", value);
      }
      if (id != nullptr) g_variant_builder_add(&result, "{sv}", "id", g_variant_new_string(id));
    } else if (g_strcmp0(method, "Unregistered") == 0) {
      Forward(self, "unregistered", value);
    }
  }
  g_variant_unref(args);
  g_dbus_method_invocation_return_value(invocation, g_variant_new("(a{sv})", &result));
}

const GDBusInterfaceVTable kConnectorVTable = {OnConnectorCall, nullptr, nullptr, {nullptr}};

/// Exports the connector and owns the app id (D-Bus activation starts the
/// app by this name).
gboolean StartConnector(AwesomeNotificationsUnifiedpushPlugin* self, GError** error) {
  if (self->object_id != 0) return TRUE;
  if (self->bus == nullptr) {
    self->bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, error);
    if (self->bus == nullptr) return FALSE;
  }
  g_autoptr(GDBusNodeInfo) node = g_dbus_node_info_new_for_xml(kConnectorXml, error);
  if (node == nullptr) return FALSE;
  self->object_id = g_dbus_connection_register_object(
      self->bus, kConnectorPath, g_dbus_node_info_lookup_interface(node, kConnectorInterface),
      &kConnectorVTable, self, nullptr, error);
  if (self->object_id == 0) return FALSE;
  // A unique GApplication already owns it on this connection: owning it again
  // is harmless. A push receiver started for a push gives it over.
  self->name_id = g_bus_own_name_on_connection(self->bus, self->app_id,
                                               G_BUS_NAME_OWNER_FLAGS_REPLACE, nullptr, nullptr,
                                               nullptr, nullptr);
  return TRUE;
}

FlValue* Distributors(AwesomeNotificationsUnifiedpushPlugin* self) {
  FlValue* list = fl_value_new_list();
  if (self->bus == nullptr) self->bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (self->bus == nullptr) return list;
  std::set<std::string> names;
  for (const char* method : {"ListNames", "ListActivatableNames"}) {
    g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
        self->bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        method, nullptr, G_VARIANT_TYPE("(as)"), G_DBUS_CALL_FLAGS_NONE, 2000, nullptr, nullptr);
    if (reply == nullptr) continue;
    g_autoptr(GVariantIter) iter = nullptr;
    const gchar* name = nullptr;
    g_variant_get(reply, "(as)", &iter);
    while (g_variant_iter_next(iter, "&s", &name)) {
      if (g_str_has_prefix(name, kDistributorPrefix)) names.insert(name);
    }
  }
  for (const auto& name : names) fl_value_append_take(list, fl_value_new_string(name.c_str()));
  return list;
}

const gchar* MapString(FlValue* map, const gchar* key) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) return nullptr;
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) return nullptr;
  return fl_value_get_string(value);
}

void OnRegistered(GObject* source, GAsyncResult* result, gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autoptr(GError) error = nullptr;
  g_autoptr(GVariant) reply =
      g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
  g_autoptr(FlValue) answer = fl_value_new_map();
  if (reply == nullptr) {
    fl_value_set_string_take(answer, "success", fl_value_new_string("REGISTRATION_FAILED"));
    fl_value_set_string_take(answer, "reason", fl_value_new_string("INTERNAL_ERROR"));
  } else {
    g_autoptr(GVariant) dict = g_variant_get_child_value(reply, 0);
    const gchar* success = LookupString(dict, "success");
    const gchar* reason = LookupString(dict, "reason");
    fl_value_set_string_take(answer, "success",
                             fl_value_new_string(success ? success : "REGISTRATION_FAILED"));
    if (reason != nullptr) fl_value_set_string_take(answer, "reason", fl_value_new_string(reason));
  }
  fl_method_call_respond_success(call, answer, nullptr);
}

void CallDistributor(AwesomeNotificationsUnifiedpushPlugin* self, FlMethodCall* call,
                     const gchar* method) {
  FlValue* args = fl_method_call_get_args(call);
  const gchar* distributor = MapString(args, "distributor");
  const gchar* token = MapString(args, "token");
  if (self->bus == nullptr || distributor == nullptr || token == nullptr ||
      !g_str_has_prefix(distributor, kDistributorPrefix) || !g_dbus_is_name(distributor)) {
    fl_method_call_respond_error(call, "INVALID_ARGUMENTS",
                                 "A distributor bus name and a token are required", nullptr,
                                 nullptr);
    return;
  }
  GVariantBuilder builder;
  g_variant_builder_init(&builder, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&builder, "{sv}", "token", g_variant_new_string(token));
  if (g_strcmp0(method, "Register") == 0) {
    g_variant_builder_add(&builder, "{sv}", "service", g_variant_new_string(self->app_id));
    for (const char* key : {"description", "vapid"}) {
      const gchar* value = MapString(args, key);
      if (value != nullptr) g_variant_builder_add(&builder, "{sv}", key, g_variant_new_string(value));
    }
    g_dbus_connection_call(self->bus, distributor, kDistributorPath, kDistributorInterface,
                           method, g_variant_new("(a{sv})", &builder), G_VARIANT_TYPE("(a{sv})"),
                           G_DBUS_CALL_FLAGS_NONE, 30000, nullptr, OnRegistered,
                           g_object_ref(call));
    return;
  }
  g_dbus_connection_call(self->bus, distributor, kDistributorPath, kDistributorInterface, method,
                         g_variant_new("(a{sv})", &builder), nullptr, G_DBUS_CALL_FLAGS_NONE,
                         10000, nullptr, nullptr, nullptr);
  fl_method_call_respond_success(call, nullptr, nullptr);
}

gchar* ServiceFilePath(AwesomeNotificationsUnifiedpushPlugin* self) {
  g_autofree gchar* name = g_strconcat(self->app_id, ".service", nullptr);
  return g_build_filename(g_get_user_data_dir(), "dbus-1", "services", name, nullptr);
}

/// Writes the D-Bus service file that lets the bus start this executable, as
/// the push receiver (no window), for a push while the app is closed.
gboolean EnableActivation(AwesomeNotificationsUnifiedpushPlugin* self) {
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe == nullptr) return FALSE;
  g_autofree gchar* path = ServiceFilePath(self);
  g_autofree gchar* folder = g_path_get_dirname(path);
  if (g_mkdir_with_parents(folder, 0755) != 0) return FALSE;
  g_autofree gchar* quoted = g_shell_quote(exe);
  g_autofree gchar* content =
      g_strdup_printf("[D-BUS Service]\nName=%s\nExec=%s %s %s\n", self->app_id, quoted,
                      awesome_notifications_unifiedpush::kReceiverFlag, self->app_id);
  g_autofree gchar* current = nullptr;
  if (g_file_get_contents(path, &current, nullptr, nullptr) && g_strcmp0(current, content) == 0)
    return TRUE;
  if (!g_file_set_contents(path, content, -1, nullptr)) return FALSE;
  // The bus reads its service files again, so the app is startable now.
  if (self->bus == nullptr) self->bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (self->bus != nullptr) {
    g_autoptr(GVariant) reloaded = g_dbus_connection_call_sync(
        self->bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "ReloadConfig", nullptr, nullptr, G_DBUS_CALL_FLAGS_NONE, 5000, nullptr, nullptr);
  }
  return TRUE;
}

/// Whether the session bus can start this app for a push: it knows a D-Bus
/// service of the app's id (the app's own file, or a package's).
gboolean ActivationEnabled(AwesomeNotificationsUnifiedpushPlugin* self) {
  if (self->bus == nullptr) self->bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (self->bus == nullptr) return FALSE;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      self->bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
      "ListActivatableNames", nullptr, G_VARIANT_TYPE("(as)"), G_DBUS_CALL_FLAGS_NONE, 5000,
      nullptr, nullptr);
  if (reply == nullptr) return FALSE;
  g_autofree const gchar** names = nullptr;
  g_variant_get(reply, "(^a&s)", &names);
  return names != nullptr && g_strv_contains(names, self->app_id);
}

void HandleMethodCall(AwesomeNotificationsUnifiedpushPlugin* self, FlMethodCall* call) {
  const gchar* method = fl_method_call_get_name(call);
  if (g_strcmp0(method, "start") == 0) {
    g_autoptr(GError) error = nullptr;
    gboolean started = StartConnector(self, &error);
    if (!started && error != nullptr) {
      g_warning("awesome_notifications_unifiedpush: %s", error->message);
    }
    g_autoptr(FlValue) answer = fl_value_new_bool(started);
    fl_method_call_respond_success(call, answer, nullptr);
    if (started && !self->dart_ready) {
      self->dart_ready = TRUE;
      ForwardInbox(self);
      for (guint i = 0; i < self->pending_methods->len; i++) {
        Forward(self, static_cast<const gchar*>(g_ptr_array_index(self->pending_methods, i)),
                static_cast<FlValue*>(g_ptr_array_index(self->pending_arguments, i)));
      }
      g_ptr_array_set_size(self->pending_methods, 0);
      g_ptr_array_set_size(self->pending_arguments, 0);
    }
    return;
  }
  if (g_strcmp0(method, "distributors") == 0) {
    g_autoptr(FlValue) list = Distributors(self);
    fl_method_call_respond_success(call, list, nullptr);
    return;
  }
  if (g_strcmp0(method, "environmentDistributor") == 0) {
    const gchar* value = g_getenv("UNIFIEDPUSH_DISTRIBUTOR");
    g_autoptr(FlValue) answer =
        value != nullptr && g_str_has_prefix(value, kDistributorPrefix) ? fl_value_new_string(value)
                                                                         : fl_value_new_null();
    fl_method_call_respond_success(call, answer, nullptr);
    return;
  }
  if (g_strcmp0(method, "register") == 0) {
    CallDistributor(self, call, "Register");
    return;
  }
  if (g_strcmp0(method, "unregister") == 0) {
    CallDistributor(self, call, "Unregister");
    return;
  }
  if (g_strcmp0(method, "readState") == 0) {
    g_autofree gchar* path = StatePath(self->app_id);
    g_autofree gchar* content = nullptr;
    g_autoptr(FlValue) answer = g_file_get_contents(path, &content, nullptr, nullptr)
                                    ? fl_value_new_string(content)
                                    : fl_value_new_null();
    fl_method_call_respond_success(call, answer, nullptr);
    return;
  }
  if (g_strcmp0(method, "writeState") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    gboolean written = FALSE;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      g_autofree gchar* path = StatePath(self->app_id);
      g_autofree gchar* folder = g_path_get_dirname(path);
      // The Web Push keys are in it: only the user reads it.
      written = g_mkdir_with_parents(folder, 0700) == 0 &&
                g_file_set_contents(path, fl_value_get_string(args), -1, nullptr);
      if (written) g_chmod(path, 0600);
    }
    g_autoptr(FlValue) answer = fl_value_new_bool(written);
    fl_method_call_respond_success(call, answer, nullptr);
    return;
  }
  if (g_strcmp0(method, "enableAppActivation") == 0) {
    g_autoptr(FlValue) answer = fl_value_new_bool(EnableActivation(self));
    fl_method_call_respond_success(call, answer, nullptr);
    return;
  }
  if (g_strcmp0(method, "isAppActivationEnabled") == 0) {
    g_autoptr(FlValue) answer = fl_value_new_bool(ActivationEnabled(self));
    fl_method_call_respond_success(call, answer, nullptr);
    return;
  }
  fl_method_call_respond_not_implemented(call, nullptr);
}

void MethodCallCallback(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  HandleMethodCall(AWESOME_NOTIFICATIONS_UNIFIEDPUSH_PLUGIN(user_data), call);
}

}  // namespace

static void awesome_notifications_unifiedpush_plugin_dispose(GObject* object) {
  auto* self = AWESOME_NOTIFICATIONS_UNIFIEDPUSH_PLUGIN(object);
  if (self->name_id != 0) g_bus_unown_name(self->name_id);
  if (self->object_id != 0 && self->bus != nullptr) {
    g_dbus_connection_unregister_object(self->bus, self->object_id);
  }
  self->name_id = 0;
  self->object_id = 0;
  g_clear_object(&self->bus);
  g_clear_object(&self->channel);
  g_clear_pointer(&self->app_id, g_free);
  g_clear_pointer(&self->pending_methods, g_ptr_array_unref);
  g_clear_pointer(&self->pending_arguments, g_ptr_array_unref);
  G_OBJECT_CLASS(awesome_notifications_unifiedpush_plugin_parent_class)->dispose(object);
}

static void awesome_notifications_unifiedpush_plugin_class_init(
    AwesomeNotificationsUnifiedpushPluginClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = awesome_notifications_unifiedpush_plugin_dispose;
}

static void awesome_notifications_unifiedpush_plugin_init(
    AwesomeNotificationsUnifiedpushPlugin* self) {
  self->app_id = ApplicationId();
  self->pending_methods = g_ptr_array_new_with_free_func(g_free);
  self->pending_arguments =
      g_ptr_array_new_with_free_func(reinterpret_cast<GDestroyNotify>(fl_value_unref));
}

void awesome_notifications_unifiedpush_plugin_register_with_registrar(
    FlPluginRegistrar* registrar) {
  auto* plugin = AWESOME_NOTIFICATIONS_UNIFIEDPUSH_PLUGIN(
      g_object_new(awesome_notifications_unifiedpush_plugin_get_type(), nullptr));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  plugin->channel = fl_method_channel_new(fl_plugin_registrar_get_messenger(registrar), kChannel,
                                          FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(plugin->channel, MethodCallCallback,
                                            g_object_ref(plugin), g_object_unref);
  // The connector starts at once: the distributor may have started the app
  // for a push, which waits for Dart in `pending`.
  g_autoptr(GError) error = nullptr;
  // An activation enabled by an earlier version, or from another path, starts
  // the push receiver of this executable.
  g_autofree gchar* service = ServiceFilePath(plugin);
  if (g_file_test(service, G_FILE_TEST_EXISTS)) EnableActivation(plugin);
  if (!StartConnector(plugin, &error) && error != nullptr) {
    g_warning("awesome_notifications_unifiedpush: %s", error->message);
  }
  g_object_unref(plugin);
}
