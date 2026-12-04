#include <algorithm>

#include "awn/exception.h"
#include "awn/method_router.h"
#include "awn_chat/chat.h"
#include "awn_test.h"

using namespace awn;
using namespace awn_chat;

namespace {

class FakePresenter : public NotificationPresenter {
 public:
  std::vector<BuiltNotification> presented;
  std::vector<int64_t> delivered;
  std::vector<int64_t> removed;

  void present(const BuiltNotification& built, std::function<void(bool)> done) override {
    presented.push_back(built);
    delivered.erase(std::remove(delivered.begin(), delivered.end(), built.id), delivered.end());
    delivered.push_back(built.id);
    done(true);
  }
  void removeDelivered(const std::vector<int64_t>& ids) override {
    for (auto id : ids) {
      removed.push_back(id);
      delivered.erase(std::remove(delivered.begin(), delivered.end(), id), delivered.end());
    }
  }
  void removeAllDelivered() override { delivered.clear(); }
  void removePending(const std::vector<int64_t>&) override {}
  void removeAllPending() override {}
  std::vector<int64_t> deliveredIds() override { return delivered; }
  std::vector<int64_t> pendingIds() override { return {}; }
  bool isAllowed() override { return true; }
  void requestPermission(std::function<void(bool)> done) override { done(true); }
  std::string localTimeZone() override { return "UTC"; }
  int64_t utcOffset(const std::string&, TimePoint) override { return 0; }
  std::string systemLanguage() override { return "en"; }
  std::filesystem::path dataDirectory() override { return {}; }
};

class InlineDispatcher : public Dispatcher {
 public:
  void post(std::function<void()> work) override { work(); }
};

ValueMap person(const char* key, const char* name, const char* avatar = nullptr) {
  ValueMap map{{"key", key}, {"name", name}};
  if (avatar) map["avatar"] = avatar;
  return map;
}

const ValueMap kMe = person("me", "Rafael");
const ValueMap kAna = person("ana", "Ana", "https://x/ana.png");
const ValueMap kBob = person("bob", "Bob");

ValueMap message(const ValueMap& sender, const char* text) {
  return ValueMap{{"sender", sender}, {"text", text}};
}

ValueMap conversation(const char* id, const ValueMap& msg, ValueList participants = {},
                      const char* title = nullptr) {
  ValueMap block{{"id", id}, {"me", kMe}, {"message", msg},
                 {"participants", std::move(participants)}, {"history", "append"},
                 {"shortcut", true}};
  if (title) block["title"] = title;
  return block;
}

ValueMap model(int64_t id, const char* layout, const Value& block, ValueMap extra = {}) {
  ValueMap content{{"id", id}, {"channelKey", "chat"}, {"notificationLayout", layout}};
  for (auto& entry : extra) content[entry.first] = entry.second;
  ValueMap map{{"content", content}};
  if (!block.isNull()) map["conversation"] = block;
  return map;
}

std::string str(const ValueMap& map, const char* key) { return getString(map, key).value_or(""); }

struct Harness {
  std::shared_ptr<FakePresenter> presenter = std::make_shared<FakePresenter>();
  AwesomeNotifications engine;
  AwesomeMethodRouter router{engine};
  bool canReply = true;

  Harness() {
    NotificationBuilderRegistry::shared().clearForTest();
    AwesomeMethodHandlerRegistry::shared().clearForTest();
    engine.configure(presenter, std::make_shared<InlineDispatcher>(),
                     std::make_shared<NotificationStore>(), false);
    engine.setChannel(ValueMap{{"channelKey", "chat"}, {"importance", "High"}});
    RegisterChat(engine, [this] { return canReply; });
  }
  ~Harness() {
    NotificationBuilderRegistry::shared().clearForTest();
    AwesomeMethodHandlerRegistry::shared().clearForTest();
  }

  Value call(const std::string& method, Value arguments = Value()) {
    Value answer;
    router.handle(method, arguments, [&](const Value& v) { answer = v; });
    return answer;
  }

  /// The create call's error code ("" when it was created).
  std::string create(const ValueMap& map) {
    std::string code;
    engine.createNotification(
        map, [](bool) {}, [&](const AwesomeNotificationsException& e) { code = e.code() + "|" + e.what() + "|" + e.details(); });
    return code;
  }

  ValueMap shown() { return NotificationBuilder::content(presenter->presented.back().model); }
};

}  // namespace

// MARK: - Validation (the rules and messages of the Android decorator)

