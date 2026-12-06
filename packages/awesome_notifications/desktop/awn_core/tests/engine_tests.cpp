#include <algorithm>
#include <memory>

#include "awn/awesome_notifications.h"
#include "awn/method_router.h"
#include "awn/registries.h"
#include "awn_test.h"

using namespace awn;

namespace {

/// Records what the engine asks of the OS; `present` succeeds synchronously.
class FakePresenter : public NotificationPresenter {
 public:
  std::vector<BuiltNotification> presented;
  std::vector<int64_t> delivered, pending;
  bool allowed = true;
  bool presentSucceeds = true;

  void present(const BuiltNotification& built, std::function<void(bool)> done) override {
    if (presentSucceeds) {
      presented.push_back(built);
      (built.fireDate ? pending : delivered).push_back(built.id);
    }
    done(presentSucceeds);
  }
  void removeDelivered(const std::vector<int64_t>& ids) override { erase(delivered, ids); }
  void removeAllDelivered() override { delivered.clear(); }
  void removePending(const std::vector<int64_t>& ids) override { erase(pending, ids); }
  void removeAllPending() override { pending.clear(); }
  std::vector<int64_t> deliveredIds() override { return delivered; }
  std::vector<int64_t> pendingIds() override { return pending; }
  bool isAllowed() override { return allowed; }
  void requestPermission(std::function<void(bool)> done) override { done(allowed); }
  int settingsOpened = 0;
  bool openSettings() override {
    ++settingsOpened;
    return true;
  }
  std::string localTimeZone() override { return "America/Sao_Paulo"; }
  int64_t utcOffset(const std::string& zone, TimePoint) override {
    return zone == "America/Sao_Paulo" ? -3 * 3600 : 0;
  }
  std::string systemLanguage() override { return "pt-br"; }
  std::filesystem::path directory;
  std::filesystem::path dataDirectory() override { return directory; }

 private:
  static void erase(std::vector<int64_t>& from, const std::vector<int64_t>& ids) {
    from.erase(std::remove_if(from.begin(), from.end(),
                              [&](int64_t id) {
                                return std::find(ids.begin(), ids.end(), id) != ids.end();
                              }),
               from.end());
  }
};

class InlineDispatcher : public Dispatcher {
 public:
  void post(std::function<void()> work) override { work(); }
};

struct Event {
  std::string name;
  ValueMap content;
};

/// A fresh engine wired to fakes, recording the events it broadcasts.
struct Harness {
  std::shared_ptr<FakePresenter> presenter = std::make_shared<FakePresenter>();
  std::shared_ptr<NotificationStore> store = std::make_shared<NotificationStore>();
  AwesomeNotifications engine;
  std::vector<Event> events;
  int token;
  LifeCycle lifeCycle = LifeCycle::Foreground;

  explicit Harness(bool launchedByNotification = false) {
    NotificationBuilderRegistry::shared().clearForTest();
    AwesomeMethodHandlerRegistry::shared().clearForTest();
    engine.configure(presenter, std::make_shared<InlineDispatcher>(), store,
                     launchedByNotification, [this] { return lifeCycle; });
    for (const std::string key : {"basic", "a", "b"}) {
      ValueMap channel;
      channel["channelKey"] = Value(key);
      engine.setChannel(channel);
    }
    token = AwesomeEventsReceiver::shared().subscribe(
        [this](const std::string& name, const ValueMap& content) {
          events.push_back({name, content});
        });
  }
  ~Harness() { AwesomeEventsReceiver::shared().unsubscribe(token); }

  bool create(ValueMap model) {
    bool created = false;
    engine.createNotification(model, [&](bool ok) { created = ok; });
    return created;
  }

  const Event* last(const std::string& name) const {
    for (auto it = events.rbegin(); it != events.rend(); ++it)
      if (it->name == name) return &*it;
    return nullptr;
  }
};

ValueMap model(int id, ValueMap extra = {}, ValueList buttons = {}) {
  ValueMap content{{"id", id}, {"title", "T"}, {"channelKey", "basic"}};
  for (auto& [k, v] : extra) content[k] = v;
  ValueMap m{{"content", content}};
  if (!buttons.empty()) m["actionButtons"] = buttons;
  return m;
}

std::string str(const ValueMap& map, const char* key) { return getString(map, key).value_or(""); }
/// Whether an action event is marked as the action that started the app.
bool markedLaunch(const ValueMap& map) {
  auto it = map.find("isLaunchAction");
  return it != map.end() && it->second.asBool().value_or(false);
}

/// A decorator that schedules every notification one hour ahead.
class ScheduleEverything : public NotificationBuilder {
 public:
  using NotificationBuilder::NotificationBuilder;
  std::optional<BuiltNotification> build(const ValueMap& m) override {
    auto built = next(m);
    if (built) built->fireDate = DateUtils::now() + std::chrono::hours(1);
    return built;
  }
};

}  // namespace

TEST(CreateEmitsCreatedAndDisplayedAndStoresModel) {
  Harness h;
  EXPECT_TRUE(h.create(model(1)));
  EXPECT_EQ(h.presenter->presented.size(), size_t(1));
  EXPECT_TRUE(h.store->get(1).has_value());
  auto created = h.last("notificationCreated");
  EXPECT_TRUE(created != nullptr);
  EXPECT_EQ(str(created->content, "createdSource"), std::string("Local"));
  EXPECT_FALSE(str(created->content, "createdDate").empty());
  auto displayed = h.last("notificationDisplayed");
  EXPECT_TRUE(displayed != nullptr);
  EXPECT_EQ(str(displayed->content, "displayedLifeCycle"), std::string("Foreground"));
}

TEST(CreateWithoutIdFails) {
  Harness h;
  EXPECT_FALSE(h.create(ValueMap{{"content", ValueMap{{"title", "no id"}}}}));
  EXPECT_TRUE(h.events.empty());
}

TEST(FailedPresentDropsTheModel) {
  Harness h;
  h.presenter->presentSucceeds = false;
  EXPECT_FALSE(h.create(model(1)));
  EXPECT_FALSE(h.store->get(1).has_value());
  EXPECT_TRUE(h.events.empty());
}

TEST(TapEmitsActionAndForgetsTheModel) {
  Harness h;
  h.create(model(3, {{"payload", ValueMap{{"k", "v"}}}}));
  auto type = h.engine.onActivated({LaunchArgs::encode(3), {}});
  EXPECT_TRUE(type == ActionType::Default);
  auto action = h.last("defaultAction");
  EXPECT_TRUE(action != nullptr);
  EXPECT_EQ(str(action->content, "actionLifeCycle"), std::string("Foreground"));
  EXPECT_EQ(str(action->content, "actionType"), std::string("Default"));
  EXPECT_FALSE(str(action->content, "createdDate").empty());
  EXPECT_EQ(getString(getMap(action->content, "payload"), "k").value_or(""), std::string("v"));
  EXPECT_FALSE(h.store->get(3).has_value());
}

TEST(ButtonActivationCarriesKeyAndTypedText) {
  Harness h;
  h.create(model(4, {}, ValueList{ValueMap{{"key", "REPLY"}, {"label", "Label"}, {"requireInputText", true}}}));
  h.engine.onActivated({LaunchArgs::encode(4, "REPLY"), {{"REPLY", "hello"}}});
  auto action = h.last("defaultAction");
  EXPECT_EQ(str(action->content, "buttonKeyPressed"), std::string("REPLY"));
  EXPECT_EQ(str(action->content, "buttonKeyInput"), std::string("hello"));
}

