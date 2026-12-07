#include "awn/awesome_notifications.h"

#include <algorithm>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <set>

#include "awn/definitions.h"
#include "awn/exception.h"
#include "awn/freedesktop.h"
#include "awn/json.h"
#include "awn/registries.h"

namespace awn {

namespace {
bool contains(const std::vector<int64_t>& ids, int64_t id) {
  return std::find(ids.begin(), ids.end(), id) != ids.end();
}

/// 0.12.1 `NotificationSender`: a notification needs a title or a body to be shown.
bool hasText(const ValueMap& content) {
  return !getString(content, defs::NOTIFICATION_TITLE).value_or("").empty() ||
         !getString(content, defs::NOTIFICATION_BODY).value_or("").empty();
}

/// The 0.12.1 layouts that join their group's notification: Messaging and
/// MessagingGroup (only with a title), and MediaPlayer. Not when an add-on
/// renders the conversation itself (awesome_notifications_chat's block).
bool joinsItsGroup(const ValueMap& model, const ValueMap& content) {
  auto conversation = model.find("conversation");
  if (conversation != model.end() && !conversation->second.isNull()) return false;
  std::string layout = getString(content, defs::NOTIFICATION_LAYOUT).value_or("");
  if (layout == "MediaPlayer") return true;
  return (layout == "Messaging" || layout == "MessagingGroup") &&
         !getString(content, defs::NOTIFICATION_TITLE).value_or("").empty();
}
/// What 0.12.1 checked before creating a notification; throws its errors.
// The failure of creating [model], returned instead of thrown: on Linux, the
// Flutter 3.50.1 engine exports its own unwinder, and an exception thrown by a
// plugin ends the app instead of being caught.
std::optional<AwesomeNotificationsException> failureOf(const AwesomeNotifications& core,
                                                       bool allowed, const ValueMap& model) {
  namespace code = exception_code;
  const std::string invalid = code::DETAILED_INVALID_ARGUMENTS;
  const std::string required = code::DETAILED_REQUIRED_ARGUMENTS;
  const std::string insufficient = code::DETAILED_INSUFFICIENT_PERMISSIONS;
  if (!allowed)
    return AwesomeNotificationsException(code::INSUFFICIENT_PERMISSIONS,
                                        "Notifications are disabled", insufficient + ".global");
  if (!has(model, defs::NOTIFICATION_CONTENT))
    return AwesomeNotificationsException(code::INVALID_ARGUMENTS, "Notification content is invalid",
                                        required + ".notificationModel.data");
  ValueMap content = NotificationBuilder::content(model);
  if (!NotificationBuilder::readId(content))
    return AwesomeNotificationsException(code::MISSING_ARGUMENTS, "Notification id is required",
                                        required + ".notificationContent.id");
  std::string key = getString(content, defs::NOTIFICATION_CHANNEL_KEY).value_or("null");
  auto channel = core.channel(key);
  if (!channel)
    return AwesomeNotificationsException(code::INVALID_ARGUMENTS,
                                        "Notification channel '" + key + "' does not exist.",
                                        invalid + ".notificationContent." + key);
  for (const auto& button : NotificationBuilder::actionButtons(model)) {
    if (getString(button.map(), defs::NOTIFICATION_BUTTON_KEY).value_or("").empty())
      return AwesomeNotificationsException(code::MISSING_ARGUMENTS, "Button key is required",
                                          invalid + ".button.actionKey");
    if (getString(button.map(), defs::NOTIFICATION_BUTTON_LABEL).value_or("").empty())
      return AwesomeNotificationsException(code::MISSING_ARGUMENTS, "Button label is required",
                                          invalid + ".button.label");
  }
  // A schedule on a disabled channel has its own error, in the scheduler.
  if (getMap(model, "schedule").empty() &&
      getString(*channel, defs::NOTIFICATION_IMPORTANCE).value_or("") == "None")
    return AwesomeNotificationsException(code::INSUFFICIENT_PERMISSIONS,
                                        "Channel '" + key + "' is disabled",
                                        insufficient + ".channel.disabled." + key);
  return std::nullopt;
}

std::filesystem::path badgeFile(NotificationPresenter& presenter) {
  auto directory = presenter.dataDirectory();
  return directory.empty() ? directory : directory / "awesome_notifications_badge";
}
}  // namespace

AwesomeNotifications& AwesomeNotifications::shared() {
  static AwesomeNotifications instance;
  return instance;
}

AwesomeNotifications::AwesomeNotifications() = default;

void AwesomeNotifications::configure(std::shared_ptr<NotificationPresenter> presenter,
                                     std::shared_ptr<Dispatcher> dispatcher,
                                     std::shared_ptr<NotificationStore> store,
                                     bool launchedByNotification,
                                     LifeCycleProvider lifeCycle) {
  presenter_ = std::move(presenter);
  dispatcher_ = std::move(dispatcher);
  store_ = std::move(store);
  lifeCycle_ = std::move(lifeCycle);
  launchedByNotification_ = launchedByNotification;
  didFinishLaunch_ = false;
  initialAction_ = Value();
  unheardLaunchAction_.reset();
  pendingInitialActions_.clear();
  launchActionRemoved_ = false;
  badge_ = 0;
  auto file = badgeFile(*presenter_);
  if (!file.empty()) {
    std::ifstream in(file);
    if (!(in >> badge_) || badge_ < 0) badge_ = 0;
  }
  // A normal launch has no launch action to wait for.
  if (!launchedByNotification_) didFinishLaunch_ = true;
}

// MARK: - Setup

void AwesomeNotifications::initialize(const ValueList& channels) {
  for (const auto& entry : channels) setChannel(entry.map());

  // Drop models of notifications the OS no longer has (cleared from the
  // notification center while the app was closed), but those of the missed
  // events, which their delivery needs.
  auto delivered = presenter_->deliveredIds();
  auto pending = presenter_->pendingIds();
  std::vector<int64_t> missed;
  for (const auto& event : missedEvents_) {
    if (event.activation) {
      if (auto args = LaunchArgs::decode(event.activation->arguments)) missed.push_back(args->id);
    } else {
      missed.push_back(event.displayedId != 0 ? event.displayedId : event.dismissedId);
    }
  }
  store_->retainWhere([&](int64_t id) {
    return contains(delivered, id) || contains(pending, id) || contains(missed, id);
  });
  saveChannels();
}

void AwesomeNotifications::setChannel(const ValueMap& channelModel) {
  auto key = getString(channelModel, defs::NOTIFICATION_CHANNEL_KEY);
  if (!key) return;
  channels_[*key] = channelModel;
  saveChannels();
}

namespace {
constexpr const char* kChannelsFile = "channels.json";
}  // namespace

void AwesomeNotifications::saveChannels() const {
  auto directory = presenter_ ? presenter_->dataDirectory() : std::filesystem::path();
  if (directory.empty()) return;
  ValueMap channels;
  for (const auto& [key, model] : channels_) channels[key] = Value(model);
  std::error_code ec;
  std::filesystem::create_directories(directory, ec);
  auto file = directory / kChannelsFile;
  auto written = file;
  written += ".new";
  {
    std::ofstream out(written, std::ios::trunc);
    if (!(out << Json::encode(Value(channels)))) return;
  }
  std::filesystem::rename(written, file, ec);
}

std::optional<ValueMap> AwesomeNotifications::savedChannel(const std::filesystem::path& directory,
                                                           const std::string& key) {
  std::ifstream in(directory / kChannelsFile);
  if (!in) return std::nullopt;
  std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
  auto channels = Json::decode(text);
  if (!channels || !channels->isMap()) return std::nullopt;
  ValueMap channel = getMap(channels->map(), key);
  if (channel.empty()) return std::nullopt;
  return channel;
}

std::optional<ValueMap> AwesomeNotifications::channel(const std::string& key) const {
  auto it = channels_.find(key);
  if (it == channels_.end()) return std::nullopt;
  return it->second;
}

bool AwesomeNotifications::removeChannel(const std::string& key) {
  bool removed = channels_.erase(key) > 0;
  if (removed) saveChannels();
  return removed;
}

// MARK: - Badge (0.12.1)

void AwesomeNotifications::setBadge(int64_t count) {
  badge_ = std::max<int64_t>(count, 0);
  auto file = badgeFile(*presenter_);
  if (!file.empty()) std::ofstream(file, std::ios::trunc) << badge_;
  presenter_->setBadge(badge_);
}

void AwesomeNotifications::applyBadge(const ValueMap& content) {
  if (auto value = getInt(content, defs::NOTIFICATION_BADGE)) {
    setBadge(*value);
    return;
  }
  auto config = channel(getString(content, defs::NOTIFICATION_CHANNEL_KEY).value_or(""));
  if (config && getBool(*config, defs::NOTIFICATION_CHANNEL_SHOW_BADGE).value_or(false))
    setBadge(badge_ + 1);
}

bool AwesomeNotifications::shouldDisplay(const ValueMap& content) const {
  switch (currentLifeCycle()) {
    case LifeCycle::Foreground:
      return getBool(content, defs::NOTIFICATION_DISPLAY_ON_FOREGROUND).value_or(true);
    case LifeCycle::Background:
      return getBool(content, defs::NOTIFICATION_DISPLAY_ON_BACKGROUND).value_or(true);
    default:
      return true;
  }
}

// MARK: - Permissions

void AwesomeNotifications::isNotificationAllowed(std::function<void(bool)> done) {
  done(presenter_->isAllowed());
}

void AwesomeNotifications::requestPermission(std::function<void(bool)> done) {
  auto dispatcher = dispatcher_;
  presenter_->requestPermission([dispatcher, done](bool granted) {
    dispatcher->post([done, granted] { done(granted); });
  });
}

std::string AwesomeNotifications::localTimeZone() { return presenter_->localTimeZone(); }

// MARK: - Launch / initial action

void AwesomeNotifications::finishLaunching() {
  if (didFinishLaunch_) return;
  didFinishLaunch_ = true;
  auto waiting = std::move(pendingInitialActions_);
  pendingInitialActions_.clear();
  for (auto& done : waiting) done(initialAction_);
}

void AwesomeNotifications::getInitialAction(bool removeFromEvents,
                                            std::function<void(const Value&)> done) {
  if (removeFromEvents) {
    launchActionRemoved_ = true;
    unheardLaunchAction_.reset();
  }
  if (didFinishLaunch_) {
    done(initialAction_);
    return;
  }
  pendingInitialActions_.push_back(std::move(done));
}

// MARK: - Create

void AwesomeNotifications::createNotification(
    const ValueMap& model, std::function<void(bool)> done,
    std::function<void(const AwesomeNotificationsException&)> fail) {
  if (auto failure = failureOf(*this, presenter_->isAllowed(), model)) {
    if (fail)
      fail(*failure);
    else
      done(false);
    return;
  }
  // Build through the decorator chain (localization, scheduling, …).
  auto builder = NotificationBuilderRegistry::shared().makeBuilder();
  std::optional<BuiltNotification> chained;
  try {
    chained = builder->build(model);
  } catch (const AwesomeNotificationsException& exception) {
    if (fail)
      fail(exception);
    else
      done(false);
    return;
  }
  if (!chained) {
    done(false);
    return;
  }
  BuiltNotification built = NotificationBuilder::stampDisplayed(*chained);
  bool immediate = !built.fireDate && !built.deliver;

  // 0.12.1: without a title and a body the notification is created but never
  // shown, so only its created event is emitted.
  ValueMap shownContent = NotificationBuilder::content(built.model);
  if (immediate && !hasText(shownContent)) {
    emit(defs::EVENT_NOTIFICATION_CREATED,
         NotificationBuilder::registerCreatedEvent(shownContent, currentLifeCycle()));
    done(true);
    return;
  }

  // 0.12.1 Android: a message or a media player joins its group's notification,
  // which shows the group's messages.
  if (immediate) {
    bool groupOnScreen = false;
    int64_t shownId = groupedId(built.model, built.id, &groupOnScreen);
    if (joinsItsGroup(built.model, shownContent))
      shownContent = stackMessage(shownContent, groupOnScreen);
    if (shownId != built.id) {
      built.id = shownId;
      shownContent[defs::NOTIFICATION_ID] = Value(shownId);
    }
    built.model[defs::NOTIFICATION_CONTENT] = Value(shownContent);
  }

  // 0.12.1: the content may ask not to be shown in this lifecycle; its created
  // and displayed events are emitted all the same.
  if (!built.fireDate && !built.deliver && !shouldDisplay(shownContent)) {
    emit(defs::EVENT_NOTIFICATION_CREATED,
         NotificationBuilder::registerCreatedEvent(shownContent, currentLifeCycle()));
    emit(defs::EVENT_NOTIFICATION_DISPLAYED,
         NotificationBuilder::registerDisplayedEvent(shownContent, currentLifeCycle()));
    done(true);
    return;
  }

  // A new notification reusing an id starts with no display record.
  tracker_.forget(built.id);
  store_->put(built.id, built.model);

  auto dispatcher = dispatcher_;
  deliver(built, [this, dispatcher, built, done](bool presented) {
    dispatcher->post([this, built, done, presented] {
      if (!presented) {
        store_->remove(built.id);
        done(false);
        return;
      }
      ValueMap content = NotificationBuilder::content(built.model);
      applyBadge(content);
      emit(defs::EVENT_NOTIFICATION_CREATED,
           NotificationBuilder::registerCreatedEvent(content, LifeCycle::Foreground));
      if (!built.fireDate) onDisplayed(built.id);
      done(built.answer.value_or(true));
    });
  });
}

// MARK: - OS callbacks

void AwesomeNotifications::onDisplayed(int64_t id) {
  auto model = store_->get(id);
  if (!model) return;
  LifeCycle lifeCycle = currentLifeCycle();
  ValueMap displayed =
      NotificationBuilder::registerDisplayedEvent(NotificationBuilder::content(*model), lifeCycle);
  tracker_.recordDisplay(id, getString(displayed, defs::NOTIFICATION_DISPLAYED_DATE).value_or(""),
                         lifeCycle);
  emit(defs::EVENT_NOTIFICATION_DISPLAYED, displayed);
}

std::optional<ActionType> AwesomeNotifications::onActivated(const Activation& activation) {
  return activate(activation, false);
}

std::optional<ActionType> AwesomeNotifications::activate(const Activation& activation,
                                                          bool missed) {
  auto args = LaunchArgs::decode(activation.arguments);
  if (!args) return std::nullopt;
  auto model = store_->get(args->id);
  if (!model) {
    // Not ours anymore (store pruned) — still settle a pending launch.
    if (!missed) finishLaunching();
    return std::nullopt;
  }

  // A decorator's own buttons (a copy: an interceptor may unsubscribe).
  auto interceptors = activationInterceptors_;
  for (auto& entry : interceptors) {
    if (auto handled = entry.second(*model, args->buttonKey, activation)) {
      if (!missed) finishLaunching();
      return handled;
    }
  }

  // The stored content carries the displayed lifecycle predicted at creation;
  // correct it if the notification was shown while the app was running.
  ValueMap content = tracker_.resolve(NotificationBuilder::content(*model), args->id);
  const std::string& buttonKey = args->buttonKey;
  auto pressedButton = NotificationBuilder::findButton(*model, buttonKey);
  ActionType actionType = NotificationBuilder::buttonActionType(pressedButton);

  if (!buttonKey.empty()) {
    content[defs::NOTIFICATION_BUTTON_KEY_PRESSED] = buttonKey;
    auto input = activation.userInputs.find(buttonKey);
    if (input != activation.userInputs.end())
      content[defs::NOTIFICATION_BUTTON_KEY_INPUT] = input->second;
  }

  bool isDismiss = (buttonKey.empty() && NotificationBuilder::isDismissAction(content)) ||
                   actionType == ActionType::DismissAction;

  if (isDismiss) {
    presenter_->removeDelivered({args->id});
    emit(defs::EVENT_NOTIFICATION_DISMISSED,
         NotificationBuilder::registerDismissedEvent(
             content, missed ? LifeCycle::Terminated : LifeCycle::Foreground));
    forgetIfGone(args->id);
    if (!missed) finishLaunching();
    return ActionType::DismissAction;
  }

  // An activated toast leaves the screen; honor KeepOnTop / autoDismissible=false
  // as far as the OS lets us (the toast is already gone on Windows).
  if (buttonKey.empty() || NotificationBuilder::shouldButtonAutoDismiss(pressedButton)) {
    presenter_->removeDelivered({args->id});
  }

  // Before the launch settles, this activation is the one that started the app.
  bool launchAction = !missed && !didFinishLaunch_;
  ValueMap actionMap = NotificationBuilder::registerActionEvent(
      content, missed || launchAction ? LifeCycle::Terminated : currentLifeCycle(), actionType);
  if (launchAction) {
    initialAction_ = actionMap;
    finishLaunching();
  }
  emitAction(actionMap, launchAction);
  forgetIfGone(args->id);
  return actionType;
}

void AwesomeNotifications::dispatchAction(const ValueMap& model, const std::string& buttonKey,
                                          const std::optional<std::string>& input,
                                          const ValueMap& button) {
  ValueMap content = NotificationBuilder::content(model);
  if (auto id = NotificationBuilder::readId(content)) content = tracker_.resolve(content, *id);
  content[defs::NOTIFICATION_BUTTON_KEY_PRESSED] = buttonKey;
  if (input) content[defs::NOTIFICATION_BUTTON_KEY_INPUT] = *input;

  bool launchAction = !didFinishLaunch_;
  ValueMap actionMap = NotificationBuilder::registerActionEvent(
      content, launchAction ? LifeCycle::Terminated : currentLifeCycle(),
      NotificationBuilder::buttonActionType(button));
  if (launchAction) {
    initialAction_ = actionMap;
    finishLaunching();
  }
  emitAction(actionMap, launchAction);
}

void AwesomeNotifications::emitAction(const ValueMap& actionMap, bool launchAction) {
  if (!launchAction)
    emit(defs::EVENT_DEFAULT_ACTION, actionMap);
  else if (!launchActionRemoved_)
    unheardLaunchAction_ = actionMap;
  if (launchAction && listenersSet_) emitLaunchAction();
}

void AwesomeNotifications::emitLaunchAction() {
  auto launchAction = std::move(unheardLaunchAction_);
  unheardLaunchAction_.reset();
  if (!launchAction) return;
  // Dart keeps it from the listener if getInitialNotificationAction removed it meanwhile.
  (*launchAction)[defs::EVENT_LAUNCH_ACTION] = true;
  emit(defs::EVENT_DEFAULT_ACTION, *launchAction);
}

void AwesomeNotifications::onDismissed(int64_t id) { dismissed(id, currentLifeCycle()); }

void AwesomeNotifications::dismissed(int64_t id, LifeCycle lifeCycle) {
  auto model = store_->get(id);
  if (!model) return;
  ValueMap content = tracker_.resolve(NotificationBuilder::content(*model), id);
  emit(defs::EVENT_NOTIFICATION_DISMISSED,
       NotificationBuilder::registerDismissedEvent(content, lifeCycle));
  forgetIfGone(id);
}

void AwesomeNotifications::onMissedEvents(std::vector<MissedEvent> events,
                                          std::function<void()> delivered) {
  for (const auto& event : events) {
    if (event.displayedId == 0) continue;
    // Built now: the tap that started the app (activated after this) may
    // forget the model before Dart sets its listeners.
    if (auto model = store_->get(event.displayedId)) {
      if (event.created)
        missedCreations_[event.displayedId] = NotificationBuilder::registerCreatedEvent(
            NotificationBuilder::content(*model), LifeCycle::Terminated);
      ValueMap displayed = NotificationBuilder::registerDisplayedEvent(
          NotificationBuilder::content(*model), LifeCycle::Terminated);
      if (!event.displayedDate.empty())
        displayed[defs::NOTIFICATION_DISPLAYED_DATE] = event.displayedDate;
      missedDisplays_[event.displayedId] = displayed;
      // That tap reports this display.
      tracker_.recordDisplay(event.displayedId,
                             getString(displayed, defs::NOTIFICATION_DISPLAYED_DATE).value_or(""),
                             LifeCycle::Terminated);
    }
  }
  missedEvents_.insert(missedEvents_.end(), events.begin(), events.end());
  missedDelivered_ = std::move(delivered);
  if (listenersSet_) onListenersSet();
}

void AwesomeNotifications::onListenersSet() {
  listenersSet_ = true;
  auto events = std::move(missedEvents_);
  missedEvents_.clear();
  for (const auto& event : events) {
    if (event.activation)
      activate(*event.activation, true);
    else if (event.displayedId != 0)
      displayedWhileClosed(event.displayedId);
    else
      dismissed(event.dismissedId, LifeCycle::Terminated);
  }
  if (auto delivered = std::move(missedDelivered_)) {
    missedDelivered_ = nullptr;
    delivered();
  }
  // It came after them: it started the app.
  emitLaunchAction();
}

void AwesomeNotifications::displayedWhileClosed(int64_t id) {
  auto created = missedCreations_.find(id);
  if (created != missedCreations_.end()) {
    ValueMap event = std::move(created->second);
    missedCreations_.erase(created);
    emit(defs::EVENT_NOTIFICATION_CREATED, event);
  }
  auto it = missedDisplays_.find(id);
  if (it == missedDisplays_.end()) return;
  ValueMap displayed = std::move(it->second);
  missedDisplays_.erase(it);
  emit(defs::EVENT_NOTIFICATION_DISPLAYED, displayed);
}

// MARK: - Dismiss / cancel

void AwesomeNotifications::dismissIds(const std::vector<int64_t>& ids) {
  if (ids.empty()) return;
  presenter_->removeDelivered(ids);
  for (auto id : ids) {
    tracker_.forget(id);
    forgetIfGone(id);
  }
  notifyRemoved(ids);
}

void AwesomeNotifications::cancelIds(const std::vector<int64_t>& ids) {
  if (ids.empty()) return;
  presenter_->removePending(ids);
  presenter_->removeDelivered(ids);
  for (auto id : ids) tracker_.forget(id);
  store_->remove(ids);
  notifyRemoved(ids);
}

void AwesomeNotifications::dismiss(int64_t id) { dismissIds({id}); }

void AwesomeNotifications::cancel(int64_t id) { cancelIds({id}); }

void AwesomeNotifications::dismissByChannelKey(const std::string& key) {
  dismissIds(store_->idsWhereContent(defs::NOTIFICATION_CHANNEL_KEY, key));
}

void AwesomeNotifications::cancelByChannelKey(const std::string& key) {
  cancelIds(store_->idsWhereContent(defs::NOTIFICATION_CHANNEL_KEY, key));
}

void AwesomeNotifications::dismissByGroupKey(const std::string& key) {
  dismissIds(store_->idsWhereContent(defs::NOTIFICATION_GROUP_KEY, key));
}

void AwesomeNotifications::cancelByGroupKey(const std::string& key) {
  cancelIds(store_->idsWhereContent(defs::NOTIFICATION_GROUP_KEY, key));
}

std::vector<int64_t> AwesomeNotifications::activeIdsOnStatusBar() {
  return presenter_->deliveredIds();
}

bool AwesomeNotifications::isActiveOnStatusBar(int64_t id) {
  return contains(presenter_->deliveredIds(), id);
}

void AwesomeNotifications::dismissAll() {
  auto known = store_->ids();
  presenter_->removeAllDelivered();
  tracker_.forgetAll();
  auto pending = presenter_->pendingIds();
  store_->retainWhere([&](int64_t id) { return contains(pending, id); });
  notifyRemoved(known);
}

void AwesomeNotifications::cancelAll() {
  auto known = store_->ids();
  presenter_->removeAllPending();
  presenter_->removeAllDelivered();
  tracker_.forgetAll();
  store_->removeAll();
  notifyRemoved(known);
}

int AwesomeNotifications::addRemovalObserver(RemovalObserver observer) {
  int token = nextRemovalToken_++;
  removalObservers_.emplace_back(token, std::move(observer));
  return token;
}

void AwesomeNotifications::removeRemovalObserver(int token) {
  removalObservers_.erase(
      std::remove_if(removalObservers_.begin(), removalObservers_.end(),
                     [token](const auto& entry) { return entry.first == token; }),
      removalObservers_.end());
}

int AwesomeNotifications::addActivationInterceptor(ActivationInterceptor interceptor) {
  int token = nextInterceptorToken_++;
  activationInterceptors_.emplace_back(token, std::move(interceptor));
  return token;
}

void AwesomeNotifications::removeActivationInterceptor(int token) {
  activationInterceptors_.erase(
      std::remove_if(activationInterceptors_.begin(), activationInterceptors_.end(),
                     [token](const auto& entry) { return entry.first == token; }),
      activationInterceptors_.end());
}

void AwesomeNotifications::notifyRemoved(const std::vector<int64_t>& ids) {
  if (ids.empty()) return;
  // A copy: an observer may cancel more (re-entering) or unsubscribe.
  auto observers = removalObservers_;
  for (auto& entry : observers) entry.second(ids);
}

// MARK: - Schedules

bool AwesomeNotifications::rearm(const ValueMap& model) {
  auto chained = NotificationBuilderRegistry::shared().makeBuilder()->build(model);
  if (!chained || !chained->fireDate) return false;
  BuiltNotification built = NotificationBuilder::stampDisplayed(*chained);
  store_->put(built.id, built.model);
  deliver(built, [](bool) {});
  return true;
}

std::vector<ValueMap> AwesomeNotifications::pendingModels() {
  std::vector<ValueMap> models;
  std::set<int64_t> seen;
  for (auto id : presenter_->pendingIds()) {
    if (!seen.insert(id).second) continue;  // one entry per pre-armed occurrence
    if (auto model = store_->get(id)) models.push_back(*model);
  }
  return models;
}

void AwesomeNotifications::cancelSchedules(const std::vector<int64_t>& ids) {
  if (ids.empty()) return;
  presenter_->removePending(ids);
  // Keep the model of a schedule whose notification is still on screen.
  auto delivered = presenter_->deliveredIds();
  for (auto id : ids) {
    if (!contains(delivered, id)) store_->remove(id);
  }
}

void AwesomeNotifications::cancelAllSchedules() {
  auto pending = presenter_->pendingIds();
  std::set<int64_t> unique(pending.begin(), pending.end());
  cancelSchedules(std::vector<int64_t>(unique.begin(), unique.end()));
}

std::vector<int64_t> AwesomeNotifications::pendingIdsWhereContent(const std::string& key,
                                                                   const std::string& value) {
  auto pending = presenter_->pendingIds();
  std::vector<int64_t> result;
  for (auto id : store_->idsWhereContent(key, value)) {  // store ids are unique
    if (contains(pending, id)) result.push_back(id);
  }
  return result;
}

// MARK: - Helpers

void AwesomeNotifications::deliver(const BuiltNotification& built,
                                   std::function<void(bool)> done) {
  if (built.deliver)
    built.deliver(built, std::move(done));
  else
    presenter_->present(built, std::move(done));
}

void AwesomeNotifications::emit(const char* event, const ValueMap& content) {
  AwesomeEventsReceiver::shared().notify(event, content);
}

LifeCycle AwesomeNotifications::currentLifeCycle() const {
  return lifeCycle_ ? lifeCycle_() : LifeCycle::Foreground;
}

void AwesomeNotifications::forgetIfGone(int64_t id) {
  if (!contains(presenter_->pendingIds(), id)) store_->remove(id);
}

int64_t AwesomeNotifications::groupedId(const ValueMap& model, int64_t id, bool* groupOnScreen) {
  ValueMap content = NotificationBuilder::content(model);
  std::string groupKey = getString(content, defs::NOTIFICATION_GROUP_KEY).value_or("");
  if (groupKey.empty()) {
    groups_.erase(id);
    return id;
  }

  // The group's notifications on screen, first registered first. A group that
  // left the screen is forgotten.
  auto delivered = presenter_->deliveredIds();
  std::vector<std::pair<uint64_t, int64_t>> onScreen;
  for (auto it = groups_.begin(); it != groups_.end();) {
    if (!contains(delivered, it->first)) {
      it = groups_.erase(it);
      continue;
    }
    if (it->second.first == groupKey) onScreen.emplace_back(it->second.second, it->first);
    ++it;
  }
  std::sort(onScreen.begin(), onScreen.end());
  if (groupOnScreen) *groupOnScreen = !onScreen.empty();

  int64_t shownId = id;
  if (!onScreen.empty() && joinsItsGroup(model, content)) shownId = onScreen.front().second;

  auto existing = groups_.find(shownId);
  if (existing == groups_.end() || existing->second.first != groupKey)
    groups_[shownId] = {groupKey, nextGroupOrder_++};
  return shownId;
}

ValueMap AwesomeNotifications::stackMessage(const ValueMap& content, bool groupOnScreen) {
  std::string layout = getString(content, defs::NOTIFICATION_LAYOUT).value_or("");
  if (layout == "MediaPlayer") return content;
  std::string groupKey = getString(content, defs::NOTIFICATION_GROUP_KEY).value_or("");

  ValueMap message{
      {defs::NOTIFICATION_MESSAGE_TITLE, Value(getString(content, defs::NOTIFICATION_TITLE).value_or(""))},
      {defs::NOTIFICATION_MESSAGE_TEXT, Value(getString(content, defs::NOTIFICATION_BODY).value_or(""))},
      {defs::NOTIFICATION_MESSAGE_TIMESTAMP,
       Value(static_cast<int64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(
                                      std::chrono::system_clock::now().time_since_epoch())
                                      .count()))}};
  if (auto icon = getString(content, defs::NOTIFICATION_LARGE_ICON))
    message[defs::NOTIFICATION_MESSAGE_LARGE_ICON] = Value(*icon);

  ValueList messages;
  if (!groupKey.empty()) {
    std::string queue = groupKey + (layout == "MessagingGroup" ? ".Gr" : "");
    if (!groupOnScreen) messages_.erase(queue);
    // Messages the content brings replace the group's.
    ValueList given = getList(content, defs::NOTIFICATION_MESSAGES);
    messages = given.empty() ? messages_[queue] : given;
    messages.push_back(Value(message));
    while (messages.size() > Freedesktop::kMaxMessages) messages.erase(messages.begin());
    messages_[queue] = messages;
  } else {
    messages.push_back(Value(message));
  }
  ValueMap stacked = content;
  stacked[defs::NOTIFICATION_MESSAGES] = Value(std::move(messages));
  return stacked;
}

}  // namespace awn
