#ifndef FLUTTER_PLUGIN_AWESOME_NOTIFICATIONS_CHAT_PLUGIN_H_
#define FLUTTER_PLUGIN_AWESOME_NOTIFICATIONS_CHAT_PLUGIN_H_

#include <flutter/plugin_registrar_windows.h>

namespace awesome_notifications_chat {

/// Windows side of the chat decorator. It has no channel of its own: the
/// Dart side talks through the core `awesome_notifications` channel, so this
/// only registers the chat builder decorator and method handler in the
/// core's registries (shared through the core plugin's DLL).
class AwesomeNotificationsChatPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  AwesomeNotificationsChatPlugin() = default;
  virtual ~AwesomeNotificationsChatPlugin() = default;

  AwesomeNotificationsChatPlugin(const AwesomeNotificationsChatPlugin&) = delete;
  AwesomeNotificationsChatPlugin& operator=(const AwesomeNotificationsChatPlugin&) =
      delete;
};

}  // namespace awesome_notifications_chat

#endif  // FLUTTER_PLUGIN_AWESOME_NOTIFICATIONS_CHAT_PLUGIN_H_
