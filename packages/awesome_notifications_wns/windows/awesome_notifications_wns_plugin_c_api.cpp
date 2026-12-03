#include "include/awesome_notifications_wns/awesome_notifications_wns_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "awesome_notifications_wns_plugin.h"

void AwesomeNotificationsWnsPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  awesome_notifications_wns::AwesomeNotificationsWnsPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