TEST(DismissActionButtonEmitsDismissed) {
  Harness h;
  h.create(model(5, {}, ValueList{ValueMap{{"key", "X"}, {"label", "Label"}, {"actionType", "DismissAction"}}}));
  auto type = h.engine.onActivated({LaunchArgs::encode(5, "X"), {}});
  EXPECT_TRUE(type == ActionType::DismissAction);
  EXPECT_TRUE(h.last("notificationDismissed") != nullptr);
  EXPECT_TRUE(h.last("defaultAction") == nullptr);
}

TEST(ActivationInterceptorTakesOverItsButtons) {
  Harness h;
  std::vector<std::string> seen;
  int token = h.engine.addActivationInterceptor(
      [&](const ValueMap& m, const std::string& key, const Activation&) -> std::optional<ActionType> {
        seen.push_back(key);
        if (key != "OWN") return std::nullopt;
        EXPECT_EQ(NotificationBuilder::readId(NotificationBuilder::content(m)).value_or(0),
                  int64_t(6));
        return ActionType::SilentAction;
      });
  h.create(model(6, {}, ValueList{ValueMap{{"key", "OWN"}, {"label", "Label"}}, ValueMap{{"key", "OTHER"}, {"label", "Label"}}}));
  auto type = h.engine.onActivated({LaunchArgs::encode(6, "OWN"), {}});
  EXPECT_TRUE(type == ActionType::SilentAction);
  EXPECT_TRUE(h.last("defaultAction") == nullptr);
  EXPECT_TRUE(h.store->get(6).has_value());  // left alone
  // Not its own: the engine handles it as usual.
  h.engine.onActivated({LaunchArgs::encode(6, "OTHER"), {}});
  EXPECT_EQ(str(h.last("defaultAction")->content, "buttonKeyPressed"), std::string("OTHER"));
  EXPECT_EQ(seen, (std::vector<std::string>{"OWN", "OTHER"}));
  h.engine.removeActivationInterceptor(token);
  h.create(model(7, {}, ValueList{ValueMap{{"key", "OWN"}, {"label", "Label"}}}));
  h.engine.onActivated({LaunchArgs::encode(7, "OWN"), {}});
  EXPECT_EQ(seen.size(), size_t(2));
  EXPECT_EQ(str(h.last("defaultAction")->content, "buttonKeyPressed"), std::string("OWN"));
}

TEST(InterceptedLaunchActivationSettlesTheLaunch) {
  Harness h(/*launchedByNotification=*/true);
  h.store->put(8, model(8));
  h.engine.addActivationInterceptor(
      [](const ValueMap&, const std::string&, const Activation&) -> std::optional<ActionType> {
        return ActionType::Default;
      });
  Value initial("unanswered");
  h.engine.getInitialAction(false, [&](const Value& v) { initial = v; });
  EXPECT_TRUE(initial == Value("unanswered"));  // waiting for the launch activation
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  EXPECT_TRUE(initial.isNull());  // settled, nothing emitted by the engine
}

TEST(ForeignActivationIsIgnored) {
  Harness h;
  EXPECT_FALSE(h.engine.onActivated({"something-else", {}}).has_value());
  EXPECT_FALSE(h.engine.onActivated({LaunchArgs::encode(99), {}}).has_value());
  EXPECT_TRUE(h.events.empty());
}

TEST(LaunchActivationBecomesTheInitialAction) {
  Harness h(/*launchedByNotification=*/true);
  h.store->put(8, model(8));  // created by a previous process

  Value initial;
  bool answered = false;
  h.engine.getInitialAction(false, [&](const Value& v) {
    initial = v;
    answered = true;
  });
  EXPECT_FALSE(answered);  // parked until the activation arrives

  h.engine.onActivated({LaunchArgs::encode(8), {}});
  EXPECT_TRUE(answered);
  EXPECT_EQ(initial["actionLifeCycle"].asString().value_or(""), std::string("Terminated"));
  EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
}

TEST(NormalLaunchHasNoInitialAction) {
  Harness h;
  bool answered = false;
  h.engine.getInitialAction(false, [&](const Value& v) {
    answered = true;
    EXPECT_TRUE(v.isNull());
  });
  EXPECT_TRUE(answered);
}

TEST(LaunchTimeoutSettlesWithNull) {
  Harness h(true);
  bool answered = false;
  h.engine.getInitialAction(false, [&](const Value& v) {
    answered = true;
    EXPECT_TRUE(v.isNull());
  });
  h.engine.finishLaunching();  // the bridge's timeout
  EXPECT_TRUE(answered);
}

// MARK: - getInitialNotificationAction (0.12.1)
//
// The action that started the app (a tap or a button, with the app closed) is
// the initial action, with the terminated lifecycle. Dart's action listener
// also receives it once, when the listeners are set, unless
// getInitialNotificationAction(removeFromActionEvents: true) came first; it
// stays the initial action either way.

namespace {

/// What Dart's setListeners sends.
void setListeners(AwesomeNotifications& engine) {
  AwesomeMethodRouter router(engine);
  router.handle("setEventHandles", Value(ValueMap{}), [](const Value&) {});
}

/// getInitialNotificationAction through the method channel; "unanswered"
/// until the engine answers.
Value initialAction(AwesomeNotifications& engine, bool removeFromActionEvents, Value* into) {
  *into = Value("unanswered");
  AwesomeMethodRouter router(engine);
  router.handle("getInitialAction", Value(removeFromActionEvents),
                [into](const Value& action) { *into = action; });
  return *into;
}

/// A harness for an app started by notification 8 (stored by the process
/// that showed it), with a button "ACCEPT" and a reply "REPLY".
struct LaunchHarness : Harness {
  LaunchHarness() : Harness(/*launchedByNotification=*/true) {
    store->put(8, model(8, {{"payload", ValueMap{{"k", "v"}}}},
                        ValueList{ValueMap{{"key", "ACCEPT"}, {"label", "Accept"}},
                                  ValueMap{{"key", "REPLY"},
                                           {"label", "Reply"},
                                           {"requireInputText", true}}}));
  }
  size_t actionsHeard() const {
    return static_cast<size_t>(std::count_if(events.begin(), events.end(), [](const Event& e) {
      return e.name == "defaultAction";
    }));
  }
};

}  // namespace

TEST(InitialActionIsNullWhenTheAppWasNotStartedByANotification) {
  Harness h;
  Value initial;
  initialAction(h.engine, false, &initial);
  EXPECT_TRUE(initial.isNull());
  initialAction(h.engine, true, &initial);
  EXPECT_TRUE(initial.isNull());
}

TEST(InitialActionIsTheTapThatStartedTheApp) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  Value initial;
  initialAction(h.engine, false, &initial);
  EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
  EXPECT_EQ(initial["actionLifeCycle"].asString().value_or(""), std::string("Terminated"));
  EXPECT_EQ(initial["actionType"].asString().value_or(""), std::string("Default"));
  EXPECT_EQ(initial["buttonKeyPressed"].asString().value_or(""), std::string(""));
  EXPECT_EQ(getString(initial["payload"].map(), "k").value_or(""), std::string("v"));
}

