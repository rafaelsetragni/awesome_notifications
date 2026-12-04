#include "awesome_notifications_wns_plugin.h"

// The Windows App SDK projection generated at build time (see CMakeLists.txt).
#include <appmodel.h>
#include <winrt/Microsoft.Windows.AppLifecycle.h>
#include <winrt/Microsoft.Windows.PushNotifications.h>
#include <winrt/Windows.ApplicationModel.Activation.h>
#include <winrt/Windows.Foundation.h>

#include <MddBootstrap.h>
#include <flutter/standard_method_codec.h>
#include <shlobj.h>

#include <chrono>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>
#include <utility>

namespace awesome_notifications_wns {

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using winrt::Microsoft::Windows::AppLifecycle::AppInstance;
using winrt::Microsoft::Windows::AppLifecycle::ExtendedActivationKind;
using winrt::Microsoft::Windows::PushNotifications::PushNotificationChannelStatus;
using winrt::Microsoft::Windows::PushNotifications::PushNotificationCreateChannelResult;
using winrt::Microsoft::Windows::PushNotifications::PushNotificationCreateChannelStatus;
using winrt::Microsoft::Windows::PushNotifications::PushNotificationManager;
using winrt::Microsoft::Windows::PushNotifications::PushNotificationReceivedEventArgs;

/// The Windows App Runtime major version the package is built with (the
/// minor is ignored from release 2.0 on).
constexpr UINT32 kWindowsAppSdkMajorMinor = 0x00020000;

std::string PayloadText(const winrt::com_array<uint8_t>& payload) {
  return std::string(payload.begin(), payload.end());
}

std::wstring Utf8ToWide(const std::string& text) {
  if (text.empty()) return std::wstring();
  int size = ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                                   nullptr, 0);
  std::wstring wide(size, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), wide.data(),
                        size);
  return wide;
}

std::string HresultText(winrt::hresult hr) {
  char text[32];
  snprintf(text, sizeof(text), "0x%08X", static_cast<unsigned int>(hr.value));
  return text;
}

/// The package's state file: %LOCALAPPDATA%\<executable name>\
/// awesome_notifications_wns.json (the idempotency keys of the pushes).
std::filesystem::path StatePath() {
  PWSTR local = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local))) return {};
  std::filesystem::path folder(local);
  ::CoTaskMemFree(local);
  std::wstring exe(MAX_PATH, L'\0');
  DWORD length = 0;
  while ((length = ::GetModuleFileNameW(nullptr, exe.data(), static_cast<DWORD>(exe.size()))) ==
         exe.size()) {
    exe.resize(exe.size() * 2);
  }
  exe.resize(length);
  return folder / std::filesystem::path(exe).stem() / L"awesome_notifications_wns.json";
}

/// Milliseconds since the Unix epoch of a WinRT DateTime.
int64_t UnixMillis(winrt::Windows::Foundation::DateTime time) {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             winrt::clock::to_sys(time).time_since_epoch())
      .count();
}

}  // namespace

// static
void AwesomeNotificationsWnsPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  auto channel = std::make_unique<flutter::MethodChannel<>>(
      registrar->messenger(), "awesome_notifications_wns",
      &flutter::StandardMethodCodec::GetInstance());
  auto plugin = std::make_unique<AwesomeNotificationsWnsPlugin>(registrar, std::move(channel));
  registrar->AddPlugin(std::move(plugin));
}

AwesomeNotificationsWnsPlugin::AwesomeNotificationsWnsPlugin(
    flutter::PluginRegistrarWindows* registrar, std::unique_ptr<flutter::MethodChannel<>> channel)
    : registrar_(registrar),
      channel_(std::move(channel)),
      dispatch_message_(::RegisterWindowMessageW(L"AwesomeNotificationsWnsDispatch")) {
  if (auto view = registrar_->GetView()) {
    window_ = ::GetAncestor(view->GetNativeWindow(), GA_ROOT);
  }
  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND, UINT message, WPARAM, LPARAM) { return HandleWindowMessage(message); });
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleMethodCall(call, std::move(result));
  });
}

