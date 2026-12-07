#include "win_dispatcher.h"

#include <algorithm>

namespace awesome_notifications {

namespace {
constexpr wchar_t kWindowClass[] = L"AwesomeNotificationsDispatcher";
constexpr UINT kDrainMessage = WM_APP + 1;
constexpr UINT_PTR kFirstTimerId = 1;
// SetTimer's limit (USER_TIMER_MAXIMUM, ~24.8 days); longer delays re-arm.
constexpr long long kMaxTimerMs = 0x7FFFFFFF;

/// This plugin's own module, where its window class is registered.
HINSTANCE PluginModule() {
  HMODULE module = nullptr;
  ::GetModuleHandleExW(
      GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
      reinterpret_cast<LPCWSTR>(&PluginModule), &module);
  return module;
}
}  // namespace

WinDispatcher::WinDispatcher() : window_(nullptr), nextTimer_(kFirstTimerId) {
  HINSTANCE instance = PluginModule();
  WNDCLASSEXW windowClass{};
  windowClass.cbSize = sizeof(windowClass);
  windowClass.lpfnWndProc = &WinDispatcher::WindowProc;
  windowClass.hInstance = instance;
  windowClass.lpszClassName = kWindowClass;
  ::RegisterClassExW(&windowClass);  // Fails harmlessly when already registered.
  window_ = ::CreateWindowExW(0, kWindowClass, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr,
                              instance, nullptr);
  if (window_)
    ::SetWindowLongPtrW(window_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
}

WinDispatcher::~WinDispatcher() { Detach(); }

LRESULT CALLBACK WinDispatcher::WindowProc(HWND window, UINT message, WPARAM wparam,
                                           LPARAM lparam) {
  auto* self = reinterpret_cast<WinDispatcher*>(::GetWindowLongPtrW(window, GWLP_USERDATA));
  if (self) {
    if (message == kDrainMessage) {
      self->Drain();
      return 0;
    }
    if (message == WM_TIMER) {
      self->Fire(static_cast<UINT_PTR>(wparam));
      return 0;
    }
  }
  return ::DefWindowProcW(window, message, wparam, lparam);
}

void WinDispatcher::post(std::function<void()> work) {
  HWND window;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!window_) return;
    queue_.push_back(std::move(work));
    window = window_;
  }
  ::PostMessageW(window, kDrainMessage, 0, 0);
}

UINT_PTR WinDispatcher::PostDelayed(std::chrono::milliseconds delay, std::function<void()> work) {
  if (!window_) return 0;
  long long ms = std::max<long long>(0, delay.count());
  UINT_PTR id = nextTimer_++;
  if (ms > kMaxTimerMs) {
    // Re-arm for the remainder when the first leg elapses.
    auto remaining = std::chrono::milliseconds(ms - kMaxTimerMs);
    timers_[id] = [this, remaining, work = std::move(work)]() mutable {
      PostDelayed(remaining, std::move(work));
    };
    ms = kMaxTimerMs;
  } else {
    timers_[id] = std::move(work);
  }
  ::SetTimer(window_, id, static_cast<UINT>(ms), nullptr);
  return id;
}

void WinDispatcher::CancelDelayed(UINT_PTR handle) {
  if (timers_.erase(handle) > 0 && window_) ::KillTimer(window_, handle);
}

void WinDispatcher::Fire(UINT_PTR id) {
  auto it = timers_.find(id);
  if (it == timers_.end()) return;
  ::KillTimer(window_, id);
  auto work = std::move(it->second);
  timers_.erase(it);
  work();
}

void WinDispatcher::Detach() {
  HWND window;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    window = window_;
    window_ = nullptr;
    queue_.clear();
  }
  if (!window) return;
  for (const auto& timer : timers_) ::KillTimer(window, timer.first);
  timers_.clear();
  ::SetWindowLongPtrW(window, GWLP_USERDATA, 0);
  ::DestroyWindow(window);
}

void WinDispatcher::Drain() {
  std::deque<std::function<void()>> work;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    work.swap(queue_);
  }
  for (auto& item : work) item();
}

}  // namespace awesome_notifications
