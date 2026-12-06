#include "awn/freedesktop.h"
#include "awn/html_text.h"
#include "awn/platform.h"
#include "awn/value.h"
#include "awn_test.h"

using namespace awn;

namespace {

const std::set<std::string> kFull = {"actions", "body", "body-markup", "inline-reply"};

ValueMap modelWith(ValueMap content, ValueList buttons = {}) {
  ValueMap model{{"content", Value(std::move(content))}};
  if (!buttons.empty()) model["actionButtons"] = Value(std::move(buttons));
  return model;
}

}  // namespace

TEST(FreedesktopRendersTitleBodyAndSummary) {
  auto n = Freedesktop::render(
      modelWith({{"id", 3}, {"title", "Hi <b>there</b>"}, {"body", "a &amp; <i>b</i>"},
                 {"summary", "sub"}}),
      {}, false, "Default", kFull);
  EXPECT_EQ(n.summary, std::string("Hi there"));
  EXPECT_EQ(n.body, std::string("a &amp; <i>b</i>\nsub"));
  EXPECT_EQ(n.urgency, 1);
  EXPECT_FALSE(n.suppressSound);
}

TEST(FreedesktopStripsMarkupWhereTheServerHasNone) {
  auto n = Freedesktop::render(modelWith({{"id", 1}, {"body", "x<br>y &lt;z&gt; <b>w</b>"}}), {},
                               false, "Default", {"actions"});
  EXPECT_EQ(n.body, std::string("x\ny <z> w"));
}

TEST(HtmlTextPlainRemovesTagsAndReadsEntities) {
  EXPECT_EQ(HtmlText::plain("It arrives in about <b>20 minutes</b>."),
            std::string("It arrives in about 20 minutes."));
  EXPECT_EQ(HtmlText::plain("<p>one</p>two<br/>three &amp; <font color='red'>4</font>"),
            std::string("one\ntwo\nthree & 4"));
  // A '<' that opens no tag is text.
  EXPECT_EQ(HtmlText::plain("1 < 2 and 3 <4"), std::string("1 < 2 and 3 <4"));
  EXPECT_EQ(HtmlText::plain(""), std::string());
  // A tag left open is kept as text.
  EXPECT_EQ(HtmlText::plain("a <b>b</b> <i unclosed"), std::string("a b <i unclosed"));
}

TEST(HtmlTextBasicMarkupBreaksLinesAndEscapes) {
  EXPECT_EQ(HtmlText::basicMarkup("x > y<br>z <b>w</b> <i unclosed"),
            std::string("x &gt; y\nz <b>w</b> &lt;i unclosed"));
}

TEST(FreedesktopMarkupEscapesUnknownTags) {
  EXPECT_EQ(HtmlText::basicMarkup("<span>1 < 2</span> <u>ok</u>"),
            std::string("1 &lt; 2 <u>ok</u>"));
}

TEST(FreedesktopActionsCarryTheLaunchArguments) {
  auto n = Freedesktop::render(
      modelWith({{"id", 7}},
                ValueList{ValueMap{{"key", "OK"}, {"label", "Ok"}},
                          ValueMap{{"key", "OFF"}, {"label", "Off"}, {"enabled", false}},
                          ValueMap{{"key", "LOCK"}, {"label", "Keep"}, {"actionType", "KeepOnTop"}}}),
      {}, false, "Default", kFull);
  EXPECT_EQ(n.actions.size(), static_cast<size_t>(3));
  EXPECT_EQ(n.actions[0].first, std::string(Freedesktop::kDefaultAction));
  EXPECT_EQ(n.actions[1].first, LaunchArgs::encode(7, "OK"));
  EXPECT_EQ(n.actions[1].second, std::string("Ok"));
  EXPECT_EQ(n.actions[2].first, LaunchArgs::encode(7, "LOCK"));
  // A KeepOnTop button keeps the notification on screen after it is pressed.
  EXPECT_TRUE(n.resident);
}