TEST(InitialActionCarriesTheButtonAndTheTypedText) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8, "REPLY"), {{"REPLY", "hello"}}});
  Value initial;
  initialAction(h.engine, false, &initial);
  EXPECT_EQ(initial["buttonKeyPressed"].asString().value_or(""), std::string("REPLY"));
  EXPECT_EQ(initial["buttonKeyInput"].asString().value_or(""), std::string("hello"));
  EXPECT_EQ(initial["actionLifeCycle"].asString().value_or(""), std::string("Terminated"));
}

TEST(InitialActionAskedBeforeTheActivationWaitsForIt) {
  LaunchHarness h;
  Value first, second;
  initialAction(h.engine, false, &first);
  initialAction(h.engine, false, &second);
  EXPECT_TRUE(first == Value("unanswered"));
  EXPECT_TRUE(second == Value("unanswered"));
  h.engine.onActivated({LaunchArgs::encode(8, "ACCEPT"), {}});
  // Every call waiting is answered.
  EXPECT_EQ(first["buttonKeyPressed"].asString().value_or(""), std::string("ACCEPT"));
  EXPECT_EQ(second["buttonKeyPressed"].asString().value_or(""), std::string("ACCEPT"));
}

TEST(InitialActionIsNullWhenTheActivationNeverComes) {
  LaunchHarness h;
  Value initial;
  initialAction(h.engine, false, &initial);
  h.engine.finishLaunching();  // the bridge's timeout
  EXPECT_TRUE(initial.isNull());
}

TEST(InitialActionIsNullForANotificationNoLongerKnown) {
  Harness h(/*launchedByNotification=*/true);
  Value initial;
  initialAction(h.engine, false, &initial);
  h.engine.onActivated({LaunchArgs::encode(77), {}});
  EXPECT_TRUE(initial.isNull());
  setListeners(h.engine);
  EXPECT_TRUE(h.events.empty());
}

TEST(InitialActionStaysTheSameOnEveryCall) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  Value initial;
  for (bool remove : {false, true, false}) {
    initialAction(h.engine, remove, &initial);
    EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
  }
}

TEST(LaunchActionReachesTheListenerOnceTheListenersAreSet) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8, "ACCEPT"), {}});
  EXPECT_EQ(h.actionsHeard(), size_t(0));  // no listener yet
  Value initial;
  initialAction(h.engine, false, &initial);
  EXPECT_EQ(h.actionsHeard(), size_t(0));
  setListeners(h.engine);
  EXPECT_EQ(h.actionsHeard(), size_t(1));
  auto action = h.last("defaultAction");
  EXPECT_EQ(str(action->content, "buttonKeyPressed"), std::string("ACCEPT"));
  EXPECT_EQ(str(action->content, "actionLifeCycle"), std::string("Terminated"));
  // Dart keeps it from the listener if removeFromActionEvents was asked meanwhile.
  EXPECT_TRUE(markedLaunch(action->content));
  setListeners(h.engine);  // set again (e.g. another screen)
  EXPECT_EQ(h.actionsHeard(), size_t(1));
}

TEST(LaunchActionReachesTheListenerWhenItIsNeverAskedFor) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  setListeners(h.engine);
  EXPECT_EQ(h.actionsHeard(), size_t(1));
}

TEST(LaunchActionRemovedBeforeTheListenersDoesNotReachThem) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  Value initial;
  initialAction(h.engine, true, &initial);
  EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
  setListeners(h.engine);
  EXPECT_EQ(h.actionsHeard(), size_t(0));
}

TEST(LaunchActionRemovedBeforeItArrivesDoesNotReachTheListeners) {
  LaunchHarness h;
  Value initial;
  initialAction(h.engine, true, &initial);  // waiting for the activation
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
  setListeners(h.engine);
  EXPECT_EQ(h.actionsHeard(), size_t(0));
}

TEST(LaunchActionRemovedAfterTheListenersWasAlreadyHeard) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  setListeners(h.engine);
  EXPECT_EQ(h.actionsHeard(), size_t(1));
  Value initial;
  initialAction(h.engine, true, &initial);  // too late: already delivered
  EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
  EXPECT_EQ(h.actionsHeard(), size_t(1));
}

TEST(ActionsAfterTheLaunchAreNotTheInitialAction) {
  LaunchHarness h;
  h.engine.onActivated({LaunchArgs::encode(8), {}});
  setListeners(h.engine);
  h.store->put(9, model(9));
  h.engine.onActivated({LaunchArgs::encode(9), {}});  // app running
  EXPECT_EQ(h.actionsHeard(), size_t(2));
  EXPECT_EQ(str(h.last("defaultAction")->content, "actionLifeCycle"), std::string("Foreground"));
  EXPECT_FALSE(markedLaunch(h.last("defaultAction")->content));
  Value initial;
  initialAction(h.engine, true, &initial);
  EXPECT_EQ(initial["id"].asInt().value_or(0), int64_t(8));
  EXPECT_FALSE(initial["isLaunchAction"].asBool().value_or(false));
}

TEST(ActionsOfAnAppNotStartedByANotificationAreNotTheInitialAction) {
  Harness h;
  setListeners(h.engine);
  h.create(model(3));
  h.engine.onActivated({LaunchArgs::encode(3), {}});
  Value initial;
  initialAction(h.engine, false, &initial);
  EXPECT_TRUE(initial.isNull());
  EXPECT_EQ(str(h.last("defaultAction")->content, "actionLifeCycle"), std::string("Foreground"));
}

TEST(DismissActionThatStartedTheAppIsNoInitialAction) {
  Harness h(/*launchedByNotification=*/true);
  h.store->put(5, model(5, {}, ValueList{ValueMap{{"key", "X"}, {"label", "X"},
                                                   {"actionType", "DismissAction"}}}));
  Value initial;
  initialAction(h.engine, false, &initial);
  h.engine.onActivated({LaunchArgs::encode(5, "X"), {}});
  EXPECT_TRUE(initial.isNull());
  EXPECT_TRUE(h.last("notificationDismissed") != nullptr);
}

TEST(ScheduledNotificationIsPendingAndPredictedTerminated) {
  Harness h;
  NotificationBuilderRegistry::shared().registerDecorator(
      10, [](auto inner) { return std::make_shared<ScheduleEverything>(inner); });
  h.create(model(6));
  EXPECT_EQ(h.presenter->pending, (std::vector<int64_t>{6}));
  EXPECT_TRUE(h.last("notificationDisplayed") == nullptr);
  auto stored = NotificationBuilder::content(*h.store->get(6));
  EXPECT_EQ(str(stored, "displayedLifeCycle"), std::string("Terminated"));

  // It fires while the app runs: the tap reports the real displayed lifecycle.
  h.engine.onDisplayed(6);
  h.engine.onActivated({LaunchArgs::encode(6), {}});
  EXPECT_EQ(str(h.last("defaultAction")->content, "displayedLifeCycle"),
            std::string("Foreground"));
  // Still pending (a repeating schedule re-arms with the same id): model kept.
  EXPECT_TRUE(h.store->get(6).has_value());
}