TEST(MessagingLayoutsRequireAConversation) {
  Harness h;
  EXPECT_EQ(h.create(model(1, "Messaging", Value())),
            std::string("INVALID_ARGUMENTS|The Messaging layout requires a NotificationConversation|"
                        "arguments.invalid.notificationConversation"));
  EXPECT_EQ(h.create(model(1, "MessagingGroup", Value())).substr(0, 17), std::string("INVALID_ARGUMENTS"));
  EXPECT_TRUE(h.presenter->presented.empty());
}

TEST(AConversationRequiresAMessagingLayout) {
  Harness h;
  EXPECT_EQ(h.create(model(1, "Default", Value(conversation("c", message(kAna, "Hi"))))),
            std::string("INVALID_ARGUMENTS|A NotificationConversation requires the Messaging or "
                        "MessagingGroup layout|arguments.invalid.notificationConversation.layout"));
}

TEST(OtherNotificationsAreUntouched) {
  Harness h;
  EXPECT_EQ(h.create(model(1, "Default", Value(), ValueMap{{"title", "T"}})), std::string(""));
  ValueMap shown = h.shown();
  EXPECT_EQ(str(shown, "title"), std::string("T"));
  EXPECT_FALSE(has(shown, "payload"));
}

TEST(InvalidConversationsAreRejected) {
  Harness h;
  auto reason = [&](const char* layout, ValueMap block) {
    std::string code = h.create(model(1, layout, Value(block)));
    auto first = code.find('|');
    auto last = code.rfind('|');
    return first == std::string::npos ? code : code.substr(first + 1, last - first - 1);
  };
  ValueMap ok = conversation("c", message(kAna, "Hi"));
  ValueMap noId = ok;
  noId["id"] = " ";
  EXPECT_EQ(reason("Messaging", noId), std::string("The conversation needs a non-empty id"));
  ValueMap noMe = ok;
  noMe["me"] = person("me", "");
  EXPECT_EQ(reason("Messaging", noMe),
            std::string("The conversation needs a person (key and name) as me"));
  ValueMap noText = ok;
  noText["message"] = message(kAna, "  ");
  EXPECT_EQ(reason("Messaging", noText),
            std::string("The conversation needs a message with a sender (key and name) and a text"));
  ValueMap badParticipant = ok;
  badParticipant["participants"] = ValueList{person("", "X")};
  EXPECT_EQ(reason("Messaging", badParticipant), std::string("Every participant needs a key and a name"));
  ValueMap repeated = ok;
  repeated["participants"] = ValueList{kAna, person("me", "Again")};
  EXPECT_EQ(reason("Messaging", repeated),
            std::string("The person key \"me\" is repeated in the conversation"));
  ValueMap noTitle = conversation("g", message(kAna, "Hi"), ValueList{kAna});
  EXPECT_EQ(reason("MessagingGroup", noTitle), std::string("A MessagingGroup conversation needs a title"));
  ValueMap noParticipants = conversation("g", message(kAna, "Hi"), {}, "Family");
  EXPECT_EQ(reason("MessagingGroup", noParticipants),
            std::string("A MessagingGroup conversation needs its participants"));
  EXPECT_EQ(reason("Messaging", ValueMap{}), std::string("The conversation needs a non-empty id"));
  EXPECT_EQ(h.create(model(1, "Messaging", Value("not a map"))),
            std::string("INVALID_ARGUMENTS|The conversation is not a map|arguments.invalid.notificationConversation"));
}

// MARK: - The notification

TEST(OneToOneShowsTheSenderTheTextAndTheAvatar) {
  Harness h;
  EXPECT_EQ(h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "On my way"))))),
            std::string(""));
  ValueMap shown = h.shown();
  EXPECT_EQ(str(shown, "title"), std::string("Ana"));
  EXPECT_EQ(str(shown, "body"), std::string("On my way"));
  EXPECT_EQ(str(shown, "largeIcon"), std::string("https://x/ana.png"));
  EXPECT_TRUE(getBool(shown, "roundedLargeIcon").value_or(false));
  EXPECT_EQ(str(getMap(shown, "payload"), "conversationId"), std::string("ana"));
}

TEST(TheAppsOwnTextsAndIconWin) {
  Harness h;
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Hi"))),
                 ValueMap{{"title", "T"}, {"body", "B"}, {"largeIcon", "asset://mine.png"},
                          {"payload", ValueMap{{"conversationId", "mine"}, {"k", "v"}}}}));
  ValueMap shown = h.shown();
  EXPECT_EQ(str(shown, "title"), std::string("T"));
  EXPECT_EQ(str(shown, "body"), std::string("B"));
  EXPECT_EQ(str(shown, "largeIcon"), std::string("asset://mine.png"));
  EXPECT_FALSE(has(shown, "roundedLargeIcon"));
  EXPECT_EQ(str(getMap(shown, "payload"), "conversationId"), std::string("mine"));
  EXPECT_EQ(str(getMap(shown, "payload"), "k"), std::string("v"));
}

