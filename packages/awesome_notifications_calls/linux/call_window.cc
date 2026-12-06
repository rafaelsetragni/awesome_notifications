#include "call_window.h"

#include <dlfcn.h>
#include <gtk/gtk.h>
#include <unistd.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif
#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <optional>
#include <utility>

#include "awn/awesome_notifications.h"
#include "awn/notification_builder.h"

namespace awn_calls {

namespace {

constexpr int kWidth = 300;
constexpr int kHeight = 400;
constexpr int kAvatar = 120;
constexpr int kMargin = 16;
constexpr int kStep = 32;
constexpr const char* kWindowKey = "awn-call-window";

/// The dark look of the macOS call window (its HUD material, its red and
/// green buttons).
constexpr const char* kCss = R"(
window.awn-call { background-color: rgba(30, 30, 32, 0.96); border-radius: 12px; }
.awn-call-title { color: #ffffff; font-size: 24px; font-weight: bold; }
.awn-call-subtitle, .awn-call-label { color: rgba(255, 255, 255, 0.85); font-size: 16px; }
button.awn-call-button { min-width: 64px; min-height: 64px; padding: 0; border-radius: 32px;
  border: none; box-shadow: none; background-image: none; color: #ffffff; -gtk-icon-shadow: none; }
button.awn-call-red { background-color: #db293d; }
button.awn-call-red:hover { background-color: #e8445a; }
button.awn-call-green { background-color: #5cd666; }
button.awn-call-green:hover { background-color: #75e07e; }
button.awn-call-button image { color: #ffffff; }
)";

void InstallCss(GdkScreen* screen) {
  if (g_object_get_data(G_OBJECT(screen), "awn-call-css") != nullptr) return;
  g_object_set_data(G_OBJECT(screen), "awn-call-css", GINT_TO_POINTER(1));
  GtkCssProvider* provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(provider, kCss, -1, nullptr);
  gtk_style_context_add_provider_for_screen(screen, GTK_STYLE_PROVIDER(provider),
                                            GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  g_object_unref(provider);
}

/// The screen of the call windows. A Wayland compositor places a window
/// itself and keeps none above the others on request, so where the session
/// also runs X11 (XWayland, as GNOME and KDE do), the call windows open there,
/// where their place (top right) and their staying above are honored.
/// Without it, the app's own display.
GdkScreen* CallScreen() {
  static GdkDisplay* display = [] {
    GdkDisplay* own = gdk_display_get_default();
    const char* x11 = g_getenv("DISPLAY");
    if (g_strcmp0(G_OBJECT_TYPE_NAME(own), "GdkX11Display") == 0 || x11 == nullptr || *x11 == 0)
      return own;
    GdkDisplay* opened = gdk_display_open(x11);
    return opened != nullptr ? opened : own;
  }();
  return gdk_display_get_default_screen(display);
}

bool StartsWith(const std::string& value, const char* prefix) {
  return g_ascii_strncasecmp(value.c_str(), prefix, strlen(prefix)) == 0;
}

std::filesystem::path ExecutableDirectory() {
  gchar* path = g_file_read_link("/proc/self/exe", nullptr);
  std::filesystem::path directory = path ? std::filesystem::path(path).parent_path() : "";
  g_free(path);
  return directory;
}

/// The local file of a sound or image reference: `asset://`, `file://` or an
/// absolute path. `resource://` has no Linux equivalent.
std::string LocalFile(const std::string& source) {
  std::filesystem::path path;
  if (StartsWith(source, "file://"))
    path = source.substr(7);
  else if (StartsWith(source, "asset://"))
    path = ExecutableDirectory() / "data" / "flutter_assets" / source.substr(8);
  else if (!source.empty() && source.front() == '/')
    path = source;
  else
    return {};
  std::error_code error;
  return std::filesystem::is_regular_file(path, error) ? path.string() : std::string();
}

// MARK: - Ring

/// libcanberra, the freedesktop event sound player, loaded at run time (no
/// build dependency); without it, the call rings silently.
struct Canberra {
  using FinishCallback = void (*)(void* context, uint32_t id, int error, void* data);
  int (*create)(void** context) = nullptr;
  int (*destroy)(void* context) = nullptr;
  int (*proplistCreate)(void** list) = nullptr;
  int (*proplistDestroy)(void* list) = nullptr;
  int (*proplistSets)(void* list, const char* key, const char* value) = nullptr;
  int (*playFull)(void* context, uint32_t id, void* list, FinishCallback callback,
                  void* data) = nullptr;
  int (*cancel)(void* context, uint32_t id) = nullptr;

  static const Canberra* Get() {
    static const Canberra* library = Load();
    return library;
  }

 private:
  static const Canberra* Load() {
    void* handle = dlopen("libcanberra.so.0", RTLD_NOW | RTLD_LOCAL);
    if (handle == nullptr) return nullptr;
    auto* lib = new Canberra();
    lib->create = reinterpret_cast<decltype(lib->create)>(dlsym(handle, "ca_context_create"));
    lib->destroy = reinterpret_cast<decltype(lib->destroy)>(dlsym(handle, "ca_context_destroy"));
    lib->proplistCreate =
        reinterpret_cast<decltype(lib->proplistCreate)>(dlsym(handle, "ca_proplist_create"));
    lib->proplistDestroy =
        reinterpret_cast<decltype(lib->proplistDestroy)>(dlsym(handle, "ca_proplist_destroy"));
    lib->proplistSets =
        reinterpret_cast<decltype(lib->proplistSets)>(dlsym(handle, "ca_proplist_sets"));
    lib->playFull =
        reinterpret_cast<decltype(lib->playFull)>(dlsym(handle, "ca_context_play_full"));
    lib->cancel = reinterpret_cast<decltype(lib->cancel)>(dlsym(handle, "ca_context_cancel"));
    if (!lib->create || !lib->destroy || !lib->proplistCreate || !lib->proplistDestroy ||
        !lib->proplistSets || !lib->playFull || !lib->cancel) {
      delete lib;
      return nullptr;
    }
    return lib;
  }
};

/// The ring of a call while it rings, as its notification would sound: none
/// when the notification or its channel plays no sound; else the
/// notification's `customSound` or the channel's `soundSource` (an asset or a
/// file) on a loop; else the desktop's incoming call sound on a loop.
class Ringer {
 public:
  /// Null when the call plays no sound.
  static std::unique_ptr<Ringer> For(const ValueMap& model) {
    const Canberra* lib = Canberra::Get();
    if (lib == nullptr) return nullptr;
    ValueMap content = awn::NotificationBuilder::content(model);
    std::optional<ValueMap> channel;
    if (auto key = awn::getString(content, "channelKey"))
      channel = awn::AwesomeNotifications::shared().channel(*key);
    bool plays = awn::getBool(content, "playSound").value_or(true) &&
                 (!channel || awn::getBool(*channel, "playSound").value_or(true));
    if (!plays) return nullptr;
    std::string source = awn::getString(content, "customSound").value_or("");
    if (source.empty() && channel) source = awn::getString(*channel, "soundSource").value_or("");
    void* context = nullptr;
    if (lib->create(&context) != 0 || context == nullptr) return nullptr;
    return std::unique_ptr<Ringer>(new Ringer(lib, context, LocalFile(source)));
  }

  ~Ringer() {
    *alive_ = false;
    lib_->cancel(context_, kId);
    lib_->destroy(context_);
  }

  void Start() { Play(); }

 private:
  static constexpr uint32_t kId = 1;

  /// One play: its end plays the ring again while the ringer lives.
  struct Loop {
    std::weak_ptr<bool> alive;
    Ringer* ringer;
    int error;
  };

  Ringer(const Canberra* lib, void* context, std::string file)
      : lib_(lib), context_(context), file_(std::move(file)) {}

  void Play() {
    void* props = nullptr;
    if (lib_->proplistCreate(&props) != 0) return;
    if (!file_.empty()) {
      lib_->proplistSets(props, "media.filename", file_.c_str());
      lib_->proplistSets(props, "canberra.cache-control", "never");
    } else {
      lib_->proplistSets(props, "event.id", "phone-incoming-call");
      lib_->proplistSets(props, "canberra.cache-control", "permanent");
    }
    lib_->proplistSets(props, "media.role", "event");
    auto* loop = new Loop{alive_, this, 0};
    int started = lib_->playFull(context_, kId, props, &Ringer::OnFinished, loop);
    lib_->proplistDestroy(props);
    if (started != 0) {
      delete loop;
      Failed();
    }
  }

  /// The app's own sound can't play: the desktop's ring instead; that one
  /// can't either: silence.
  void Failed() {
    if (file_.empty()) return;
    file_.clear();
    Play();
  }

  /// libcanberra's thread: back to the platform thread.
  static void OnFinished(void*, uint32_t, int error, void* data) {
    static_cast<Loop*>(data)->error = error;
    g_idle_add(
        [](gpointer data) -> gboolean {
          auto* loop = static_cast<Loop*>(data);
          auto alive = loop->alive.lock();
          if (alive && *alive) {
            if (loop->error == 0)
              loop->ringer->Play();
            else
              loop->ringer->Failed();
          }
          delete loop;
          return G_SOURCE_REMOVE;
        },
        data);
  }

  const Canberra* lib_;
  void* context_;
  std::string file_;
  std::shared_ptr<bool> alive_ = std::make_shared<bool>(true);
};

// MARK: - Helpers

/// The initials shown when the call has no avatar: the first letters of the
/// first two words.
std::string Initials(const std::string& name) {
  std::string initials;
  int words = 0;
  bool start = true;
  for (const char* p = name.c_str(); *p && words < 2; p = g_utf8_next_char(p)) {
    gunichar c = g_utf8_get_char(p);
    if (g_unichar_isspace(c)) {
      start = true;
      continue;
    }
    if (start) {
      char buffer[6];
      initials.append(buffer, g_unichar_to_utf8(g_unichar_toupper(c), buffer));
      ++words;
      start = false;
    }
  }
  return initials;
}

std::string Elapsed(int64_t startedAtMs) {
  int64_t now = std::chrono::duration_cast<std::chrono::milliseconds>(
                    std::chrono::system_clock::now().time_since_epoch())
                    .count();
  int64_t seconds = std::max<int64_t>(0, (now - startedAtMs) / 1000);
  int64_t h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60;
  gchar* text = h > 0 ? g_strdup_printf("%d:%02d:%02d", static_cast<int>(h), static_cast<int>(m),
                                        static_cast<int>(s))
                      : g_strdup_printf("%02d:%02d", static_cast<int>(m), static_cast<int>(s));
  std::string elapsed = text;
  g_free(text);
  return elapsed;
}

void AddClass(GtkWidget* widget, const char* name) {
  gtk_style_context_add_class(gtk_widget_get_style_context(widget), name);
}

/// Hands the user's tap on a call window (an X11 window, see CallScreen) to
/// the app's Wayland window: the tap's time becomes an X11 startup
/// notification, whose id the compositor takes as the activation token of the
/// Wayland window. Without it, the compositor refuses to raise a window no
/// tap reached, and only says that the app is ready.
void HandOverActivation(GdkDisplay* callDisplay, GdkDisplay* appDisplay, guint32 time) {
#if defined(GDK_WINDOWING_X11) && defined(GDK_WINDOWING_WAYLAND)
  if (time == GDK_CURRENT_TIME || !GDK_IS_X11_DISPLAY(callDisplay) ||
      !GDK_IS_WAYLAND_DISPLAY(appDisplay))
    return;
  static unsigned sequence = 0;
  gchar* id = g_strdup_printf("awn-call-%d-%u_TIME%u", static_cast<int>(getpid()), ++sequence, time);
  gdk_x11_display_broadcast_startup_message(callDisplay, "new", "ID", id, "NAME", "call", "SCREEN",
                                            "0", nullptr);
  gdk_wayland_display_set_startup_notification_id(appDisplay, id);
  // The sequence ends once the activation had its time.
  g_object_ref(callDisplay);
  g_timeout_add_seconds_full(
      G_PRIORITY_DEFAULT, 5,
      [](gpointer data) -> gboolean {
        auto* pair = static_cast<std::pair<GdkDisplay*, gchar*>*>(data);
        gdk_x11_display_broadcast_startup_message(pair->first, "remove", "ID", pair->second,
                                                  nullptr);
        return G_SOURCE_REMOVE;
      },
      new std::pair<GdkDisplay*, gchar*>(callDisplay, id), [](gpointer data) {
        auto* pair = static_cast<std::pair<GdkDisplay*, gchar*>*>(data);
        g_object_unref(pair->first);
        g_free(pair->second);
        delete pair;
      });
#else
  (void)callDisplay;
  (void)appDisplay;
  (void)time;
#endif
}

/// Brings the app to the front: its main window, restored when it was
/// minimized (a call window doesn't activate the app by itself). `tapped`: the
/// call window the user tapped.
/// The app's main window (not a call window); null before it exists.
GtkWindow* MainWindow() {
  GList* toplevels = gtk_window_list_toplevels();
  GtkWindow* main = nullptr;
  for (GList* item = toplevels; item; item = item->next) {
    GtkWindow* window = GTK_WINDOW(item->data);
    if (g_object_get_data(G_OBJECT(window), kWindowKey) != nullptr) continue;
    if (gtk_window_get_window_type(window) != GTK_WINDOW_TOPLEVEL) continue;
    if (GTK_IS_APPLICATION_WINDOW(window)) {
      main = window;
      break;
    }
    if (main == nullptr) main = window;
  }
  g_list_free(toplevels);
  return main;
}

/// Whether the app is in the foreground: its main window is the active one
/// and not minimized.
bool AppInForeground() {
  GtkWindow* main = MainWindow();
  if (main == nullptr || !gtk_window_is_active(main)) return false;
  GdkWindow* window = gtk_widget_get_window(GTK_WIDGET(main));
  return window == nullptr || (gdk_window_get_state(window) & GDK_WINDOW_STATE_ICONIFIED) == 0;
}

void BringAppToFront(GtkWidget* tapped) {
  GtkWindow* main = MainWindow();
  if (main == nullptr) return;
  guint32 time = gtk_get_current_event_time();
  GdkDisplay* appDisplay = gtk_widget_get_display(GTK_WIDGET(main));
  GdkDisplay* callDisplay = gtk_widget_get_display(tapped);
  gtk_window_deiconify(main);
  if (callDisplay != appDisplay) {
    HandOverActivation(callDisplay, appDisplay, time);
    gtk_window_present_with_time(main, GDK_CURRENT_TIME);
  } else {
    gtk_window_present_with_time(main, time);
  }
}

}  // namespace

// MARK: - Window

struct CallWindow {
  GtkCallWindows* owner = nullptr;
  CallModel call;
  std::string subtitle;
  GtkWidget* window = nullptr;
  GtkWidget* title = nullptr;
  GtkWidget* subtitleLabel = nullptr;
  GtkWidget* avatar = nullptr;
  GtkWidget* buttons = nullptr;
  GdkPixbuf* picture = nullptr;
  GCancellable* cancellable = g_cancellable_new();
  guint tick = 0;
  std::unique_ptr<Ringer> ringer;
  bool pressed = false;
  bool dragging = false;
  double pressX = 0;
  double pressY = 0;
  std::optional<CallState> shownState;
  bool placed = false;
  int placeX = 0;
  int placeY = 0;

  ~CallWindow() {
    g_cancellable_cancel(cancellable);
    g_object_unref(cancellable);
    if (tick) g_source_remove(tick);
    ringer.reset();
    if (window) gtk_widget_destroy(window);
    if (picture) g_object_unref(picture);
  }

  /// The call's start, for its timer (an answered call).
  std::optional<int64_t> StartedAt() const {
    if (call.state == CallState::incoming || call.state == CallState::outgoing) return std::nullopt;
    return call.startedAt;
  }

  void UpdateSubtitle() {
    auto start = StartedAt();
    std::string text = start ? subtitle + " \xC2\xB7 " + Elapsed(*start) : subtitle;
    gtk_label_set_text(GTK_LABEL(subtitleLabel), text.c_str());
  }

  /// Runs the owner's callback once the signal that asked for it is over
  /// (the callback may close this window).
  void Later(std::function<void(GtkCallWindows&)> work) {
    struct Job {
      GtkCallWindows* owner;
      std::function<void(GtkCallWindows&)> work;
    };
    g_idle_add_full(
        G_PRIORITY_DEFAULT,
        [](gpointer data) -> gboolean {
          auto* job = static_cast<Job*>(data);
          job->work(*job->owner);
          return G_SOURCE_REMOVE;
        },
        new Job{owner, std::move(work)}, [](gpointer data) { delete static_cast<Job*>(data); });
  }

  void AddButton(const std::string& label, const char* icon, const char* color, Action action) {
    GtkWidget* column = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget* button = gtk_button_new();
    GtkWidget* image = gtk_image_new_from_icon_name(icon, GTK_ICON_SIZE_BUTTON);
    gtk_image_set_pixel_size(GTK_IMAGE(image), 28);
    gtk_container_add(GTK_CONTAINER(button), image);
    AddClass(button, "awn-call-button");
    AddClass(button, color);
    gtk_widget_set_halign(button, GTK_ALIGN_CENTER);
    gtk_widget_set_tooltip_text(button, label.c_str());
    g_object_set_data(G_OBJECT(button), "awn-call-action",
                      GINT_TO_POINTER(static_cast<int>(action) + 1));
    g_signal_connect(button, "clicked", G_CALLBACK(+[](GtkButton* button, gpointer data) {
                       auto* self = static_cast<CallWindow*>(data);
                       auto action = static_cast<Action>(
                           GPOINTER_TO_INT(g_object_get_data(G_OBJECT(button), "awn-call-action")) -
                           1);
                       // Accepting a video call brings the app to the front (the
                       // video is there); the other buttons leave it where it is.
                       if (action == Action::accept && self->call.video)
                         BringAppToFront(self->window);
                       std::string callId = self->call.callId;
                       self->Later([callId, action](GtkCallWindows& owner) {
                         if (owner.pressed_) owner.pressed_(callId, action);
                       });
                     }),
                     this);
    GtkWidget* text = gtk_label_new(label.c_str());
    AddClass(text, "awn-call-label");
    gtk_box_pack_start(GTK_BOX(column), button, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(column), text, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(buttons), column, FALSE, FALSE, 0);
  }

  void UpdateButtons() {
    if (shownState == call.state) return;
    shownState = call.state;
    GList* children = gtk_container_get_children(GTK_CONTAINER(buttons));
    for (GList* item = children; item; item = item->next) gtk_widget_destroy(GTK_WIDGET(item->data));
    g_list_free(children);
    if (call.state == CallState::incoming) {
      if (call.has(Control::decline))
        AddButton(call.texts.decline, "call-stop-symbolic", "awn-call-red", Action::decline);
      if (call.has(Control::accept))
        AddButton(call.texts.accept, call.video ? "camera-video-symbolic" : "call-start-symbolic",
                  "awn-call-green", Action::accept);
    } else if (call.has(Control::hangUp)) {
      AddButton(call.texts.hangUp, "call-stop-symbolic", "awn-call-red", Action::hangUp);
    }
    gtk_widget_show_all(buttons);
  }

  void Update(const CallModel& next, const std::string& nextTitle, const std::string& nextSubtitle) {
    call = next;
    subtitle = nextSubtitle;
    gtk_window_set_title(GTK_WINDOW(window), nextTitle.c_str());
    gtk_label_set_text(GTK_LABEL(title), nextTitle.c_str());
    UpdateSubtitle();
    UpdateButtons();
    if (StartedAt() && tick == 0) {
      tick = g_timeout_add_seconds(1,
                                   [](gpointer data) -> gboolean {
                                     auto* self = static_cast<CallWindow*>(data);
                                     if (!self->StartedAt()) {
                                       self->tick = 0;
                                       return G_SOURCE_REMOVE;
                                     }
                                     self->UpdateSubtitle();
                                     return G_SOURCE_CONTINUE;
                                   },
                                   this);
    }
    gtk_widget_queue_draw(avatar);
  }

  /// The avatar loads off the platform thread (it may be downloaded).
  void LoadAvatar(const std::string& source) {
    std::string local = LocalFile(source);
    GFile* file = nullptr;
    if (!local.empty())
      file = g_file_new_for_path(local.c_str());
    else if (StartsWith(source, "https://") || StartsWith(source, "http://"))
      file = g_file_new_for_uri(source.c_str());
    if (file == nullptr) return;
    g_file_read_async(
        file, G_PRIORITY_DEFAULT, cancellable,
        [](GObject* object, GAsyncResult* result, gpointer data) {
          GFileInputStream* stream = g_file_read_finish(G_FILE(object), result, nullptr);
          if (stream == nullptr) return;  // unreadable, or the window is gone
          auto* self = static_cast<CallWindow*>(data);
          gdk_pixbuf_new_from_stream_async(
              G_INPUT_STREAM(stream), self->cancellable,
              [](GObject*, GAsyncResult* result, gpointer data) {
                GdkPixbuf* pixbuf = gdk_pixbuf_new_from_stream_finish(result, nullptr);
                if (pixbuf == nullptr) return;
                auto* self = static_cast<CallWindow*>(data);
                if (self->picture) g_object_unref(self->picture);
                self->picture = pixbuf;
                gtk_widget_queue_draw(self->avatar);
              },
              self);
          g_object_unref(stream);
        },
        this);
    g_object_unref(file);
  }

  static gboolean DrawAvatar(GtkWidget*, cairo_t* cr, gpointer data) {
    auto* self = static_cast<CallWindow*>(data);
    const double size = kAvatar;
    cairo_arc(cr, size / 2, size / 2, size / 2, 0, 2 * M_PI);
    cairo_clip(cr);
    if (self->picture) {
      double width = gdk_pixbuf_get_width(self->picture);
      double height = gdk_pixbuf_get_height(self->picture);
      double scale = std::max(size / width, size / height);
      cairo_translate(cr, (size - width * scale) / 2, (size - height * scale) / 2);
      cairo_scale(cr, scale, scale);
      gdk_cairo_set_source_pixbuf(cr, self->picture, 0, 0);
      cairo_paint(cr);
      return TRUE;
    }
    cairo_set_source_rgba(cr, 0.5, 0.5, 0.5, 0.5);
    cairo_paint(cr);
    PangoLayout* layout = pango_cairo_create_layout(cr);
    PangoFontDescription* font = pango_font_description_new();
    pango_font_description_set_weight(font, PANGO_WEIGHT_SEMIBOLD);
    pango_font_description_set_absolute_size(font, 44 * PANGO_SCALE);
    pango_layout_set_font_description(layout, font);
    pango_layout_set_text(layout, Initials(self->call.displayName()).c_str(), -1);
    int textWidth = 0, textHeight = 0;
    pango_layout_get_pixel_size(layout, &textWidth, &textHeight);
    cairo_set_source_rgb(cr, 1, 1, 1);
    cairo_move_to(cr, (size - textWidth) / 2, (size - textHeight) / 2);
    pango_cairo_show_layout(cr, layout);
    pango_font_description_free(font);
    g_object_unref(layout);
    return TRUE;
  }

  void Build(const std::string& titleText, int offset) {
    GdkScreen* screen = CallScreen();
    InstallCss(screen);
    window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_screen(GTK_WINDOW(window), screen);
    g_object_set_data(G_OBJECT(window), kWindowKey, this);
    AddClass(window, "awn-call");
    GdkVisual* visual = gdk_screen_get_rgba_visual(screen);
    if (visual && gdk_screen_is_composited(screen)) gtk_widget_set_visual(window, visual);
    // No title bar and no close button: the call is only in this window (no
    // notification), so it leaves through its buttons or its end.
    gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
    gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
    gtk_window_set_default_size(GTK_WINDOW(window), kWidth, kHeight);
    gtk_widget_set_size_request(window, kWidth, kHeight);
    gtk_window_set_keep_above(GTK_WINDOW(window), TRUE);
    gtk_window_stick(GTK_WINDOW(window));
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(window), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(window), TRUE);
    gtk_window_set_focus_on_map(GTK_WINDOW(window), FALSE);
    gtk_window_set_title(GTK_WINDOW(window), titleText.c_str());
    g_signal_connect(window, "delete-event", G_CALLBACK(gtk_true), nullptr);

    // A tap outside the buttons opens the app; a drag moves the window.
    gtk_widget_add_events(window,
                          GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK);
    g_signal_connect(window, "button-press-event",
                     G_CALLBACK(+[](GtkWidget*, GdkEventButton* event, gpointer data) -> gboolean {
                       auto* self = static_cast<CallWindow*>(data);
                       if (event->button != 1 || event->type != GDK_BUTTON_PRESS) return FALSE;
                       self->pressed = true;
                       self->dragging = false;
                       self->pressX = event->x_root;
                       self->pressY = event->y_root;
                       return TRUE;
                     }),
                     this);
    g_signal_connect(window, "motion-notify-event",
                     G_CALLBACK(+[](GtkWidget*, GdkEventMotion* event, gpointer data) -> gboolean {
                       auto* self = static_cast<CallWindow*>(data);
                       if (!self->pressed || self->dragging) return FALSE;
                       if (std::hypot(event->x_root - self->pressX, event->y_root - self->pressY) < 6)
                         return FALSE;
                       self->dragging = true;
                       self->pressed = false;
                       gtk_window_begin_move_drag(GTK_WINDOW(self->window), 1,
                                                  static_cast<int>(self->pressX),
                                                  static_cast<int>(self->pressY), event->time);
                       return TRUE;
                     }),
                     this);
    g_signal_connect(window, "button-release-event",
                     G_CALLBACK(+[](GtkWidget*, GdkEventButton* event, gpointer data) -> gboolean {
                       auto* self = static_cast<CallWindow*>(data);
                       if (event->button != 1 || !self->pressed) return FALSE;
                       self->pressed = false;
                       BringAppToFront(self->window);
                       std::string callId = self->call.callId;
                       self->Later([callId](GtkCallWindows& owner) {
                         if (owner.opened_) owner.opened_(callId);
                       });
                       return TRUE;
                     }),
                     this);

    GtkWidget* column = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    title = gtk_label_new(titleText.c_str());
    AddClass(title, "awn-call-title");
    gtk_label_set_ellipsize(GTK_LABEL(title), PANGO_ELLIPSIZE_END);
    gtk_widget_set_margin_top(title, 40);
    gtk_widget_set_margin_start(title, 24);
    gtk_widget_set_margin_end(title, 24);
    subtitleLabel = gtk_label_new("");
    AddClass(subtitleLabel, "awn-call-subtitle");
    gtk_label_set_ellipsize(GTK_LABEL(subtitleLabel), PANGO_ELLIPSIZE_END);
    gtk_widget_set_margin_top(subtitleLabel, 4);
    gtk_widget_set_margin_start(subtitleLabel, 24);
    gtk_widget_set_margin_end(subtitleLabel, 24);
    avatar = gtk_drawing_area_new();
    gtk_widget_set_size_request(avatar, kAvatar, kAvatar);
    gtk_widget_set_halign(avatar, GTK_ALIGN_CENTER);
    gtk_widget_set_margin_top(avatar, 24);
    g_signal_connect(avatar, "draw", G_CALLBACK(DrawAvatar), this);
    buttons = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 56);
    gtk_widget_set_halign(buttons, GTK_ALIGN_CENTER);
    gtk_widget_set_valign(buttons, GTK_ALIGN_END);
    gtk_widget_set_margin_bottom(buttons, 24);
    gtk_box_pack_start(GTK_BOX(column), title, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(column), subtitleLabel, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(column), avatar, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(column), buttons, TRUE, TRUE, 0);
    gtk_container_add(GTK_CONTAINER(window), column);

    // Top right of the screen, where the notifications show; each new call a
    // bit lower (where the window manager lets an app place its windows).
    GdkDisplay* display = gdk_screen_get_display(screen);
    GdkMonitor* monitor = gdk_display_get_primary_monitor(display);
    if (monitor == nullptr && gdk_display_get_n_monitors(display) > 0)
      monitor = gdk_display_get_monitor(display, 0);
    if (monitor != nullptr) {
      GdkRectangle area;
      gdk_monitor_get_workarea(monitor, &area);
      placeX = area.x + area.width - kWidth - kMargin;
      placeY = area.y + kMargin + offset * kStep;
      placed = true;
    }
  }

  /// Shows the window, at its place, or hides it.
  void SetVisible(bool visible) {
    if (!visible) {
      gtk_widget_hide(window);
      return;
    }
    if (gtk_widget_get_visible(window)) return;
    if (placed) gtk_window_move(GTK_WINDOW(window), placeX, placeY);
    gtk_widget_show_all(window);
    gtk_window_present(GTK_WINDOW(window));
  }
};

// MARK: - Windows

GtkCallWindows::GtkCallWindows(Opened opened, Pressed pressed)
    : opened_(std::move(opened)), pressed_(std::move(pressed)) {}

GtkCallWindows::~GtkCallWindows() = default;

void GtkCallWindows::show(const CallModel& call, const ValueMap& model, const std::string& title,
                          const std::string& subtitle) {
  auto existing = windows_.find(call.callId);
  CallWindow* window = existing == windows_.end() ? nullptr : existing->second.get();
  bool created = window == nullptr;
  if (created) {
    auto made = std::make_unique<CallWindow>();
    window = made.get();
    window->owner = this;
    window->call = call;
    window->Build(title, static_cast<int>(windows_.size()));
    windows_[call.callId] = std::move(made);
    window->LoadAvatar(call.caller.avatar);
  }
  if (call.state == CallState::incoming) {
    if (!window->ringer) {
      window->ringer = Ringer::For(model);
      if (window->ringer) window->ringer->Start();
    }
  } else {
    window->ringer.reset();
  }
  window->Update(call, title, subtitle);
  WatchTheApp();
  window->SetVisible(!AppInForeground());
}

void GtkCallWindows::close(const std::string& callId) { windows_.erase(callId); }

void GtkCallWindows::Refresh() {
  bool foreground = AppInForeground();
  for (auto& [callId, window] : windows_) window->SetVisible(!foreground);
}

void GtkCallWindows::WatchTheApp() {
  GtkWindow* main = MainWindow();
  if (main == nullptr || main == watched_) return;
  watched_ = main;
  g_object_add_weak_pointer(G_OBJECT(main), reinterpret_cast<gpointer*>(&watched_));
  // The app goes to the foreground or the background: its main window becomes
  // active or not, or is minimized or restored.
  auto changed = +[](gpointer data) {
    g_idle_add(
        [](gpointer data) -> gboolean {
          static_cast<GtkCallWindows*>(data)->Refresh();
          return G_SOURCE_REMOVE;
        },
        data);
  };
  g_signal_connect_swapped(main, "notify::is-active", G_CALLBACK(changed), this);
  g_signal_connect_swapped(main, "window-state-event", G_CALLBACK(+[](gpointer data, GdkEvent*) -> gboolean {
                             g_idle_add(
                                 [](gpointer data) -> gboolean {
                                   static_cast<GtkCallWindows*>(data)->Refresh();
                                   return G_SOURCE_REMOVE;
                                 },
                                 data);
                             return FALSE;
                           }),
                           this);
}

}  // namespace awn_calls
