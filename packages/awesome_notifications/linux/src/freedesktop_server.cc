#include "freedesktop_server.h"

#include <unistd.h>

namespace awesome_notifications {
namespace freedesktop_server {

namespace {

constexpr const char* kBusName = "org.freedesktop.Notifications";
constexpr const char* kObjectPath = "/org/freedesktop/Notifications";
constexpr const char* kInterface = "org.freedesktop.Notifications";

}  // namespace

std::optional<std::set<std::string>> Capabilities(GDBusConnection* bus) {
  GError* error = nullptr;
  GVariant* reply = g_dbus_connection_call_sync(bus, kBusName, kObjectPath, kInterface,
                                                "GetCapabilities", nullptr, G_VARIANT_TYPE("(as)"),
                                                G_DBUS_CALL_FLAGS_NONE, 5000, nullptr, &error);
  if (reply == nullptr) {
    g_clear_error(&error);
    return std::nullopt;
  }
  std::set<std::string> capabilities;
  GVariantIter* iter = nullptr;
  const gchar* capability = nullptr;
  g_variant_get(reply, "(as)", &iter);
  while (g_variant_iter_loop(iter, "&s", &capability)) capabilities.insert(capability);
  g_variant_iter_free(iter);
  g_variant_unref(reply);

  // What the server name tells: the spec has no capability for the "value"
  // hint (these servers draw it as a progress bar; elsewhere the body shows
  // it).
  GVariant* info = g_dbus_connection_call_sync(
      bus, kBusName, kObjectPath, kInterface, "GetServerInformation", nullptr,
      G_VARIANT_TYPE("(ssss)"), G_DBUS_CALL_FLAGS_NONE, 5000, nullptr, nullptr);
  if (info != nullptr) {
    const gchar* name = nullptr;
    g_variant_get(info, "(&s&s&s&s)", &name, nullptr, nullptr, nullptr);
    static const std::set<std::string> kDrawProgress = {
        "Plasma", "dunst", "Xfce Notify Daemon", "mako", "SwayNotificationCenter"};
    if (name && kDrawProgress.count(name)) capabilities.insert(awn::Freedesktop::kDrawsProgress);
    g_variant_unref(info);
  }
  return capabilities;
}

GVariant* NotifyParameters(const std::string& appId, const awn::FreedesktopNotification& n,
                           NotificationKeeper::Extras* extras) {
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
  g_variant_builder_add(&hints, "{sv}", "desktop-entry", g_variant_new_string(appId.c_str()));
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

  if (extras) *extras = NotificationKeeper::Extras{n.inlineReplyAction, n.actionTargets,
                                                   n.silentActions};
  return g_variant_new("(susssasa{sv}i)", appId.c_str(), 0u, n.appIcon.c_str(), n.summary.c_str(),
                       n.body.c_str(), &actions, &hints, -1);
}

}  // namespace freedesktop_server
}  // namespace awesome_notifications
