#include "awesome_notifications_chat_plugin.h"

#include <memory>

#include "awn_chat/chat.h"

namespace awesome_notifications_chat {

// static
void AwesomeNotificationsChatPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  // Toasts take typed replies (an input box bound to the button).
  awn_chat::RegisterChat(awn::AwesomeNotifications::shared(), [] { return true; });
  registrar->AddPlugin(std::make_unique<AwesomeNotificationsChatPlugin>());
}

}  // namespace awesome_notifications_chat
