#pragma once

#include <windows.h>

#include <deque>
#include <functional>
#include <mutex>

namespace awesome_notifications {

/// Runs work on the platform thread (the one that creates it), from any
/// thread, through a message-only window of its own. The app's window is no
/// target: while plugins register, the Flutter view has no parent yet, so its
/// root is the view itself, whose messages no plugin sees.
///
/// Header-only so decorator plugins share it; each module registers the
/// window class in its own instance. Create and destroy it on the platform
/// thread; Post may be called from any thread, and is dropped after Detach.
class PlatformThread {
 public:
  PlatformThread() {
    HINSTANCE instance = Module();
    WNDCLASSEXW windowClass{};
    windowClass.cbSize = sizeof(windowClass);
    windowClass.lpfnWndProc = &PlatformThread::WindowProc;
    windowClass.hInstance = instance;
    windowClass.lpszClassName = kWindowClass;
    ::RegisterClassExW(&windowClass);  // Fails harmlessly when already registered.
    window_ = ::CreateWindowExW(0, kWindowClass, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr,
                                instance, nullptr);
    if (window_) ::SetWindowLongPtrW(window_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
  }

  ~PlatformThread() { Detach(); }

  PlatformThread(const PlatformThread&) = delete;
  PlatformThread& operator=(const PlatformThread&) = delete;

  /// Thread-safe.
  void Post(std::function<void()> work) {
    HWND window;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (!window_) return;
      queue_.push_back(std::move(work));
      window = window_;
    }
    ::PostMessageW(window, kDrainMessage, 0, 0);
  }

  /// Drops the pending work and anything posted later (platform thread).
  void Detach() {
    HWND window;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      window = window_;
      window_ = nullptr;
      queue_.clear();
    }
    if (!window) return;
    ::SetWindowLongPtrW(window, GWLP_USERDATA, 0);
    ::DestroyWindow(window);
  }

 private:
  static constexpr wchar_t kWindowClass[] = L"AwesomeNotificationsPlatformThread";
  static constexpr UINT kDrainMessage = WM_APP + 1;

  /// The module this header is compiled into.
  static HINSTANCE Module() {
    HMODULE module = nullptr;
    ::GetModuleHandleExW(
        GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
        reinterpret_cast<LPCWSTR>(&PlatformThread::WindowProc), &module);
    return module;
  }

  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
    auto* self = reinterpret_cast<PlatformThread*>(::GetWindowLongPtrW(window, GWLP_USERDATA));
    if (self && message == kDrainMessage) {
      self->Drain();
      return 0;
    }
    return ::DefWindowProcW(window, message, wparam, lparam);
  }

  void Drain() {
    std::deque<std::function<void()>> work;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      work.swap(queue_);
    }
    for (auto& item : work) item();
  }

  std::mutex mutex_;
  HWND window_ = nullptr;
  std::deque<std::function<void()>> queue_;
};

}  // namespace awesome_notifications
