#pragma once

#include <cstdint>
#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "awn/awesome_notifications.h"
#include "awn/notification_builder.h"
#include "awn/registries.h"

namespace awn_chat {

/// Keys of the `conversation` block (same names as the Dart `ChatKeys`).
namespace keys {
inline constexpr const char* CONVERSATION = "conversation";
inline constexpr const char* ID = "id";
inline constexpr const char* TITLE = "title";
inline constexpr const char* ME = "me";
inline constexpr const char* MESSAGE = "message";
inline constexpr const char* PARTICIPANTS = "participants";
inline constexpr const char* IMAGE = "image";
inline constexpr const char* HISTORY = "history";
inline constexpr const char* HISTORY_REPLACE = "replace";
inline constexpr const char* SENDER = "sender";
inline constexpr const char* TEXT = "text";
inline constexpr const char* TIMESTAMP = "timestamp";
inline constexpr const char* PERSON_KEY = "key";
inline constexpr const char* PERSON_NAME = "name";
inline constexpr const char* PERSON_AVATAR = "avatar";
/// Added to the content payload: which conversation an action came from.
inline constexpr const char* CONVERSATION_ID = "conversationId";

inline constexpr const char* METHOD_ADD_REPLY = "chatAddReply";
inline constexpr const char* METHOD_MARK_AS_READ = "chatMarkAsRead";
inline constexpr const char* METHOD_REMOVE_CONVERSATION = "chatRemoveConversation";
inline constexpr const char* METHOD_LIST_ACTIVE = "chatListActiveConversations";
inline constexpr const char* METHOD_CAPABILITIES = "chatCapabilities";

inline constexpr const char* LAYOUT_MESSAGING = "Messaging";
inline constexpr const char* LAYOUT_MESSAGING_GROUP = "MessagingGroup";
}  // namespace keys

/// The messages a conversation keeps, as Android's MessagingStyle.
inline constexpr size_t kMaxMessages = 25;

/// The core's NotificationPerson map.
struct Person {
  std::string key;
  std::string name;
  std::string avatar;

  /// nullopt unless it has a non-blank key and name (as on Android).
  static std::optional<Person> parse(const awn::Value& value);
};

struct Message {
  Person sender;
  std::string text;
  /// "yyyy-MM-dd HH:mm:ss" in UTC, as sent; empty when absent.
  std::string timestamp;

  static std::optional<Message> parse(const awn::Value& value);
};

/// The `conversation` block of a model, with the rules of the Android decorator
/// (the Dart side validates it too).
struct Conversation {
  std::string id;
  Person me;
  Message message;
  std::string title;
  std::vector<Person> participants;
  std::string image;
  bool replaceHistory = false;

  /// nullopt with the reason in `error` when it is invalid.
  static std::optional<Conversation> parse(const awn::Value& block, bool isGroup,
                                           std::string* error);

  /// The other person of a one-to-one conversation: the sender, unless it is
  /// me; then a participant, or the last one who wrote in `history`.
  const Person* otherPerson(const std::deque<Message>& history) const;

  /// The group's name or, one-to-one, the other person's (mine, when there is
  /// no one else).
  std::string displayName(bool isGroup, const std::deque<Message>& history = {}) const;

  /// The picture the notification shows: one-to-one, the other person's (as
  /// in `displayName`); in a group, the sender's, or the group's when I sent it.
  std::string picture(bool isGroup, const std::deque<Message>& history = {}) const;
};

/// The text a notification shows for `messages`: one line per message, with
/// the sender's name when it is a group or more than one person wrote.
std::string renderMessages(const std::deque<Message>& messages, const Person& me,
                           bool isGroup);

/// The conversations shown, kept while the app runs (the system has no
/// conversation to read them back from, as Android has).
class ChatState {
 public:
  struct Entry {
    int64_t notificationId = 0;
    std::set<int64_t> ids;
    std::deque<Message> messages;
  };

  /// The messages already shown in notification `id` of `conversationId`.
  std::deque<Message> history(const std::string& conversationId, int64_t id);
  void record(const std::string& conversationId, int64_t id, std::deque<Message> messages);
  /// Adds a reply to a known conversation: false when it is unknown.
  bool addReply(const std::string& conversationId, const Message& message);
  /// The notification ids of a conversation, now forgotten.
  std::vector<int64_t> forget(const std::string& conversationId);
  /// Forgets the conversations shown in notification `id`.
  void forgetNotification(int64_t id);
  /// The conversations with one of `activeIds` on screen.
  std::vector<std::string> conversationsIn(const std::vector<int64_t>& activeIds);

 private:
  std::mutex mutex_;
  std::map<std::string, Entry> entries_;
};

/// Takes over the `Messaging` / `MessagingGroup` layouts: the model must carry
/// a conversation (and a conversation one of those layouts), the title is the
/// group's or the sender's name, the body the messages of the conversation and
/// the large icon (round) the sender's avatar, when the app set none.
class ChatBuilder : public awn::NotificationBuilder {
 public:
  ChatBuilder(std::shared_ptr<awn::NotificationBuilder> inner, std::shared_ptr<ChatState> state);
  std::optional<awn::BuiltNotification> build(const awn::ValueMap& model) override;

 private:
  std::shared_ptr<ChatState> state_;
};

/// Answers the AwesomeNotificationsChat channel methods.
class ChatMethodHandler : public awn::AwesomeMethodHandler {
 public:
  ChatMethodHandler(awn::AwesomeNotifications& core, std::shared_ptr<ChatState> state,
                    std::function<bool()> canReply);
  bool handle(const std::string& method, const awn::Value& arguments,
              awn::MethodResult result) override;
  bool handle(const std::string& method, const awn::Value& arguments, awn::MethodResult result,
              awn::MethodError error) override;

 private:
  awn::AwesomeNotifications& core_;
  std::shared_ptr<ChatState> state_;
  std::function<bool()> canReply_;
};

inline constexpr int kChatPriority = 50;

/// Registers the decorator, the method handler and the event listener that
/// forgets a conversation tapped or dismissed by the user. `canReply` answers
/// whether the notification server takes typed replies.
void RegisterChat(awn::AwesomeNotifications& core = awn::AwesomeNotifications::shared(),
                  std::function<bool()> canReply = [] { return true; });

}  // namespace awn_chat
