#ifndef FLUTTER_PLUGIN_AWESOME_NOTIFICATIONS_WNS_PLUGIN_H_
#define FLUTTER_PLUGIN_AWESOME_NOTIFICATIONS_WNS_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <windows.h>

#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>

namespace awesome_notifications_wns {

/// WNS through the Windows App SDK (`Microsoft.Windows.PushNotifications`):
/// the channel of the Azure app, and the raw pushes, handed to Dart as text.
/// Dart decides what a push is (a notification for the core, or data).
class AwesomeNotificationsWnsPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  AwesomeNotificationsWnsPlugin(flutter::PluginRegistrarWindows* registrar,
                                std::unique_ptr<flutter::MethodChannel<>> channel);
  ~AwesomeNotificationsWnsPlugin() override;

  AwesomeNotificationsWnsPlugin(const AwesomeNotificationsWnsPlugin&) = delete;
  AwesomeNotificationsWnsPlugin& operator=(const AwesomeNotificationsWnsPlugin&) = delete;

 private:
  void HandleMethodCall(const flutter::MethodCall<>& call,
                        std::unique_ptr<flutter::MethodResult<>> result);

  /// Starts the Windows App Runtime (unpackaged apps) and the push service.
  bool Initialize(const std::wstring& azure_app_id, std::string* error);
  void RequestChannel(std::shared_ptr<flutter::MethodResult<>> result);

  /// A push for Dart: delivered now, or kept until Dart initializes.
  void Deliver(std::string payload, bool launched);

  /// Runs `work` on the platform thread (any thread may call it).
  void Post(std::function<void()> work);
  std::optional<LRESULT> HandleWindowMessage(UINT message);

  flutter::PluginRegistrarWindows* registrar_;
  std::unique_ptr<flutter::MethodChannel<>> channel_;
  int window_proc_id_ = -1;
  UINT dispatch_message_;
  HWND window_ = nullptr;

  std::mutex mutex_;
  std::deque<std::function<void()>> queue_;

  bool bootstrapped_ = false;
  bool registered_ = false;
  bool dart_ready_ = false;
  std::wstring azure_app_id_;
  std::deque<std::pair<std::string, bool>> pending_;
  /// The push that started the app (packaged apps), read once at startup.
  std::optional<std::string> launch_payload_;
};

}  // namespace awesome_notifications_wns

#endif  // FLUTTER_PLUGIN_AWESOME_NOTIFICATIONS_WNS_PLUGIN_H_
