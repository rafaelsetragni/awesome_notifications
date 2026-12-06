#pragma once

#include <functional>
#include <map>
#include <memory>
#include <string>

#include <gtk/gtk.h>

#include "awn_calls/calls.h"

namespace awn_calls {

struct CallWindow;

/// The call windows of Linux, as on macOS: a window of the app's own per call,
/// over the other windows and on every workspace where the window manager
/// allows it (X11; Wayland compositors place windows themselves), while the
/// app runs (the call posts no notification). Ringing: the caller's name, the
/// call's state, the avatar, Decline and Accept, and the ring on a loop.
/// Afterwards: the time of the call and Hang up. A tap outside the buttons
/// brings the app to the front. The windows show while the app is in the
/// background; in the foreground the app shows the call itself.
class GtkCallWindows : public CallWindows {
 public:
  using Opened = std::function<void(const std::string& callId)>;
  using Pressed = std::function<void(const std::string& callId, Action action)>;

  GtkCallWindows(Opened opened, Pressed pressed);
  ~GtkCallWindows() override;

  void show(const CallModel& call, const ValueMap& model, const std::string& title,
            const std::string& subtitle) override;
  void close(const std::string& callId) override;

 private:
  friend struct CallWindow;
  /// Shows the windows while the app is in the background, hides them while
  /// it is in the foreground (the app shows the call itself).
  void Refresh();
  void WatchTheApp();

  Opened opened_;
  Pressed pressed_;
  std::map<std::string, std::unique_ptr<CallWindow>> windows_;
  GtkWindow* watched_ = nullptr;
};

}  // namespace awn_calls