AwesomeNotificationsWnsPlugin::~AwesomeNotificationsWnsPlugin() {
  {
    std::lock_guard<std::mutex> lock(mutex_);
    window_ = nullptr;
    queue_.clear();
  }
  if (window_proc_id_ >= 0) registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
  if (registered_) {
    try {
      PushNotificationManager::Default().Unregister();
    } catch (...) {
    }
  }
  if (bootstrapped_) MddBootstrapShutdown();
}

void AwesomeNotificationsWnsPlugin::Post(std::function<void()> work) {
  HWND window;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!window_) return;
    queue_.push_back(std::move(work));
    window = window_;
  }
  ::PostMessageW(window, dispatch_message_, 0, 0);
}

std::optional<LRESULT> AwesomeNotificationsWnsPlugin::HandleWindowMessage(UINT message) {
  if (message != dispatch_message_) return std::nullopt;
  std::deque<std::function<void()>> work;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    work.swap(queue_);
  }
  for (auto& item : work) item();
  return 0;
}

void AwesomeNotificationsWnsPlugin::Deliver(std::string payload, bool launched) {
  if (!dart_ready_) {
    pending_.emplace_back(std::move(payload), launched);
    return;
  }
  channel_->InvokeMethod("pushReceived",
                         std::make_unique<EncodableValue>(EncodableMap{
                             {EncodableValue("payload"), EncodableValue(payload)},
                             {EncodableValue("launched"), EncodableValue(launched)},
                         }));
}

bool AwesomeNotificationsWnsPlugin::Initialize(const std::wstring& azure_app_id,
                                               std::string* error) {
  if (!bootstrapped_) {
    // Unpackaged apps load the Windows App Runtime framework; packaged apps
    // already have it (no-op). Without it installed, Windows offers it.
    PACKAGE_VERSION min_version{};
    HRESULT hr = MddBootstrapInitialize2(
        kWindowsAppSdkMajorMinor, nullptr, min_version,
        MddBootstrapInitializeOptions_OnPackageIdentity_NOOP |
            MddBootstrapInitializeOptions_OnNoMatch_ShowUI);
    if (FAILED(hr)) {
      *error = "The Windows App Runtime 2 is not available (" + HresultText(hr) + ")";
      return false;
    }
    bootstrapped_ = true;
  }
  try {
    if (!PushNotificationManager::IsSupported()) {
      *error = "Push notifications are not supported on this Windows";
      return false;
    }
    azure_app_id_ = azure_app_id;
    if (!registered_) {
      // The handler first, then Register (the Windows App SDK's order).
      PushNotificationManager::Default().PushReceived(
          [this](const winrt::Windows::Foundation::IInspectable&,
                 const PushNotificationReceivedEventArgs& args) {
            std::string payload = PayloadText(args.Payload());
            Post([this, payload] { Deliver(payload, false); });
          });
      PushNotificationManager::Default().Register();
      registered_ = true;

      // A packaged app that Windows started for a push.
      auto activation = AppInstance::GetCurrent().GetActivatedEventArgs();
      if (activation.Kind() == ExtendedActivationKind::Push) {
        auto push = activation.Data().as<PushNotificationReceivedEventArgs>();
        launch_payload_ = PayloadText(push.Payload());
      }
    }
  } catch (const winrt::hresult_error& e) {
    *error = winrt::to_string(e.message()) + " (" + HresultText(e.code()) + ")";
    return false;
  }
  return true;
}