TEST(ScheduledNotificationDisplayedInTheBackgroundReportsBackground) {
  Harness h;
  NotificationBuilderRegistry::shared().registerDecorator(
      10, [](auto inner) { return std::make_shared<ScheduleEverything>(inner); });
  h.create(model(6));
  h.lifeCycle = LifeCycle::Background;  // minimized when it fires
  h.engine.onDisplayed(6);
  EXPECT_EQ(str(h.last("notificationDisplayed")->content, "displayedLifeCycle"),
            std::string("Background"));
  h.engine.onActivated({LaunchArgs::encode(6), {}});
  auto action = h.last("defaultAction");
  EXPECT_EQ(str(action->content, "displayedLifeCycle"), std::string("Background"));
  EXPECT_EQ(str(action->content, "displayedDate"),
            str(h.last("notificationDisplayed")->content, "displayedDate"));
  EXPECT_EQ(str(action->content, "actionLifeCycle"), std::string("Background"));
}

TEST(DismissKeepsScheduleCancelRemovesAll) {
  Harness h;
  h.create(model(1));
  h.presenter->pending.push_back(1);  // also re-armed as a schedule
  h.engine.dismiss(1);
  EXPECT_TRUE(h.presenter->delivered.empty());
  EXPECT_TRUE(h.store->get(1).has_value());
  h.engine.cancel(1);
  EXPECT_TRUE(h.presenter->pending.empty());
  EXPECT_FALSE(h.store->get(1).has_value());
}

TEST(ChannelAndGroupFilters) {
  Harness h;
  h.create(model(1, {{"channelKey", "a"}, {"groupKey", "g"}}));
  h.create(model(2, {{"channelKey", "b"}, {"groupKey", "g"}}));
  h.create(model(3, {{"channelKey", "a"}}));
  h.engine.dismissByChannelKey("a");
  EXPECT_EQ(h.presenter->delivered, (std::vector<int64_t>{2}));
  h.engine.cancelByGroupKey("g");
  EXPECT_TRUE(h.presenter->delivered.empty());
  EXPECT_TRUE(h.store->ids().empty());
}

TEST(InitializePrunesModelsTheOsNoLongerHas) {
  Harness h;
  h.store->put(1, model(1));
  h.store->put(2, model(2));
  h.presenter->delivered = {2};
  h.engine.initialize(ValueList{ValueMap{{"channelKey", "basic"}, {"playSound", false}}});
  EXPECT_EQ(h.store->ids(), (std::vector<int64_t>{2}));
  EXPECT_EQ(getBool(*h.engine.channel("basic"), "playSound").value_or(true), false);
}

TEST(SystemDismissEmitsDismissed) {
  Harness h;
  h.create(model(9));
  h.lifeCycle = LifeCycle::Background;
  h.engine.onDismissed(9);
  auto dismissed = h.last("notificationDismissed");
  EXPECT_TRUE(dismissed != nullptr);
  EXPECT_EQ(str(dismissed->content, "dismissedLifeCycle"), std::string("Background"));
  EXPECT_FALSE(h.store->get(9).has_value());
}

TEST(EventsMissedWhileClosedArriveTerminatedOnceListenersAreSet) {
  Harness h;
  // Created by a previous process, acted on while the app was closed.
  h.store->put(10, model(10, {}, ValueList{ValueMap{{"key", "READ"}, {"label", "Read"},
                                                    {"actionType", "SilentAction"}}}));
  h.store->put(11, model(11));
  bool delivered = false;
  std::vector<AwesomeNotifications::MissedEvent> missed(2);
  missed[0].activation = Activation{LaunchArgs::encode(10, "READ"), {}};
  missed[1].dismissedId = 11;
  h.engine.onMissedEvents(missed, [&] { delivered = true; });
  EXPECT_TRUE(h.events.empty());  // Dart has no listeners yet
  EXPECT_FALSE(delivered);
  // Dart initializes before it sets its listeners: the models stay.
  h.engine.initialize({});
  EXPECT_TRUE(h.store->get(10).has_value());
  EXPECT_TRUE(h.store->get(11).has_value());

  AwesomeMethodRouter router(h.engine);
  router.handle("setEventHandles", Value(ValueMap{}), [](const Value&) {});
  EXPECT_TRUE(delivered);
  auto action = h.last("defaultAction");
  EXPECT_TRUE(action != nullptr);
  EXPECT_EQ(str(action->content, "buttonKeyPressed"), std::string("READ"));
  EXPECT_EQ(str(action->content, "actionLifeCycle"), std::string("Terminated"));
  auto dismissed = h.last("notificationDismissed");
  EXPECT_TRUE(dismissed != nullptr);
  EXPECT_EQ(str(dismissed->content, "dismissedLifeCycle"), std::string("Terminated"));
  EXPECT_FALSE(h.store->get(10).has_value());
  EXPECT_FALSE(h.store->get(11).has_value());

  // Not the action that started the app.
  Value initial = ValueMap{};
  h.engine.getInitialAction(false, [&](const Value& v) { initial = v; });
  EXPECT_TRUE(initial.isNull());
}

TEST(ScheduleShownWhileClosedArrivesBeforeTheTapThatStartedTheApp) {
  LaunchHarness h;  // notification 8, scheduled, shown by the keeper while closed
  std::vector<AwesomeNotifications::MissedEvent> missed(1);
  missed[0].displayedId = 8;
  missed[0].displayedDate = "2026-12-06 19:00:00";
  h.engine.onMissedEvents(missed, [] {});
  h.engine.initialize({});
  EXPECT_TRUE(h.store->get(8).has_value());
  h.engine.onActivated({LaunchArgs::encode(8), {}});  // the tap that started it
  setListeners(h.engine);

  EXPECT_EQ(h.events.size(), size_t(2));
  if (h.events.size() != 2) return;
  EXPECT_EQ(h.events[0].name, std::string("notificationDisplayed"));
  EXPECT_EQ(str(h.events[0].content, "displayedLifeCycle"), std::string("Terminated"));
  EXPECT_EQ(str(h.events[0].content, "displayedDate"), std::string("2026-12-06 19:00:00"));
  EXPECT_EQ(h.events[1].name, std::string("defaultAction"));
  EXPECT_EQ(str(h.events[1].content, "displayedLifeCycle"), std::string("Terminated"));
  EXPECT_EQ(str(h.events[1].content, "displayedDate"), std::string("2026-12-06 19:00:00"));
  EXPECT_EQ(str(h.events[1].content, "actionLifeCycle"), std::string("Terminated"));
}

TEST(PushShownWhileClosedArrivesAsCreatedThenDisplayed) {
  Harness h;
  // Created and shown by the keeper while the app was closed (a push).
  h.store->put(12, NotificationBuilder::stampCreatedLifecycle(model(12), LifeCycle::Terminated));
  std::vector<AwesomeNotifications::MissedEvent> missed(1);
  missed[0].displayedId = 12;
  missed[0].displayedDate = "2026-12-06 19:00:00";
  missed[0].created = true;
  h.engine.onMissedEvents(missed, [] {});
  h.engine.initialize({});
  EXPECT_TRUE(h.store->get(12).has_value());
  setListeners(h.engine);

  EXPECT_EQ(h.events.size(), size_t(2));
  if (h.events.size() != 2) return;
  EXPECT_EQ(h.events[0].name, std::string("notificationCreated"));
  EXPECT_EQ(str(h.events[0].content, "createdLifeCycle"), std::string("Terminated"));
  EXPECT_EQ(h.events[1].name, std::string("notificationDisplayed"));
  EXPECT_EQ(str(h.events[1].content, "displayedLifeCycle"), std::string("Terminated"));
  EXPECT_EQ(str(h.events[1].content, "displayedDate"), std::string("2026-12-06 19:00:00"));
}