TEST(FreedesktopWithoutActionsCapabilitySendsNone) {
  auto n = Freedesktop::render(modelWith({{"id", 7}}, ValueList{ValueMap{{"key", "OK"}}}), {},
                               false, "Default", {"body"});
  EXPECT_TRUE(n.actions.empty());
}

TEST(FreedesktopInputButtonIsTypedInPlaceWhenSupported) {
  ValueList buttons{ValueMap{{"key", "REPLY"}, {"label", "Reply"}, {"requireInputText", true}}};
  auto inPlace = Freedesktop::render(modelWith({{"id", 2}}, buttons), {}, false, "Default", kFull);
  EXPECT_EQ(inPlace.inlineReplyAction, LaunchArgs::encode(2, "REPLY"));
  EXPECT_EQ(inPlace.inlineReplyPlaceholder, std::string("Reply"));
  EXPECT_EQ(inPlace.actions[1].first, std::string(Freedesktop::kInlineReplyAction));

  // Without the capability (GNOME) the reply can't be typed: no button.
  ValueList withOk = buttons;
  withOk.push_back(ValueMap{{"key", "OK"}, {"label", "OK"}});
  auto plain = Freedesktop::render(modelWith({{"id", 2}}, withOk), {}, false, "Default",
                                   {"actions"});
  EXPECT_TRUE(plain.inlineReplyAction.empty());
  EXPECT_EQ(plain.actions.size(), size_t(2));  // the default action and OK
  EXPECT_EQ(plain.actions[1].first, LaunchArgs::encode(2, "OK"));

  // Only one reply is typed in place: a second one is not shown either.
  ValueList twoReplies = buttons;
  twoReplies.push_back(
      ValueMap{{"key", "NOTE"}, {"label", "Note"}, {"actionType", "InputField"}});
  auto one = Freedesktop::render(modelWith({{"id", 2}}, twoReplies), {}, false, "Default", kFull);
  EXPECT_EQ(one.actions.size(), size_t(2));
  EXPECT_EQ(one.inlineReplyAction, LaunchArgs::encode(2, "REPLY"));
}

TEST(FreedesktopImagesFillTheSingleImageSlot) {
  auto both = Freedesktop::render(modelWith({{"id", 1}}), {"/tmp/icon.png", "/tmp/big pic.jpg"},
                                  false, "Default", kFull);
  EXPECT_EQ(both.imagePath, std::string("file:///tmp/big%20pic.jpg"));
  EXPECT_EQ(both.appIcon, std::string("file:///tmp/icon.png"));

  auto icon = Freedesktop::render(modelWith({{"id", 1}}), {"/tmp/icon.png", ""}, false, "Default",
                                  kFull);
  EXPECT_EQ(icon.imagePath, std::string("file:///tmp/icon.png"));
  EXPECT_TRUE(icon.appIcon.empty());
}

TEST(FreedesktopUrgencyFollowsTheChannelImportance) {
  EXPECT_EQ(Freedesktop::urgencyOf("Min"), 0);
  EXPECT_EQ(Freedesktop::urgencyOf("Low"), 0);
  EXPECT_EQ(Freedesktop::urgencyOf("Default"), 1);
  EXPECT_EQ(Freedesktop::urgencyOf("High"), 1);
  EXPECT_EQ(Freedesktop::urgencyOf("Max"), 2);
  EXPECT_EQ(Freedesktop::urgencyOf(""), 1);
}

TEST(FreedesktopSilentLockedAndCategory) {
  auto n = Freedesktop::render(modelWith({{"id", 1}, {"locked", true}, {"category", "Email"}}), {},
                               true, "Default", kFull);
  EXPECT_TRUE(n.suppressSound);
  EXPECT_TRUE(n.resident);
  EXPECT_EQ(n.category, std::string("email.arrived"));
  auto none = Freedesktop::render(modelWith({{"id", 1}, {"category", "Alarm"}}), {}, false,
                                  "Default", kFull);
  EXPECT_TRUE(none.category.empty());
}

