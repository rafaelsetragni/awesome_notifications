#pragma once

#include <windows.h>

#include <chrono>
#include <deque>
#include <functional>
#include <map>
#include <mutex>

#include "awn/platform.h"

namespace awesome_notifications {

/// Runs work on the Flutter platform thread through a message-only window of
/// its own, created on that thread: the thread's message loop delivers to it
/// whatever the state of the Flutter window (plugins are registered before the
/// view is parented to the top-level window). Also runs delayed work through
/// window timers (used to report a scheduled notification as displayed when it
/// fires while the app is running).
class WinDispatcher : public awn::Dispatcher {
 public:
  /// Platform thread only.
  WinDispatcher();
  ~WinDispatcher() override;

  WinDispatcher(const WinDispatcher&) = delete;
  WinDispatcher& operator=(const WinDispatcher&) = delete;

  /// Thread-safe.
  void post(std::function<void()> work) override;

  /// Platform thread only. Returns a handle for CancelDelayed.
  UINT_PTR PostDelayed(std::chrono::milliseconds delay, std::function<void()> work);
  void CancelDelayed(UINT_PTR handle);

  /// Stops posting and destroys the window (plugin teardown, platform thread).
  void Detach();

 private:
  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam);
  void Drain();
  void Fire(UINT_PTR id);

  HWND window_;
  std::mutex mutex_;
  std::deque<std::function<void()>> queue_;
  std::map<UINT_PTR, std::function<void()>> timers_;
  UINT_PTR nextTimer_;
};

}  // namespace awesome_notifications