TEST(MyOwnMessageShowsTheOtherPerson) {
  Harness h;
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Hi")))));
  h.create(model(7, "Messaging", Value(conversation("ana", message(kMe, "Hello!")))));
  ValueMap shown = h.shown();
  EXPECT_EQ(str(shown, "title"), std::string("Ana"));  // the other person, not me
  EXPECT_EQ(str(shown, "body"), std::string("Ana: Hi\nRafael: Hello!"));
  EXPECT_EQ(str(shown, "largeIcon"), std::string("https://x/ana.png"));
  // Without history: a participant, or me when there is no one else.
  h.create(model(8, "Messaging", Value(conversation("bob", message(kMe, "Yo"), ValueList{kBob}))));
  EXPECT_EQ(str(h.shown(), "title"), std::string("Bob"));
  h.create(model(9, "Messaging", Value(conversation("notes", message(kMe, "Note")))));
  EXPECT_EQ(str(h.shown(), "title"), std::string("Rafael"));
  EXPECT_FALSE(has(h.shown(), "largeIcon"));
}

TEST(GroupPictureIsTheSendersOrTheGroupsWhenIWrote) {
  Harness h;
  ValueList people{kAna, kBob};
  ValueMap fromAna = conversation("family", message(kAna, "Hi"), people, "Family");
  fromAna["image"] = "asset://family.png";
  h.create(model(9, "MessagingGroup", Value(fromAna)));
  EXPECT_EQ(str(h.shown(), "largeIcon"), std::string("https://x/ana.png"));
  ValueMap fromMe = fromAna;
  fromMe["message"] = message(kMe, "Coming");
  h.create(model(9, "MessagingGroup", Value(fromMe)));
  EXPECT_EQ(str(h.shown(), "largeIcon"), std::string("asset://family.png"));
  h.create(model(9, "MessagingGroup", Value(conversation("family", message(kBob, "Ok"), people, "Family"))));
  EXPECT_FALSE(has(h.shown(), "largeIcon"));  // Bob has no avatar
}

TEST(GroupShowsItsNameAndEverySender) {
  Harness h;
  ValueList people{kAna, kBob};
  h.create(model(9, "MessagingGroup", Value(conversation("family", message(kAna, "Hi"), people, "Family"))));
  EXPECT_EQ(str(h.shown(), "title"), std::string("Family"));
  EXPECT_EQ(str(h.shown(), "body"), std::string("Ana: Hi"));
  h.create(model(9, "MessagingGroup", Value(conversation("family", message(kBob, "Hey"), people, "Family"))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("Ana: Hi\nBob: Hey"));
}

TEST(HistoryFollowsTheSameNotification) {
  Harness h;
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "1")))));
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "2")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("1\n2"));
  // Another notification id starts again, as Android reads it from the one on screen.
  h.create(model(8, "Messaging", Value(conversation("ana", message(kAna, "3")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("3"));
  // Replace shows the message alone.
  ValueMap replace = conversation("ana", message(kAna, "4"));
  replace["history"] = "replace";
  h.create(model(8, "Messaging", Value(replace)));
  EXPECT_EQ(str(h.shown(), "body"), std::string("4"));
}

TEST(HistoryKeepsTheLast25Messages) {
  Harness h;
  for (int i = 1; i <= 30; ++i) {
    std::string text = std::to_string(i);
    h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, text.c_str())))));
  }
  std::string body = str(h.shown(), "body");
  EXPECT_EQ(std::count(body.begin(), body.end(), '\n'), 24);
  EXPECT_EQ(body.substr(0, 3), std::string("6\n7"));
}

TEST(AFailedCreationKeepsNoHistory) {
  Harness h;
  h.engine.setChannel(ValueMap{{"channelKey", "off"}, {"importance", "None"}});
  ValueMap first = model(7, "Messaging", Value(conversation("ana", message(kAna, "lost"))));
  first["content"].mutableMap()["channelKey"] = "nope";
  EXPECT_FALSE(h.create(first).empty());
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "kept")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("kept"));
}

// MARK: - The user and the app

TEST(AReplyShowsWithTheNextMessage) {
  Harness h;
  EXPECT_EQ(h.call("chatAddReply", Value(ValueMap{{"id", "ana"}, {"message", message(kMe, "Ok")}})).asBool().value_or(true),
            false);  // unknown conversation
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Hi")))));
  EXPECT_EQ(h.call("chatAddReply", Value(ValueMap{{"id", "ana"}, {"message", message(kMe, "Ok")}})).asBool().value_or(false),
            true);
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Great")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("Ana: Hi\nRafael: Ok\nAna: Great"));
}