void AwesomeNotificationsWnsPlugin::RequestChannel(
    std::shared_ptr<flutter::MethodResult<>> result) {
  winrt::guid remote_id{nullptr};
  try {
    remote_id = winrt::guid(azure_app_id_);
  } catch (...) {
    result->Error("INVALID_ARGUMENTS", "The Azure app id is not a GUID");
    return;
  }
  try {
    auto operation = PushNotificationManager::Default().CreateChannelAsync(remote_id);
    operation.Completed([this, result](
                            const winrt::Windows::Foundation::IAsyncOperationWithProgress<
                                PushNotificationCreateChannelResult,
                                PushNotificationCreateChannelStatus>& async,
                            winrt::Windows::Foundation::AsyncStatus) {
      EncodableValue answer;
      std::string error;
      try {
        PushNotificationCreateChannelResult created = async.GetResults();
        if (created.Status() == PushNotificationChannelStatus::CompletedSuccess) {
          auto channel = created.Channel();
          answer = EncodableValue(EncodableMap{
              {EncodableValue("uri"),
               EncodableValue(winrt::to_string(channel.Uri().AbsoluteUri()))},
              {EncodableValue("expiration"),
               EncodableValue(UnixMillis(channel.ExpirationTime()))},
          });
        } else {
          error = "The channel could not be created (" +
                  HresultText(created.ExtendedError()) + ")";
        }
      } catch (const winrt::hresult_error& e) {
        error = winrt::to_string(e.message()) + " (" + HresultText(e.code()) + ")";
      }
      Post([result, answer, error] {
        if (error.empty()) {
          result->Success(answer);
        } else {
          result->Error("CHANNEL_FAILED", error);
        }
      });
    });
  } catch (const winrt::hresult_error& e) {
    result->Error("CHANNEL_FAILED",
                  winrt::to_string(e.message()) + " (" + HresultText(e.code()) + ")");
  }
}

void AwesomeNotificationsWnsPlugin::HandleMethodCall(
    const flutter::MethodCall<>& call, std::unique_ptr<flutter::MethodResult<>> result) {
  const std::string& method = call.method_name();
  if (method == "initialize") {
    const auto* arguments = std::get_if<EncodableMap>(call.arguments());
    std::string app_id;
    if (arguments) {
      auto found = arguments->find(EncodableValue("azureAppId"));
      if (found != arguments->end()) {
        if (const auto* text = std::get_if<std::string>(&found->second)) app_id = *text;
      }
    }
    std::string error;
    bool ok = !app_id.empty() && Initialize(Utf8ToWide(app_id), &error);
    if (!ok && !error.empty()) {
      OutputDebugStringA(("awesome_notifications_wns: " + error + "\n").c_str());
    }
    result->Success(EncodableValue(ok));
    if (ok && !dart_ready_) {
      // Dart listens now: the pushes kept until here, the launching one first.
      dart_ready_ = true;
      if (launch_payload_) {
        Deliver(*launch_payload_, true);
        launch_payload_.reset();
      }
      auto pending = std::move(pending_);
      pending_.clear();
      for (auto& item : pending) Deliver(std::move(item.first), item.second);
    }
    return;
  }
  if (method == "requestChannel") {
    if (!registered_) {
      result->Error("NOT_INITIALIZED", "Call initialize first");
      return;
    }
    RequestChannel(std::shared_ptr<flutter::MethodResult<>>(std::move(result)));
    return;
  }
  if (method == "readState") {
    auto path = StatePath();
    std::ifstream in(path, std::ios::binary);
    if (path.empty() || !in) {
      result->Success();
      return;
    }
    std::stringstream buffer;
    buffer << in.rdbuf();
    result->Success(EncodableValue(buffer.str()));
    return;
  }
  if (method == "writeState") {
    const auto* text = std::get_if<std::string>(call.arguments());
    auto path = StatePath();
    bool written = false;
    if (text != nullptr && !path.empty()) {
      std::error_code ec;
      std::filesystem::create_directories(path.parent_path(), ec);
      std::ofstream out(path, std::ios::binary | std::ios::trunc);
      out << *text;
      written = static_cast<bool>(out);
    }
    result->Success(EncodableValue(written));
    return;
  }
  if (method == "isAvailable") {
    bool available = registered_;
    if (!available && !bootstrapped_) {
      PACKAGE_VERSION min_version{};
      HRESULT hr = MddBootstrapInitialize2(kWindowsAppSdkMajorMinor, nullptr, min_version,
                                           MddBootstrapInitializeOptions_OnPackageIdentity_NOOP);
      if (SUCCEEDED(hr)) {
        bootstrapped_ = true;
        try {
          available = PushNotificationManager::IsSupported();
        } catch (...) {
          available = false;
        }
      }
    } else if (!available) {
      try {
        available = PushNotificationManager::IsSupported();
      } catch (...) {
        available = false;
      }
    }
    result->Success(EncodableValue(available));
    return;
  }
  result->NotImplemented();
}

}  // namespace awesome_notifications_wns
