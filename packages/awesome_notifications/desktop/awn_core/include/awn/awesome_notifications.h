#pragma once

#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "awn/displayed_tracker.h"
#include "awn/exception.h"
#include "awn/export.h"
#include "awn/notification_store.h"
#include "awn/platform.h"
#include "awn/value.h"

namespace awn {

/// Flutter-free notification engine for the desktop platforms (Windows, Linux),
/// with the same behavior as the Apple core's `AwesomeNotifications`: it runs
/// the decorator chain, persists the models, stamps and broadcasts the lifecycle
/// events and settles the launch action. The OS side is a `NotificationPresenter`.
///
/// Every public method runs on the platform thread (the bridge posts OS
/// callbacks there through the `Dispatcher` before calling in).
class AWN_API AwesomeNotifications {
 public:
  /// `displayOnForeground` / `displayOnBackground` in the current lifecycle
  /// (default yes): for a presenter showing scheduled notifications by itself.
  bool shouldDisplay(const ValueMap& content) const;

  using LifeCycleProvider = std::function<LifeCycle()>;

  /// The engine the plugin bridge configures; decorators reach it here.
  static AwesomeNotifications& shared();

  AwesomeNotifications();

  /// `launchedByNotification`: the process was started by a notification
  /// activation (the bridge reads it from the command line), so the launch must
  /// wait for that activation before answering getInitialAction.
  void configure(std::shared_ptr<NotificationPresenter> presenter,
                 std::shared_ptr<Dispatcher> dispatcher,
                 std::shared_ptr<NotificationStore> store, bool launchedByNotification,
                 LifeCycleProvider lifeCycle = nullptr);
  bool isConfigured() const { return presenter_ != nullptr; }

  // Setup
  void initialize(const ValueList& channels);
  void setChannel(const ValueMap& channel);
  std::optional<ValueMap> channel(const std::string& key) const;
  /// The channel `key` as the app last saved it in `directory` (its data
  /// folder), for a process that shows notifications while the app is closed.
  static std::optional<ValueMap> savedChannel(const std::filesystem::path& directory,
                                              const std::string& key);
  /// Whether a registered channel was removed (0.12.1).
  bool removeChannel(const std::string& key);

  // Badge (0.12.1): kept in the app's data folder, shown by the presenter.
  int64_t badge() const { return badge_; }
  void setBadge(int64_t count);

  /// The app's current lifecycle.
  LifeCycle currentLifeCycle() const;

  // Permissions
  void isNotificationAllowed(std::function<void(bool)> done);
  void requestPermission(std::function<void(bool)> done);
  std::string localTimeZone();

  // Launch / initial action
  void finishLaunching();
  /// The action that started the app, or null; answered once the launch is
  /// settled. As 0.12.1, `removeFromEvents` keeps it from Dart's action
  /// listener if it hasn't reached it yet; it stays the initial action.
  void getInitialAction(bool removeFromEvents, std::function<void(const Value&)> done);

  // Create
  /// `done` answers the created flag; `fail` (when given) receives a
  /// decorator's rejection, otherwise reported as created = false.
  void createNotification(
      const ValueMap& model, std::function<void(bool)> done,
      std::function<void(const AwesomeNotificationsException&)> fail = nullptr);

  // OS callbacks (posted to the platform thread by the bridge)
  /// Returns the action type of what was activated (the bridge brings the app
  /// window forward unless it is a silent/dismiss action), or nullopt when the
  /// activation is not one of ours.
  std::optional<ActionType> onActivated(const Activation& activation);
  void onDismissed(int64_t id);
  /// Emits the action event of `model` as if `button` (keyed `buttonKey`, with
  /// the typed `input`) was pressed, for a control that is not one of the
  /// model's buttons (e.g. a media control). Leaves the notification and its
  /// stored model alone.
  void dispatchAction(const ValueMap& model, const std::string& buttonKey,
                      const std::optional<std::string>& input, const ValueMap& button);
  /// A scheduled notification fired while the app was running.
  void onDisplayed(int64_t id);

  /// What happened to the app's notifications while the app was closed, kept
  /// by the platform until the app started again: a silent or dismiss action
  /// (an activation), a scheduled notification shown (an id and the date), a
  /// notification created and shown (a push: `created`), or a dismissal (an
  /// id). As 0.12.1 Android, they are delivered with the
  /// terminated lifecycle, once Dart has set its listeners (setEventHandles),
  /// before the action that started the app; `delivered` is then called.
  struct MissedEvent {
    std::optional<Activation> activation;
    int64_t dismissedId = 0;
    int64_t displayedId = 0;
    std::string displayedDate;
    /// The displayed one was also created while the app was closed.
    bool created = false;
  };
  void onMissedEvents(std::vector<MissedEvent> events, std::function<void()> delivered);
  /// Dart set its listeners: delivers the missed events.
  void onListenersSet();

  // Dismiss (remove from screen, keep schedule) / cancel (both)
  void dismiss(int64_t id);
  void cancel(int64_t id);
  void dismissByChannelKey(const std::string& key);
  void cancelByChannelKey(const std::string& key);
  void dismissByGroupKey(const std::string& key);
  void cancelByGroupKey(const std::string& key);
  void dismissAll();
  void cancelAll();

  /// The ids of the app's notifications the OS shows (Action Center on
  /// Windows), as Android's status bar.
  std::vector<int64_t> activeIdsOnStatusBar();
  bool isActiveOnStatusBar(int64_t id);