TEST(ChannelsAreSavedForTheProcessesThatShowWhileTheAppIsClosed) {
  auto directory = std::filesystem::temp_directory_path() /
                   ("awn_channels_" + std::to_string(DateUtils::now().time_since_epoch().count()));
  {
    Harness h;
    h.presenter->directory = directory;
    h.engine.initialize({Value(ValueMap{{"channelKey", "news"}, {"importance", "High"}})});
    EXPECT_EQ(str(*AwesomeNotifications::savedChannel(directory, "news"), "importance"),
              std::string("High"));
    EXPECT_TRUE(AwesomeNotifications::savedChannel(directory, "basic").has_value());
    h.engine.removeChannel("news");
    EXPECT_FALSE(AwesomeNotifications::savedChannel(directory, "news").has_value());
  }
  EXPECT_FALSE(AwesomeNotifications::savedChannel(directory / "none", "basic").has_value());
  std::error_code ec;
  std::filesystem::remove_all(directory, ec);
}

// MARK: - Router

namespace {
class EchoHandler : public AwesomeMethodHandler {
 public:
  bool handle(const std::string& method, const Value& arguments, MethodResult result) override {
    if (method != "echo") return false;
    result(arguments);
    return true;
  }
};
}  // namespace

TEST(RouterAnswersCoreMethods) {
  Harness h;
  AwesomeMethodRouter router(h.engine);
  Value answer;
  EXPECT_TRUE(router.handle("getUtcTimeZoneIdentifier", Value(), [&](const Value& v) { answer = v; }));
  EXPECT_EQ(answer.asString().value_or(""), std::string("GMT"));
  router.handle("getLocalTimeZoneIdentifier", Value(), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.asString().value_or(""), std::string("America/Sao_Paulo"));
  router.handle("createNewNotification", Value(model(1)), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.asBool().value_or(false), true);
  router.handle("cancelNotification", Value(1), [&](const Value& v) { answer = v; });
  EXPECT_TRUE(h.store->ids().empty());
}

TEST(RouterAnswersTheNotificationsTheOsShows) {
  Harness h;
  AwesomeMethodRouter router(h.engine);
  h.presenter->delivered = {7, 9};
  h.presenter->pending = {8};
  Value answer;
  router.handle("isNotificationActive", Value(7), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.asBool().value_or(false), true);
  router.handle("isNotificationActive", Value(8), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.asBool().value_or(true), false);
  router.handle("getAllActiveNotificationIds", Value(), [&](const Value& v) { answer = v; });
  EXPECT_TRUE(answer.isList());
  EXPECT_EQ(answer.list().size(), size_t(2));
  EXPECT_EQ(answer.list()[0].asInt().value_or(0), int64_t(7));
  EXPECT_EQ(answer.list()[1].asInt().value_or(0), int64_t(9));

  h.presenter->delivered.clear();
  router.handle("getAllActiveNotificationIds", Value(), [&](const Value& v) { answer = v; });
  EXPECT_TRUE(answer.isList() && answer.list().empty());

  std::string code, detail;
  router.handle(
      "isNotificationActive", Value(), [&](const Value& v) { answer = v; },
      [&](const std::string& c, const std::string&, const Value& d) {
        code = c;
        detail = d.asString().value_or("");
      });
  EXPECT_EQ(code, std::string("MISSING_ARGUMENTS"));
  EXPECT_EQ(detail, std::string("arguments.required"));
  answer = Value(true);
  router.handle("isNotificationActive", Value("x"), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.asBool().value_or(true), false);
}

TEST(RouterReportsMissingPermissions) {
  Harness h;
  AwesomeMethodRouter router(h.engine);
  Value answer;
  ValueMap args{{"permissions", ValueList{Value("Alert"), Value("Sound")}}};
  h.presenter->allowed = false;
  router.handle("requestNotifications", Value(args), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.list().size(), size_t(2));
  EXPECT_EQ(h.presenter->settingsOpened, 0);  // only with openSettingsWhenDenied
  ValueMap redirect = args;
  redirect["openSettingsWhenDenied"] = Value(true);
  router.handle("requestNotifications", Value(redirect), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.list().size(), size_t(2));
  EXPECT_EQ(h.presenter->settingsOpened, 1);
  h.presenter->allowed = true;
  router.handle("requestNotifications", Value(redirect), [&](const Value& v) { answer = v; });
  EXPECT_TRUE(answer.list().empty());
  EXPECT_EQ(h.presenter->settingsOpened, 1);
}

TEST(RouterReportsPermissionStatuses) {
  Harness h;
  AwesomeMethodRouter router(h.engine);
  Value answer;
  ValueMap args{{"permissions", ValueList{Value("Alert"), Value("Sound"), Value("CriticalAlert"),
                                         Value("FullScreenIntent")}}};
  h.presenter->allowed = true;
  router.handle("checkPermissions", Value(args), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.list().size(), size_t(3));
  router.handle("getPermissionStatuses", Value(args), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.map().at("Alert").asString().value_or(""), std::string("granted"));
  EXPECT_EQ(answer.map().at("CriticalAlert").asString().value_or(""), std::string("granted"));
  EXPECT_EQ(answer.map().at("FullScreenIntent").asString().value_or(""),
            std::string("notSupported"));
  h.presenter->allowed = false;
  router.handle("checkPermissions", Value(args), [&](const Value& v) { answer = v; });
  EXPECT_TRUE(answer.list().empty());
  router.handle("getPermissionStatuses", Value(args), [&](const Value& v) { answer = v; });
  EXPECT_EQ(answer.map().at("Sound").asString().value_or(""), std::string("denied"));
}

TEST(RouterFallsThroughToDecorators) {
  Harness h;
  AwesomeMethodRouter router(h.engine);
  EXPECT_FALSE(router.handle("echo", Value(1), [](const Value&) {}));
  AwesomeMethodHandlerRegistry::shared().registerHandler(std::make_shared<EchoHandler>());
  Value answer;
  EXPECT_TRUE(router.handle("echo", Value(5), [&](const Value& v) { answer = v; }));
  EXPECT_EQ(answer.asInt().value_or(0), int64_t(5));
  AwesomeMethodHandlerRegistry::shared().clearForTest();
}

TEST(RegistryOrdersDecoratorsByPriority) {
  NotificationBuilderRegistry::shared().clearForTest();
  std::vector<int> order;
  struct Tracing : NotificationBuilder {
    int tag;
    std::vector<int>* order;
    Tracing(std::shared_ptr<NotificationBuilder> inner, int tag, std::vector<int>* order)
        : NotificationBuilder(inner), tag(tag), order(order) {}
    std::optional<BuiltNotification> build(const ValueMap& m) override {
      order->push_back(tag);
      return next(m);
    }
  };
  auto& registry = NotificationBuilderRegistry::shared();
  registry.registerDecorator(1, [&](auto inner) { return std::make_shared<Tracing>(inner, 1, &order); });
  registry.registerDecorator(10, [&](auto inner) { return std::make_shared<Tracing>(inner, 10, &order); });
  registry.makeBuilder()->build(model(1));
  EXPECT_EQ(order, (std::vector<int>{10, 1}));
  registry.clearForTest();
}

