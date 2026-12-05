#pragma once

#include <windows.h>

#include <cstdint>
#include <functional>

namespace awesome_notifications {

/// Shows the app badge counter on Windows.
///
/// - Packaged (MSIX) app: the system badge on the app's tile and taskbar
///   button, through BadgeUpdateManager (it needs a package identity).
/// - Unpackaged app (a plain .exe, Flutter's default): an overlay icon with the
///   number on the window's taskbar button (ITaskbarList3::SetOverlayIcon, as
///   Chromium and Electron do). The overlay lives with the window: Windows only
///   accepts it once the taskbar button exists, so the owner re-applies it on
///   TaskbarButtonCreatedMessage() (also sent when Explorer restarts).
///
/// Platform thread only (COM is initialized there by the Flutter runner).
class TaskbarBadge {
 public:
  TaskbarBadge(bool packaged, std::function<HWND()> window);
  ~TaskbarBadge();

  TaskbarBadge(const TaskbarBadge&) = delete;
  TaskbarBadge& operator=(const TaskbarBadge&) = delete;

  /// Shows `count` (0 clears it).
  void Set(int64_t count);

  /// Shows the last count again (the taskbar button was (re)created).
  void Reapply() { Set(count_); }

  /// The message Explorer sends to a top-level window when its taskbar button
  /// is created.
  static UINT TaskbarButtonCreatedMessage();

 private:
  void SetSystemBadge(int64_t count);
  void SetOverlay(int64_t count);
  HICON RenderIcon(int64_t count, int size);

  bool packaged_;
  std::function<HWND()> window_;
  int64_t count_ = 0;
  ULONG_PTR gdiplusToken_ = 0;
};

}  // namespace awesome_notifications