TEST(FreedesktopPresentationHintsOverrideTheChannel) {
  ValueMap m = modelWith({{"id", 1}});
  m["desktopPresentation"] =
      ValueMap{{"urgency", 2}, {"resident", true}, {"soundName", "phone-incoming-call"}};
  auto n = Freedesktop::render(m, {}, false, "Low", kFull);
  EXPECT_EQ(n.urgency, 2);
  EXPECT_TRUE(n.resident);
  EXPECT_EQ(n.soundName, std::string("phone-incoming-call"));
  EXPECT_TRUE(Freedesktop::render(m, {}, true, "Low", kFull).soundName.empty());  // silent channel
  m["desktopPresentation"] = ValueMap{{"silent", true}, {"urgency", 9}};
  auto silent = Freedesktop::render(m, {}, false, "Default", kFull);
  EXPECT_TRUE(silent.suppressSound);
  EXPECT_EQ(silent.urgency, 2);
  auto plain = Freedesktop::render(modelWith({{"id", 1}}), {}, false, "Default", kFull);
  EXPECT_TRUE(plain.soundName.empty());
  EXPECT_FALSE(plain.resident);
}

TEST(FreedesktopInboxShowsOneLinePerItemOverTheSummary) {
  ValueMap inbox{{"id", 1}, {"notificationLayout", "Inbox"}, {"body", "a\r\nb\nc"}};
  EXPECT_EQ(Freedesktop::render(modelWith(inbox), {}, false, "Default", kFull).body,
            std::string("a\nb\nc\n+ 3 more"));
  inbox["summary"] = "3 new";
  EXPECT_EQ(Freedesktop::render(modelWith(inbox), {}, false, "Default", kFull).body,
            std::string("a\nb\nc\n3 new"));
}

TEST(FreedesktopMessagingShowsTheGroupsMessages) {
  ValueList messages{ValueMap{{"title", "Ann"}, {"message", "hi"}},
                     ValueMap{{"title", "Bob"}, {"message", "yo"}}};
  ValueMap content{{"id", 1},          {"notificationLayout", "Messaging"},
                   {"title", "Bob"},   {"body", "yo"},
                   {"messages", messages}};
  auto n = Freedesktop::render(modelWith(content), {}, false, "Default", kFull);
  EXPECT_EQ(n.summary, std::string("Bob"));
  EXPECT_EQ(n.body, std::string("<b>Ann</b>: hi\n<b>Bob</b>: yo"));
  // The summary is the conversation's title; without markup, plain text.
  content["notificationLayout"] = "MessagingGroup";
  content["summary"] = "Team";
  auto group = Freedesktop::render(modelWith(content), {}, false, "Default", {"body"});
  EXPECT_EQ(group.summary, std::string("Team"));
  EXPECT_EQ(group.body, std::string("Ann: hi\nBob: yo"));
}

TEST(FreedesktopProgressBarSendsItsValue) {
  ValueMap content{{"id", 1}, {"notificationLayout", "ProgressBar"}, {"body", "Downloading"},
                   {"progress", 42.7}};
  // GNOME draws no bar: the body shows it.
  auto written = Freedesktop::render(modelWith(content), {}, false, "Default", kFull);
  EXPECT_EQ(written.progress, 42);
  EXPECT_EQ(written.body, std::string("Downloading\n▰▰▰▰▱▱▱"
                                      "▱▱▱ 42%"));
  std::set<std::string> drawing = kFull;
  drawing.insert(Freedesktop::kDrawsProgress);
  auto drawn = Freedesktop::render(modelWith(content), {}, false, "Default", drawing);
  EXPECT_EQ(drawn.progress, 42);
  EXPECT_EQ(drawn.body, std::string("Downloading"));
  content["progress"] = 150;
  EXPECT_EQ(Freedesktop::render(modelWith(content), {}, false, "Default", drawing).progress, 100);
  // Without a progress (indeterminate) or in another layout, no value.
  content["progress"] = Value();
  EXPECT_EQ(Freedesktop::render(modelWith(content), {}, false, "Default", kFull).progress, -1);
  content["progress"] = 30;
  content["notificationLayout"] = "Default";
  EXPECT_EQ(Freedesktop::render(modelWith(content), {}, false, "Default", kFull).progress, -1);
}