int main() { return awn_test::runAll(); }

// MARK: - Decorator answers / failures

namespace {

/// Answers the create call itself, like 0.12 Android's scheduler (false).
class AnswerFalse : public NotificationBuilder {
 public:
  using NotificationBuilder::NotificationBuilder;
  std::optional<BuiltNotification> build(const ValueMap& m) override {
    auto built = next(m);
    if (built) built->answer = false;
    return built;
  }
};

class RejectEverything : public NotificationBuilder {
 public:
  using NotificationBuilder::NotificationBuilder;
  std::optional<BuiltNotification> build(const ValueMap&) override {
    throw AwesomeNotificationsException("INVALID_ARGUMENTS", "Nope", "arguments.invalid.test");
  }
};

}  // namespace

TEST(DecoratorAnswerIsWhatTheCallReturns) {
  Harness h;
  NotificationBuilderRegistry::shared().registerDecorator(
      1, [](auto inner) { return std::make_shared<AnswerFalse>(inner); });
  EXPECT_FALSE(h.create(model(30)));
  // Still presented and reported as created.
  EXPECT_EQ(h.presenter->presented.size(), static_cast<size_t>(1));
  EXPECT_TRUE(h.last(defs::EVENT_NOTIFICATION_CREATED) != nullptr);
}

TEST(DecoratorFailureReachesTheErrorCallback) {
  Harness h;
  NotificationBuilderRegistry::shared().registerDecorator(
      1, [](auto inner) { return std::make_shared<RejectEverything>(inner); });
  std::string code, message, details;
  bool answered = false;
  AwesomeMethodRouter router(h.engine);
  router.handle(
      "createNewNotification", Value(model(31)), [&](const Value&) { answered = true; },
      [&](const std::string& c, const std::string& m, const Value& d) {
        code = c;
        message = m;
        details = d.asString().value_or("");
      });
  EXPECT_FALSE(answered);
  EXPECT_EQ(code, std::string("INVALID_ARGUMENTS"));
  EXPECT_EQ(message, std::string("Nope"));
  EXPECT_EQ(details, std::string("arguments.invalid.test"));
  EXPECT_TRUE(h.presenter->presented.empty());

  // Without an error callback the rejection answers created = false.
  EXPECT_FALSE(h.create(model(32)));
}

namespace {
/// A decorator that delivers every notification itself (like a media session).
class DeliverItself : public NotificationBuilder {
 public:
  DeliverItself(std::shared_ptr<NotificationBuilder> inner, std::vector<int64_t>* delivered)
      : NotificationBuilder(std::move(inner)), delivered_(delivered) {}
  std::optional<BuiltNotification> build(const ValueMap& m) override {
    auto built = next(m);
    auto* delivered = delivered_;
    if (built) built->deliver = [delivered](const BuiltNotification& b, auto done) {
      delivered->push_back(b.id);
      done(true);
    };
    return built;
  }

 private:
  std::vector<int64_t>* delivered_;
};
}  // namespace

TEST(DecoratorDeliveryReplacesThePresenter) {
  Harness h;
  std::vector<int64_t> delivered;
  NotificationBuilderRegistry::shared().registerDecorator(
      1, [&](auto inner) { return std::make_shared<DeliverItself>(inner, &delivered); });
  EXPECT_TRUE(h.create(model(41)));
  EXPECT_EQ(delivered, std::vector<int64_t>{41});
  EXPECT_TRUE(h.presenter->presented.empty());
  EXPECT_TRUE(h.store->get(41).has_value());
  EXPECT_TRUE(h.last("notificationCreated") != nullptr);
  EXPECT_TRUE(h.last("notificationDisplayed") != nullptr);
}

TEST(DispatchActionEmitsTheActionAndKeepsTheModel) {
  Harness h;
  EXPECT_TRUE(h.create(model(42, {{"payload", ValueMap{{"k", "v"}}}})));
  auto stored = h.store->get(42);
  EXPECT_TRUE(stored.has_value());
  ValueMap button{{"key", "awn.media.seekTo"}, {"actionType", "SilentAction"},
                  {"autoDismissible", false}};
  h.engine.dispatchAction(*stored, "awn.media.seekTo", std::string("12000"), button);
  auto action = h.last("defaultAction");
  EXPECT_TRUE(action != nullptr);
  EXPECT_EQ(str(action->content, "buttonKeyPressed"), std::string("awn.media.seekTo"));
  EXPECT_EQ(str(action->content, "buttonKeyInput"), std::string("12000"));
  EXPECT_EQ(str(action->content, "actionType"), std::string("SilentAction"));
  EXPECT_EQ(str(action->content, "actionLifeCycle"), std::string("Foreground"));
  EXPECT_EQ(str(getMap(action->content, "payload"), "k"), std::string("v"));
  EXPECT_EQ(h.presenter->delivered, std::vector<int64_t>{42});
  EXPECT_TRUE(h.store->get(42).has_value());

  h.engine.dispatchAction(*stored, "awn.media.pause", std::nullopt, button);
  EXPECT_FALSE(has(h.last("defaultAction")->content, "buttonKeyInput"));
}

TEST(RemovalObserversSeeEveryDismissAndCancel) {
  Harness h;
  std::vector<std::vector<int64_t>> removed;
  int token = h.engine.addRemovalObserver(
      [&](const std::vector<int64_t>& ids) { removed.push_back(ids); });
  h.create(model(1, {{"channelKey", "a"}, {"groupKey", "g"}}));
  h.create(model(2, {{"channelKey", "b"}, {"groupKey", "g"}}));
  h.create(model(3, {{"channelKey", "a"}}));

  h.engine.dismiss(1);
  h.engine.cancel(2);
  h.engine.dismissByChannelKey("a");  // 3 (1 is gone)
  EXPECT_EQ(removed, (std::vector<std::vector<int64_t>>{{1}, {2}, {3}}));
  h.engine.cancelByChannelKey("nothing");  // no ids: not notified
  EXPECT_EQ(removed.size(), size_t(3));

  h.create(model(4, {{"groupKey", "g"}}));
  h.engine.cancelByGroupKey("g");
  h.create(model(5, {{"groupKey", "g"}}));
  h.engine.dismissByGroupKey("g");
  EXPECT_EQ(removed[3], std::vector<int64_t>{4});
  EXPECT_EQ(removed[4], std::vector<int64_t>{5});

  h.create(model(6));
  h.create(model(7));
  h.engine.dismissAll();
  EXPECT_EQ(removed[5], (std::vector<int64_t>{6, 7}));
  h.create(model(8));
  h.engine.cancelAll();
  EXPECT_EQ(removed[6], std::vector<int64_t>{8});
  h.engine.cancelAll();  // nothing left
  EXPECT_EQ(removed.size(), size_t(7));

  h.engine.removeRemovalObserver(token);
  h.create(model(9));
  h.engine.cancel(9);
  EXPECT_EQ(removed.size(), size_t(7));
}

TEST(RemovalObserverMayCancelMore) {
  Harness h;
  std::vector<int64_t> removed;
  h.engine.addRemovalObserver([&](const std::vector<int64_t>& ids) {
    removed.insert(removed.end(), ids.begin(), ids.end());
    if (ids == std::vector<int64_t>{1}) h.engine.cancel(2);
  });
  h.create(model(1));
  h.create(model(2));
  h.engine.cancel(1);
  EXPECT_EQ(removed, (std::vector<int64_t>{1, 2}));
  EXPECT_TRUE(h.store->ids().empty());
}

