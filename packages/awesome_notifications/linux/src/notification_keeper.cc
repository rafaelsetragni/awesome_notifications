#include "notification_keeper.h"

#include <memory>
#include <utility>

#include "awn/freedesktop.h"

namespace awesome_notifications {

namespace {

constexpr const char* kBusName = "org.freedesktop.Notifications";
constexpr const char* kObjectPath = "/org/freedesktop/Notifications";
constexpr const char* kInterface = "org.freedesktop.Notifications";

/// The spec's close reasons.
constexpr guint32 kClosedByUser = 2;

struct NotifyCall {
  std::weak_ptr<bool> alive;
  NotificationKeeper* keeper;
  int64_t id;
  NotificationKeeper::Extras extras;
  std::function<void(bool)> done;
};

}  // namespace

NotificationKeeper::NotificationKeeper(GDBusConnection* bus, Listener listener)
    : bus_(G_DBUS_CONNECTION(g_object_ref(bus))), listener_(std::move(listener)) {
  subscription_ = g_dbus_connection_signal_subscribe(
      bus_, kBusName, kInterface, nullptr, kObjectPath, nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
      &NotificationKeeper::SignalThunk, this, nullptr);
}

NotificationKeeper::~NotificationKeeper() {
  *alive_ = false;
  if (subscription_ != 0) g_dbus_connection_signal_unsubscribe(bus_, subscription_);
  g_object_unref(bus_);
}

void NotificationKeeper::Notify(int64_t id, GVariant* notify, Extras extras,
                                std::function<void(bool)> done) {
  g_variant_ref_sink(notify);
  const gchar *appName = nullptr, *appIcon = nullptr, *summary = nullptr, *body = nullptr;
  guint32 ignored = 0;
  GVariant* actions = nullptr;
  GVariant* hints = nullptr;
  gint32 timeout = -1;
  g_variant_get(notify, "(&su&s&s&s@as@a{sv}i)", &appName, &ignored, &appIcon, &summary, &body,
                &actions, &hints, &timeout);
  auto previous = serverIds_.find(id);
  guint32 replacesId = previous == serverIds_.end() ? 0 : previous->second;
  GVariant* parameters = g_variant_new("(susss@as@a{sv}i)", appName, replacesId, appIcon, summary,
                                       body, actions, hints, timeout);
  g_variant_unref(actions);
  g_variant_unref(hints);
  g_variant_unref(notify);

  auto* call = new NotifyCall{alive_, this, id, std::move(extras), std::move(done)};
  g_dbus_connection_call(
      bus_, kBusName, kObjectPath, kInterface, "Notify", parameters, G_VARIANT_TYPE("(u)"),
      G_DBUS_CALL_FLAGS_NONE, -1, nullptr,
      [](GObject* source, GAsyncResult* result, gpointer data) {
        std::unique_ptr<NotifyCall> call(static_cast<NotifyCall*>(data));
        GError* error = nullptr;
        GVariant* reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
        auto alive = call->alive.lock();
        if (reply == nullptr || !alive || !*alive) {
          g_clear_error(&error);
          if (reply) g_variant_unref(reply);
          if (call->done) call->done(false);
          return;
        }
        guint32 serverId = 0;
        g_variant_get(reply, "(u)", &serverId);
        g_variant_unref(reply);

        NotificationKeeper* self = call->keeper;
        // A replaced notification keeps its server id; a new one may not.
        auto previous = self->serverIds_.find(call->id);
        if (previous != self->serverIds_.end() && previous->second != serverId)
          self->shown_.erase(previous->second);
        self->serverIds_[call->id] = serverId;
        Shown& shown = self->shown_[serverId];
        shown.id = call->id;
        shown.extras = std::move(call->extras);
        shown.closing = false;
        auto token = self->tokens_.find(serverId);
        if (token != self->tokens_.end()) {
          shown.token = token->second;
          self->tokens_.erase(token);
        }
        if (call->done) call->done(true);
      },
      call);
}

void NotificationKeeper::Close(int64_t id) {
  auto it = serverIds_.find(id);
  if (it == serverIds_.end()) return;
  uint32_t serverId = it->second;
  auto shown = shown_.find(serverId);
  if (shown != shown_.end()) shown->second.closing = true;
  g_dbus_connection_call(bus_, kBusName, kObjectPath, kInterface, "CloseNotification",
                         g_variant_new("(u)", serverId), nullptr, G_DBUS_CALL_FLAGS_NONE, -1,
                         nullptr, nullptr, nullptr);
}

void NotificationKeeper::CloseAll() {
  for (auto id : Ids()) Close(id);
}

std::vector<int64_t> NotificationKeeper::Ids() const {
  std::vector<int64_t> ids;
  for (const auto& [id, serverId] : serverIds_) ids.push_back(id);
  return ids;
}

GVariant* NotificationKeeper::Pack(int64_t id, GVariant* notify, const Extras& extras) {
  GVariantBuilder targets;
  g_variant_builder_init(&targets, G_VARIANT_TYPE("a{ss}"));
  for (const auto& [key, target] : extras.actionTargets)
    g_variant_builder_add(&targets, "{ss}", key.c_str(), target.c_str());
  GVariantBuilder silent;
  g_variant_builder_init(&silent, G_VARIANT_TYPE("as"));
  for (const auto& action : extras.silentActions) g_variant_builder_add(&silent, "s", action.c_str());
  return g_variant_new("(x@(susssasa{sv}i)sa{ss}as)", static_cast<gint64>(id), notify,
                       extras.inlineReplyAction.c_str(), &targets, &silent);
}

void NotificationKeeper::Unpack(GVariant* packed, int64_t* id, GVariant** notify,
                                Extras* extras) {
  gint64 value = 0;
  const gchar* inlineReply = nullptr;
  GVariantIter* targets = nullptr;
  GVariantIter* silent = nullptr;
  g_variant_get(packed, "(x@(susssasa{sv}i)&sa{ss}as)", &value, notify, &inlineReply, &targets,
                &silent);
  *id = value;
  extras->inlineReplyAction = inlineReply;
  const gchar *key = nullptr, *target = nullptr;
  while (g_variant_iter_loop(targets, "{&s&s}", &key, &target)) extras->actionTargets[key] = target;
  const gchar* action = nullptr;
  while (g_variant_iter_loop(silent, "&s", &action)) extras->silentActions.insert(action);
  g_variant_iter_free(targets);
  g_variant_iter_free(silent);
}

// MARK: - Server signals

void NotificationKeeper::SignalThunk(GDBusConnection*, const gchar*, const gchar*, const gchar*,
                                     const gchar* signal, GVariant* parameters, gpointer self) {
  static_cast<NotificationKeeper*>(self)->OnSignal(signal, parameters);
}

void NotificationKeeper::Activate(uint32_t serverId, const std::string& arguments,
                                  const std::map<std::string, std::string>& inputs) {
  auto it = shown_.find(serverId);
  if (it == shown_.end()) return;
  // The server closes it after an action (unless resident): not a dismissal.
  it->second.closing = true;
  awn::Activation activation;
  activation.arguments = arguments;
  activation.userInputs = inputs;
  bool silent = it->second.extras.silentActions.count(arguments) > 0;
  if (listener_.onActivated)
    listener_.onActivated(it->second.id, activation, silent, it->second.token);
}

void NotificationKeeper::OnSignal(const gchar* signal, GVariant* parameters) {
  std::string name = signal;
  if (name == "ActivationToken" && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(us)"))) {
    guint32 serverId = 0;
    const gchar* token = nullptr;
    g_variant_get(parameters, "(u&s)", &serverId, &token);
    auto it = shown_.find(serverId);
    if (it != shown_.end())
      it->second.token = token;
    else
      tokens_[serverId] = token;
  } else if (name == "ActionInvoked" && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(us)"))) {
    guint32 serverId = 0;
    const gchar* key = nullptr;
    g_variant_get(parameters, "(u&s)", &serverId, &key);
    auto it = shown_.find(serverId);
    if (it == shown_.end()) return;  // another app's notification
    std::string action = key;
    // The typed text arrives with NotificationReplied.
    if (action == awn::Freedesktop::kInlineReplyAction) return;
    if (action == awn::Freedesktop::kDefaultAction) {
      action = awn::LaunchArgs::encode(it->second.id);
    } else {
      // With action icons, the key is the button's icon name.
      auto target = it->second.extras.actionTargets.find(action);
      if (target != it->second.extras.actionTargets.end()) action = target->second;
    }
    Activate(serverId, action, {});
  } else if (name == "NotificationReplied" &&
             g_variant_is_of_type(parameters, G_VARIANT_TYPE("(us)"))) {
    guint32 serverId = 0;
    const gchar* text = nullptr;
    g_variant_get(parameters, "(u&s)", &serverId, &text);
    auto it = shown_.find(serverId);
    if (it == shown_.end() || it->second.extras.inlineReplyAction.empty()) return;
    std::string action = it->second.extras.inlineReplyAction;
    std::map<std::string, std::string> inputs;
    if (auto args = awn::LaunchArgs::decode(action)) inputs[args->buttonKey] = text;
    Activate(serverId, action, inputs);
  } else if (name == "NotificationClosed" &&
             g_variant_is_of_type(parameters, G_VARIANT_TYPE("(uu)"))) {
    guint32 serverId = 0;
    guint32 reason = 0;
    g_variant_get(parameters, "(uu)", &serverId, &reason);
    tokens_.erase(serverId);
    auto it = shown_.find(serverId);
    if (it == shown_.end()) return;
    int64_t id = it->second.id;
    bool byUser = reason == kClosedByUser && !it->second.closing;
    shown_.erase(it);
    // A notification shown again under the same id since is still on screen.
    auto current = serverIds_.find(id);
    if (current == serverIds_.end() || current->second != serverId) return;
    serverIds_.erase(current);
    if (listener_.onClosed) listener_.onClosed(id, byUser);
  }
}

}  // namespace awesome_notifications