TEST(FreedesktopButtonIconsWhereTheServerShowsThem) {
  std::set<std::string> icons = kFull;
  icons.insert("action-icons");
  ValueList buttons{
      ValueMap{{"key", "READ"}, {"label", "Read"}, {"icon", "resource://drawable/mail-read"}},
      ValueMap{{"key", "DELETE"}, {"label", "Delete"}, {"icon", "edit-delete"}}};
  auto n = Freedesktop::render(modelWith({{"id", 5}}, buttons), {}, false, "Default", icons);
  EXPECT_TRUE(n.actionIcons);
  EXPECT_EQ(n.actions[1].first, std::string("mail-read"));
  EXPECT_EQ(n.actions[1].second, std::string("Read"));
  EXPECT_EQ(n.actions[2].first, std::string("edit-delete"));
  EXPECT_EQ(n.actionTargets["mail-read"], LaunchArgs::encode(5, "READ"));
  EXPECT_EQ(n.actionTargets["edit-delete"], LaunchArgs::encode(5, "DELETE"));

  // Without the capability, the buttons keep their keys.
  auto plain = Freedesktop::render(modelWith({{"id", 5}}, buttons), {}, false, "Default", kFull);
  EXPECT_FALSE(plain.actionIcons);
  EXPECT_EQ(plain.actions[1].first, LaunchArgs::encode(5, "READ"));
  EXPECT_TRUE(plain.actionTargets.empty());

  // Every button needs its own icon name (files and URLs aren't names).
  ValueList shared = buttons;
  shared[1] = ValueMap{{"key", "DELETE"}, {"label", "Delete"}, {"icon", "mail-read"}};
  EXPECT_FALSE(
      Freedesktop::render(modelWith({{"id", 5}}, shared), {}, false, "Default", icons).actionIcons);
  ValueList file = buttons;
  file[1] = ValueMap{{"key", "DELETE"}, {"label", "Delete"}, {"icon", "file:///tmp/x.png"}};
  EXPECT_FALSE(
      Freedesktop::render(modelWith({{"id", 5}}, file), {}, false, "Default", icons).actionIcons);
}

TEST(FreedesktopBreaksTheBodysLinesWithNewlines) {
  ValueList messages{ValueMap{{"title", "Ann"}, {"message", "hi"}},
                     ValueMap{{"title", "Bob"}, {"message", "yo<br>there"}}};
  ValueMap content{{"id", 1}, {"notificationLayout", "Messaging"}, {"messages", messages}};
  EXPECT_EQ(Freedesktop::render(modelWith(content), {}, false, "Default", kFull).body,
            std::string("<b>Ann</b>: hi\n<b>Bob</b>: yo\nthere"));
}

TEST(FreedesktopMarksTheActionsThatDontOpenTheApp) {
  ValueList buttons{ValueMap{{"key", "OPEN"}, {"label", "Open"}},
                    ValueMap{{"key", "MUTE"}, {"label", "Mute"}, {"actionType", "SilentAction"}},
                    ValueMap{{"key", "BG"}, {"label", "Bg"}, {"actionType", "SilentBackgroundAction"}},
                    ValueMap{{"key", "NO"}, {"label", "No"}, {"actionType", "DismissAction"}}};
  auto n = Freedesktop::render(modelWith({{"id", 4}}, buttons), {}, false, "Default", kFull);
  EXPECT_TRUE(n.silentActions == (std::set<std::string>{LaunchArgs::encode(4, "MUTE"),
                                                        LaunchArgs::encode(4, "BG"),
                                                        LaunchArgs::encode(4, "NO")}));
  // The notification's own tap, by the content's action type.
  auto silent = Freedesktop::render(modelWith({{"id", 4}, {"actionType", "SilentAction"}}), {},
                                    false, "Default", kFull);
  EXPECT_TRUE(silent.silentActions == (std::set<std::string>{LaunchArgs::encode(4)}));
  EXPECT_TRUE(Freedesktop::render(modelWith({{"id", 4}}), {}, false, "Default", kFull)
                  .silentActions.empty());
}