// MARK: - 0.12.1 core calls

namespace {
Value ask(Harness& h, const char* method, const Value& arguments = Value(),
          std::string* detail = nullptr) {
  AwesomeMethodRouter router(h.engine);
  Value answer;
  EXPECT_TRUE(router.handle(
      method, arguments, [&](const Value& v) { answer = v; },
      [&](const std::string&, const std::string&, const Value& d) {
        if (detail) *detail = d.asString().value_or("");
      }));
  return answer;
}
int64_t badgeOf(Harness& h) { return ask(h, "getBadgeCount").asInt().value_or(-1); }
}  // namespace

TEST(BadgeIsReadSetAddedSubtractedAndReset) {
  Harness h;
  EXPECT_EQ(badgeOf(h), int64_t(0));
  ask(h, "setBadgeCount", Value(5));
  EXPECT_EQ(badgeOf(h), int64_t(5));
  EXPECT_EQ(ask(h, "incBadgeCount").asInt().value_or(0), int64_t(6));
  EXPECT_EQ(ask(h, "decBadgeCount").asInt().value_or(0), int64_t(5));
  ask(h, "resetBadge");
  EXPECT_EQ(ask(h, "decBadgeCount").asInt().value_or(-1), int64_t(0));
  std::string detail;
  ask(h, "setBadgeCount", Value(-1), &detail);
  EXPECT_EQ(detail, std::string("arguments.invalid.badge.value"));
}

TEST(NotificationsMoveTheBadge) {
  Harness h;
  h.engine.setChannel({{"channelKey", "basic"}, {"channelShowBadge", true}});
  h.create(model(1));
  h.create(model(2));
  EXPECT_EQ(badgeOf(h), int64_t(2));
  h.create(model(3, {{"badge", 7}}));
  EXPECT_EQ(badgeOf(h), int64_t(7));
}

TEST(RemoveChannelAnswersWhetherItExisted) {
  Harness h;
  h.engine.setChannel({{"channelKey", "gone"}});
  EXPECT_TRUE(ask(h, "removeNotificationChannel", Value("gone")).asBool().value_or(false));
  EXPECT_FALSE(h.engine.channel("gone").has_value());
  EXPECT_TRUE(ask(h, "removeNotificationChannel", Value("gone")).asBool().value_or(false));
  std::string detail;
  ask(h, "removeNotificationChannel", Value(), &detail);
  EXPECT_EQ(detail, std::string("arguments.invalid.channel.key"));
}

TEST(AppLifeCycleIsAnswered) {
  Harness h;
  EXPECT_EQ(ask(h, "getAppLifeCycle").asString().value_or(""), std::string("Foreground"));
  h.lifeCycle = LifeCycle::Background;
  EXPECT_EQ(ask(h, "getAppLifeCycle").asString().value_or(""), std::string("Background"));
}

TEST(RationaleIsForTheMissingPermissions) {
  Harness h;
  ValueMap args{{"permissions", ValueList{Value("Alert"), Value("Light")}}};
  EXPECT_TRUE(ask(h, "shouldShowRationale", Value(args)).list().empty());
  h.presenter->allowed = false;
  EXPECT_EQ(ask(h, "shouldShowRationale", Value(args)).list().size(), size_t(2));
}

TEST(PermissionsFollowTheChannelAsOn0121Android) {
  Harness h;
  ValueList all{Value("Alert"), Value("Sound"), Value("Vibration"), Value("Light"),
                Value("Badge"), Value("CriticalAlert")};
  auto granted = [&](const char* channelKey) {
    std::string names;
    ValueMap args{{"channelKey", channelKey}, {"permissions", all}};
    Value answer = ask(h, "checkPermissions", Value(args));
    for (const auto& p : answer.list())
      names += (names.empty() ? "" : " ") + p.asString().value_or("");
    return names;
  };
  // A channel without settings: Default importance, sound, vibration and
  // lights on, no badge, no critical alerts.
  EXPECT_EQ(granted("basic"), std::string("Sound Vibration Light"));
  h.engine.setChannel({{"channelKey", "loud"}, {"importance", "High"}, {"channelShowBadge", true},
                       {"criticalAlerts", true}});
  EXPECT_EQ(granted("loud"), std::string("Alert Sound Vibration Light Badge CriticalAlert"));
  h.engine.setChannel({{"channelKey", "quiet"}, {"importance", "Low"}, {"enableLights", false},
                       {"playSound", false}});
  EXPECT_EQ(granted("quiet"), std::string());
  h.engine.setChannel({{"channelKey", "off"}, {"importance", "None"}});
  EXPECT_EQ(granted("off"), std::string());

  ValueMap args{{"channelKey", "basic"}, {"permissions", all}};
  auto statuses = ask(h, "getPermissionStatuses", Value(args)).map();
  EXPECT_EQ(statuses.at("Alert").asString().value_or(""), std::string("denied"));
  EXPECT_EQ(statuses.at("Light").asString().value_or(""), std::string("granted"));
  EXPECT_EQ(ask(h, "shouldShowRationale", Value(args)).list().size(), size_t(3));
  // Without a channel, every one is granted while notifications are allowed.
  ValueMap anyChannel{{"permissions", all}};
  EXPECT_EQ(ask(h, "checkPermissions", Value(anyChannel)).list().size(), all.size());
}

TEST(SettingsPagesAndDrawablesAnswer) {
  Harness h;
  for (auto page : {"showNotificationPage", "showAlarmPage", "showGlobalDndPage"})
    EXPECT_TRUE(ask(h, page).isList());
  // 0.12.1 Android: a resource it can't find is an error.
  std::string detail;
  EXPECT_TRUE(ask(h, "getDrawableData", Value("resource://drawable/x"), &detail).isNull());
  EXPECT_EQ(detail, std::string("arguments.invalid.bitmap.reference"));
  ask(h, "getDrawableData", Value(), &detail);
  EXPECT_EQ(detail, std::string("arguments.invalid.bitmapReference"));
}

TEST(PermissionQueriesOnAnUnknownChannelFail) {
  Harness h;
  for (auto method : {"checkPermissions", "getPermissionStatuses", "shouldShowRationale"}) {
    std::string detail;
    ValueMap unknown{{"channelKey", "none"}, {"permissions", ValueList{Value("Alert")}}};
    EXPECT_TRUE(ask(h, method, Value(unknown), &detail).isNull());
    EXPECT_EQ(detail, std::string("arguments.invalid.channel.key"));
    detail.clear();
    ValueMap known{{"channelKey", "basic"}, {"permissions", ValueList{Value("Alert")}}};
    EXPECT_FALSE(ask(h, method, Value(known), &detail).isNull());
    EXPECT_TRUE(detail.empty());
  }
}