TEST(AnInvalidReplyFails) {
  Harness h;
  std::string code;
  AwesomeMethodHandlerRegistry::shared().handle(
      "chatAddReply", Value(ValueMap{{"id", "ana"}}), [](const Value&) {},
      [&](const std::string& c, const std::string&, const Value& details) {
        code = c + "|" + details.asString().value_or("");
      });
  EXPECT_EQ(code, std::string("INVALID_ARGUMENTS|arguments.invalid.addReply"));
}

TEST(MarkAsReadDismissesAndForgets) {
  Harness h;
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Hi")))));
  h.create(model(9, "Messaging", Value(conversation("bob", message(kBob, "Yo")))));
  EXPECT_TRUE(h.call("chatListActiveConversations").list().size() == 2);
  EXPECT_EQ(h.call("chatMarkAsRead", Value("ana")).asBool().value_or(false), true);
  EXPECT_TRUE(std::find(h.presenter->removed.begin(), h.presenter->removed.end(), 7) !=
              h.presenter->removed.end());
  ValueList active = h.call("chatListActiveConversations").list();
  EXPECT_TRUE(active.size() == 1 && active[0].asString().value_or("") == "bob");
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Again")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("Again"));
  EXPECT_EQ(h.call("chatRemoveConversation", Value("bob")).asBool().value_or(false), true);
  EXPECT_EQ(h.call("chatMarkAsRead", Value("unknown")).asBool().value_or(false), true);
}

TEST(TheAppRemovingTheNotificationForgetsIt) {
  Harness h;
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Hi")))));
  h.engine.cancel(7);
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "New")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("New"));
  h.engine.dismissAll();
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "Newer")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("Newer"));
}

TEST(DismissedOrOpenedByTheUserForgetsItAButtonDoesNot) {
  Harness h;
  auto emit = [](const char* event, ValueMap content) {
    AwesomeEventsReceiver::shared().notify(event, content);
  };
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "1")))));
  emit(defs::EVENT_DEFAULT_ACTION, ValueMap{{"id", 7}, {"buttonKeyPressed", "REPLY"}});
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "2")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("1\n2"));
  emit(defs::EVENT_DEFAULT_ACTION, ValueMap{{"id", 7}, {"buttonKeyPressed", ""}});
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "3")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("3"));
  emit(defs::EVENT_NOTIFICATION_DISMISSED, ValueMap{{"id", 7}});
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "4")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("4"));
  emit(defs::EVENT_NOTIFICATION_CREATED, ValueMap{{"id", 7}});
  emit(defs::EVENT_NOTIFICATION_DISMISSED, ValueMap{});
  h.create(model(7, "Messaging", Value(conversation("ana", message(kAna, "5")))));
  EXPECT_EQ(str(h.shown(), "body"), std::string("4\n5"));
}

TEST(ForgettingOneOfAConversationsNotifications) {
  ChatState state;
  state.record("ana", 7, {});
  state.record("ana", 8, {});
  state.forgetNotification(7);  // the current one is 8: kept
  EXPECT_TRUE(state.conversationsIn({8}).size() == 1);
  state.forgetNotification(8);
  EXPECT_TRUE(state.conversationsIn({8}).empty());
  EXPECT_TRUE(state.forget("ana").empty());
}

TEST(Capabilities) {
  Harness h;
  ValueMap caps = h.call("chatCapabilities").map();
  EXPECT_EQ(getBool(caps, "history").value_or(false), true);
  EXPECT_EQ(getBool(caps, "reply").value_or(false), true);
  EXPECT_EQ(getBool(caps, "avatar").value_or(false), true);
  EXPECT_EQ(getBool(caps, "systemConversation").value_or(true), false);
  h.canReply = false;
  EXPECT_EQ(getBool(h.call("chatCapabilities").map(), "reply").value_or(true), false);
}

TEST(OtherMethodsAreNotOurs) {
  Harness h;
  auto state = std::make_shared<ChatState>();
  ChatMethodHandler handler(h.engine, state, nullptr);
  bool answered = false;
  EXPECT_FALSE(handler.handle("somethingElse", Value(), [&](const Value&) { answered = true; }));
  EXPECT_FALSE(answered);
  Value caps;
  EXPECT_TRUE(handler.handle("chatCapabilities", Value(), [&](const Value& v) { caps = v; }));
  EXPECT_EQ(getBool(caps.map(), "reply").value_or(true), false);
  Value reply = Value(true);
  EXPECT_TRUE(handler.handle("chatAddReply", Value(), [&](const Value& v) { reply = v; }));
  EXPECT_TRUE(reply.isNull());  // a failure without an error callback answers null
}

int main() { return awn_test::runAll(); }