  /// Observes the notifications removed by the dismiss / cancel calls above
  /// (every variant): a decorator that delivers a notification itself
  /// (`BuiltNotification::deliver`, e.g. a system media session) releases what
  /// it shows. Called on the platform thread, after the removal, with the ids
  /// removed (for dismissAll / cancelAll: every id the engine knew). Returns a
  /// token for `removeRemovalObserver`.
  using RemovalObserver = std::function<void(const std::vector<int64_t>& ids)>;
  int addRemovalObserver(RemovalObserver observer);
  void removeRemovalObserver(int token);

  /// Lets a decorator take over the activations of its own notifications
  /// (e.g. a call's Accept / Decline). Called first by `onActivated`, on the
  /// platform thread, with the stored model and the activated button's key
  /// (empty for the notification itself). Returning an action type handles the
  /// activation: the engine then emits nothing and leaves the notification and
  /// its model alone (the decorator emits through `dispatchAction` if it must),
  /// settles the launch and answers that type. nullopt: the engine handles it
  /// as usual. Returns a token for `removeActivationInterceptor`.
  using ActivationInterceptor = std::function<std::optional<ActionType>(
      const ValueMap& model, const std::string& buttonKey, const Activation& activation)>;
  int addActivationInterceptor(ActivationInterceptor interceptor);
  void removeActivationInterceptor(int token);

  // Schedule management (for the scheduling decorator)
  /// Re-runs the builder chain on a stored model and re-presents it without
  /// emitting events (tops up the pre-armed occurrences of a repeating schedule).
  bool rearm(const ValueMap& model);
  /// Models of the scheduled notifications (one per id).
  std::vector<ValueMap> pendingModels();
  void cancelSchedules(const std::vector<int64_t>& ids);
  void cancelAllSchedules();
  std::vector<int64_t> pendingIdsWhereContent(const std::string& key, const std::string& value);

  NotificationPresenter* presenter() const { return presenter_.get(); }
  NotificationStore* store() const { return store_.get(); }

 private:
  void emit(const char* event, const ValueMap& content);
  /// The action that started the app goes to Dart's listeners once they
  /// exist (0.12.1), unless getInitialAction removed it from the events.
  void emitLaunchAction();
  void emitAction(const ValueMap& actionMap, bool launchAction);
  /// `missed`: the activation happened while the app was closed.
  std::optional<ActionType> activate(const Activation& activation, bool missed);
  void dismissed(int64_t id, LifeCycle lifeCycle);
  void displayedWhileClosed(int64_t id);
  /// Drops the stored model of a notification that left the screen, unless it is
  /// still scheduled (a repeating schedule re-arms with the same id).
  void forgetIfGone(int64_t id);
  void dismissIds(const std::vector<int64_t>& ids);
  void cancelIds(const std::vector<int64_t>& ids);
  void notifyRemoved(const std::vector<int64_t>& ids);
  /// Through the decorator's own delivery when it set one, else the presenter.
  void deliver(const BuiltNotification& built, std::function<void(bool)> done);
  /// 0.12.1 Android: a Messaging / MessagingGroup message (with a title) or a
  /// MediaPlayer notification is shown under the id of the first notification
  /// of its group still on screen. Also records [model]'s group for the next.
  /// `groupOnScreen`: whether the group had a notification on screen before.
  int64_t groupedId(const ValueMap& model, int64_t id, bool* groupOnScreen = nullptr);
  /// 0.12.1 Android: a Messaging / MessagingGroup message (with a title) is
  /// added to its group's messages, which its notification shows; they start
  /// over once the group left the screen. Returns the content with them.
  ValueMap stackMessage(const ValueMap& content, bool groupOnScreen);

  /// The group key and first-registration order of each notification shown
  /// with a `groupKey`, as 0.12 Android kept them in the notification's
  /// extras: a repost of the same id in the same group keeps its order.
  std::map<int64_t, std::pair<std::string, uint64_t>> groups_;
  uint64_t nextGroupOrder_ = 1;
  /// The messages of each Messaging group (groupKey, ".Gr" for MessagingGroup).
  std::map<std::string, ValueList> messages_;

  std::shared_ptr<NotificationPresenter> presenter_;
  std::shared_ptr<Dispatcher> dispatcher_;
  std::shared_ptr<NotificationStore> store_;
  LifeCycleProvider lifeCycle_;
  DisplayedLifecycleTracker tracker_;
  std::map<std::string, ValueMap> channels_;
  /// Keeps the channels in the data folder, for the processes that show
  /// notifications while the app is closed (savedChannel).
  void saveChannels() const;
  /// The content's `badge`, else one more for a channel showing badges.
  void applyBadge(const ValueMap& content);
  int64_t badge_ = 0;

  bool launchedByNotification_ = false;
  bool didFinishLaunch_ = false;
  Value initialAction_;
  bool launchActionRemoved_ = false;
  std::vector<std::function<void(const Value&)>> pendingInitialActions_;
  std::vector<std::pair<int, RemovalObserver>> removalObservers_;
  int nextRemovalToken_ = 1;
  std::vector<std::pair<int, ActivationInterceptor>> activationInterceptors_;
  std::vector<MissedEvent> missedEvents_;
  /// The displayed events of the missed displays, built when they arrived.
  std::map<int64_t, ValueMap> missedDisplays_;
  /// The created events of the missed creations, built when they arrived.
  std::map<int64_t, ValueMap> missedCreations_;
  std::optional<ValueMap> unheardLaunchAction_;
  std::function<void()> missedDelivered_;
  bool listenersSet_ = false;
  int nextInterceptorToken_ = 1;
};

}  // namespace awn