TEST(DisplayOnForegroundFalseIsNotShownButEmitsItsEvents) {
  Harness h;
  EXPECT_TRUE(h.create(model(1, {{"displayOnForeground", false}})));
  EXPECT_TRUE(h.presenter->presented.empty());
  EXPECT_TRUE(h.last("notificationCreated") != nullptr);
  EXPECT_TRUE(h.last("notificationDisplayed") != nullptr);
  h.lifeCycle = LifeCycle::Background;
  EXPECT_TRUE(h.create(model(2, {{"displayOnForeground", false}})));
  EXPECT_EQ(h.presenter->presented.size(), size_t(1));
  EXPECT_TRUE(h.create(model(3, {{"displayOnBackground", false}})));
  EXPECT_EQ(h.presenter->presented.size(), size_t(1));
  ValueMap none{{"displayOnForeground", false}, {"displayOnBackground", false}};
  EXPECT_FALSE(h.engine.shouldDisplay(none));
  // Terminated: always shown.
  h.lifeCycle = LifeCycle::Terminated;
  EXPECT_TRUE(h.engine.shouldDisplay(none));
}

TEST(CreateIsRejectedAsIn0121) {
  Harness h;
  auto detail = [&](const ValueMap& m) {
    std::string result;
    h.engine.createNotification(
        m, [](bool) {}, [&](const AwesomeNotificationsException& e) { result = e.details(); });
    return result;
  };
  auto with = [](ValueMap content, ValueList buttons = {}) {
    ValueMap m{{"content", content}};
    if (!buttons.empty()) m["actionButtons"] = buttons;
    return m;
  };
  EXPECT_EQ(detail(ValueMap()), std::string("arguments.required.notificationModel.data"));
  ValueMap noId;
  noId["channelKey"] = Value("basic");
  EXPECT_EQ(detail(with(noId)),
            std::string("arguments.required.notificationContent.id"));
  EXPECT_EQ(detail(with({{"id", 1}, {"channelKey", "none"}})),
            std::string("arguments.invalid.notificationContent.none"));
  ValueMap content{{"id", 1}, {"channelKey", "basic"}};
  EXPECT_EQ(detail(with(content, {Value(ValueMap{{"label", "L"}})})),
            std::string("arguments.invalid.button.actionKey"));
  EXPECT_EQ(detail(with(content, {Value(ValueMap{{"key", "K"}})})),
            std::string("arguments.invalid.button.label"));
  h.engine.setChannel({{"channelKey", "off"}, {"importance", "None"}});
  EXPECT_EQ(detail(with({{"id", 1}, {"channelKey", "off"}})),
            std::string("insufficientPermissions.channel.disabled.off"));
  // A schedule on a disabled channel is left to the scheduler's own error.
  ValueMap scheduled = with({{"id", 1}, {"channelKey", "off"}});
  scheduled["schedule"] = ValueMap{{"interval", 60}};
  EXPECT_EQ(detail(scheduled), std::string());
  h.presenter->allowed = false;
  EXPECT_EQ(detail(model(1)), std::string("insufficientPermissions.global"));
}

TEST(WithoutTitleAndBodyIsCreatedButNotShown) {
  Harness h;
  ValueMap empty{{"content", ValueMap{{"id", 1}, {"channelKey", "basic"}}}};
  EXPECT_TRUE(h.create(empty));
  EXPECT_TRUE(h.presenter->presented.empty());
  EXPECT_TRUE(h.last("notificationCreated") != nullptr);
  EXPECT_TRUE(h.last("notificationDisplayed") == nullptr);
  // A body alone is enough.
  EXPECT_TRUE(h.create(model(2, {{"title", ""}, {"body", "B"}})));
  EXPECT_EQ(h.presenter->presented.size(), size_t(1));
}

TEST(MessagesAndMediaJoinTheFirstOfTheirGroupOnScreen) {
  Harness h;
  auto shownId = [&] { return h.presenter->presented.back().id; };
  ValueMap message{{"notificationLayout", "Messaging"}, {"groupKey", "chat"}};
  h.create(model(1, message));
  h.create(model(2, message));
  EXPECT_EQ(shownId(), int64_t(1));
  auto displayed = h.last("notificationDisplayed");
  EXPECT_EQ(getInt(displayed->content, "id").value_or(0), int64_t(1));
  // MessagingGroup joins the same group; a message without a title doesn't.
  h.create(model(3, {{"notificationLayout", "MessagingGroup"}, {"groupKey", "chat"}}));
  EXPECT_EQ(shownId(), int64_t(1));
  h.create(model(4, {{"notificationLayout", "Messaging"}, {"groupKey", "chat"}, {"title", ""},
                     {"body", "B"}}));
  EXPECT_EQ(shownId(), int64_t(4));
  // Other layouts keep their id, but count as the group's first.
  h.presenter->delivered.clear();
  h.create(model(5, {{"groupKey", "player"}}));
  h.create(model(6, {{"notificationLayout", "MediaPlayer"}, {"groupKey", "player"}}));
  EXPECT_EQ(shownId(), int64_t(5));
  // Without a groupKey, or once the group left the screen, each keeps its id.
  h.create(model(7, {{"notificationLayout", "Messaging"}}));
  EXPECT_EQ(shownId(), int64_t(7));
  h.presenter->delivered.clear();
  h.create(model(8, message));
  EXPECT_EQ(shownId(), int64_t(8));
  // A conversation rendered by awesome_notifications_chat is left to it.
  ValueMap withConversation = model(9, message);
  withConversation["conversation"] = ValueMap{{"key", "c"}};
  h.create(withConversation);
  EXPECT_EQ(shownId(), int64_t(9));
}

TEST(MessagesOfAGroupAreStackedOnItsNotification) {
  Harness h;
  auto shownMessages = [&] {
    std::vector<std::string> out;
    ValueMap content = getMap(h.presenter->presented.back().model, "content");
    for (const auto& m : getList(content, "messages"))
      out.push_back(str(m.map(), "title") + ":" + str(m.map(), "message"));
    return out;
  };
  using Lines = std::vector<std::string>;
  h.create(model(1, {{"notificationLayout", "Messaging"}, {"groupKey", "chat"}, {"title", "Ann"},
                     {"body", "hi"}}));
  EXPECT_EQ(shownMessages(), (Lines{"Ann:hi"}));
  h.create(model(2, {{"notificationLayout", "Messaging"}, {"groupKey", "chat"}, {"title", "Bob"},
                     {"body", "yo"}}));
  EXPECT_EQ(shownMessages(), (Lines{"Ann:hi", "Bob:yo"}));
  // A MessagingGroup of the same group keeps its own messages.
  h.create(model(3, {{"notificationLayout", "MessagingGroup"}, {"groupKey", "chat"},
                     {"title", "Cy"}, {"body", "hey"}}));
  EXPECT_EQ(shownMessages(), (Lines{"Cy:hey"}));
  // Once the group left the screen, its messages start over.
  h.presenter->delivered.clear();
  h.create(model(4, {{"notificationLayout", "Messaging"}, {"groupKey", "chat"}, {"title", "Di"},
                     {"body", "new"}}));
  EXPECT_EQ(shownMessages(), (Lines{"Di:new"}));
  // Without a groupKey, only the message itself.
  h.create(model(5, {{"notificationLayout", "Messaging"}, {"title", "Ed"}, {"body", "solo"}}));
  EXPECT_EQ(shownMessages(), (Lines{"Ed:solo"}));
  // Other layouts carry no messages.
  h.create(model(6, {{"groupKey", "chat"}, {"body", "plain"}}));
  EXPECT_TRUE(getList(getMap(h.presenter->presented.back().model, "content"), "messages").empty());
}
