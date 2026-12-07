#include "include/awesome_notifications_chat/awesome_notifications_chat_plugin.h"

#include <flutter_linux/flutter_linux.h>
#include <gio/gio.h>

#include <cstring>

#include "awn_chat/chat.h"

#define AWESOME_NOTIFICATIONS_CHAT_PLUGIN(obj)                                     \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), awesome_notifications_chat_plugin_get_type(), \
                              AwesomeNotificationsChatPlugin))

struct _AwesomeNotificationsChatPlugin {
  GObject parent_instance;
};

G_DEFINE_TYPE(AwesomeNotificationsChatPlugin, awesome_notifications_chat_plugin,
              g_object_get_type())

static void awesome_notifications_chat_plugin_class_init(
    AwesomeNotificationsChatPluginClass* klass) {}

static void awesome_notifications_chat_plugin_init(AwesomeNotificationsChatPlugin* self) {}

namespace {

/// Whether the notification server takes typed replies ("inline-reply" in its
/// GetCapabilities, as KDE Plasma's); false when there is no server.
bool ServerTakesReplies() {
  GError* error = nullptr;
  GDBusConnection* bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  if (bus == nullptr) {
    g_clear_error(&error);
    return false;
  }
  GVariant* reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
      "org.freedesktop.Notifications", "GetCapabilities", nullptr, G_VARIANT_TYPE("(as)"),
      G_DBUS_CALL_FLAGS_NONE, 1000, nullptr, &error);
  g_object_unref(bus);
  if (reply == nullptr) {
    g_clear_error(&error);
    return false;
  }
  bool inlineReply = false;
  GVariantIter* capabilities = nullptr;
  const gchar* capability = nullptr;
  g_variant_get(reply, "(as)", &capabilities);
  while (g_variant_iter_next(capabilities, "&s", &capability)) {
    if (std::strcmp(capability, "inline-reply") == 0) inlineReply = true;
  }
  g_variant_iter_free(capabilities);
  g_variant_unref(reply);
  return inlineReply;
}

}  // namespace

void awesome_notifications_chat_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  // Conversations as freedesktop notifications; the core draws them.
  awn_chat::RegisterChat(awn::AwesomeNotifications::shared(), ServerTakesReplies);
}
