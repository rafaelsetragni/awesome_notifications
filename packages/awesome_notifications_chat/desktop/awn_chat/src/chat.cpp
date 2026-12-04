#include "awn_chat/chat.h"

#include <algorithm>
#include <cctype>
#include <utility>

#include "awn/definitions.h"
#include "awn/exception.h"

namespace awn_chat {

using awn::AwesomeNotificationsException;
using awn::Value;
using awn::ValueList;
using awn::ValueMap;
namespace code = awn::exception_code;

namespace {

bool isBlank(const std::string& text) {
  return std::all_of(text.begin(), text.end(),
                     [](unsigned char c) { return std::isspace(c) != 0; });
}

/// A non-blank string value, or nullopt.
std::optional<std::string> nonBlank(const ValueMap& map, const char* key) {
  auto text = awn::getString(map, key);
  if (!text || isBlank(*text)) return std::nullopt;
  return text;
}

[[noreturn]] void invalid(const std::string& message, const std::string& detail) {
  throw AwesomeNotificationsException(
      code::INVALID_ARGUMENTS, message,
      std::string(code::DETAILED_INVALID_ARGUMENTS) + detail);
}

bool isEmptyText(const ValueMap& content, const char* key) {
  auto text = awn::getString(content, key);
  return !text || text->empty();
}

}  // namespace

// MARK: - Models

std::optional<Person> Person::parse(const Value& value) {
  if (!value.isMap()) return std::nullopt;
  const ValueMap& map = value.map();
  auto key = nonBlank(map, keys::PERSON_KEY);
  auto name = nonBlank(map, keys::PERSON_NAME);
  if (!key || !name) return std::nullopt;
  return Person{*key, *name, awn::getString(map, keys::PERSON_AVATAR).value_or("")};
}

std::optional<Message> Message::parse(const Value& value) {
  if (!value.isMap()) return std::nullopt;
  const ValueMap& map = value.map();
  auto sender = map.find(keys::SENDER);
  if (sender == map.end()) return std::nullopt;
  auto person = Person::parse(sender->second);
  auto text = nonBlank(map, keys::TEXT);
  if (!person || !text) return std::nullopt;
  return Message{*person, *text, awn::getString(map, keys::TIMESTAMP).value_or("")};
}

std::optional<Conversation> Conversation::parse(const Value& block, bool isGroup,
                                                std::string* error) {
  auto fail = [error](const std::string& reason) -> std::optional<Conversation> {
    if (error) *error = reason;
    return std::nullopt;
  };
  if (!block.isMap()) return fail("The conversation is not a map");
  const ValueMap& map = block.map();

  Conversation conversation;
  auto id = nonBlank(map, keys::ID);
  if (!id) return fail("The conversation needs a non-empty id");
  conversation.id = *id;

  auto me = map.find(keys::ME);
  auto mePerson = me == map.end() ? std::nullopt : Person::parse(me->second);
  if (!mePerson) return fail("The conversation needs a person (key and name) as me");
  conversation.me = *mePerson;

  auto message = map.find(keys::MESSAGE);
  auto parsed = message == map.end() ? std::nullopt : Message::parse(message->second);
  if (!parsed) {
    return fail("The conversation needs a message with a sender (key and name) and a text");
  }
  conversation.message = *parsed;

  std::set<std::string> personKeys{conversation.me.key};
  for (const auto& entry : awn::getList(map, keys::PARTICIPANTS)) {
    auto person = Person::parse(entry);
    if (!person) return fail("Every participant needs a key and a name");
    if (!personKeys.insert(person->key).second) {
      return fail("The person key \"" + person->key + "\" is repeated in the conversation");
    }
    conversation.participants.push_back(*person);
  }

  conversation.title = nonBlank(map, keys::TITLE).value_or("");
  if (isGroup && conversation.title.empty()) {
    return fail("A MessagingGroup conversation needs a title");
  }
  if (isGroup && conversation.participants.empty()) {
    return fail("A MessagingGroup conversation needs its participants");
  }
  conversation.image = awn::getString(map, keys::IMAGE).value_or("");
  conversation.replaceHistory =
      awn::getString(map, keys::HISTORY).value_or("") == keys::HISTORY_REPLACE;
  return conversation;
}

const Person* Conversation::otherPerson(const std::deque<Message>& history) const {
  if (message.sender.key != me.key) return &message.sender;
  if (!participants.empty()) return &participants.front();
  for (auto it = history.rbegin(); it != history.rend(); ++it) {
    if (it->sender.key != me.key) return &it->sender;
  }
  return nullptr;
}

std::string Conversation::displayName(bool isGroup, const std::deque<Message>& history) const {
  if (isGroup && !title.empty()) return title;
  const Person* other = otherPerson(history);
  return other ? other->name : message.sender.name;
}

std::string Conversation::picture(bool isGroup, const std::deque<Message>& history) const {
  if (isGroup) return message.sender.key != me.key ? message.sender.avatar : image;
  const Person* other = otherPerson(history);
  return other ? other->avatar : "";
}

std::string renderMessages(const std::deque<Message>& messages, const Person& me,
                           bool isGroup) {
  std::set<std::string> senders;
  for (const auto& message : messages) senders.insert(message.sender.key);
  bool named = isGroup || senders.size() > 1;
  std::string text;
  for (const auto& message : messages) {
    if (!text.empty()) text += "\n";
    if (named) {
      text += (message.sender.key == me.key ? me.name : message.sender.name) + ": ";
    }
    text += message.text;
  }
  return text;
}

// MARK: - State

std::deque<Message> ChatState::history(const std::string& conversationId, int64_t id) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto entry = entries_.find(conversationId);
  // As on Android: the history is what notification `id` already shows.
  if (entry == entries_.end() || entry->second.notificationId != id) return {};
  return entry->second.messages;
}

void ChatState::record(const std::string& conversationId, int64_t id,
                       std::deque<Message> messages) {
  std::lock_guard<std::mutex> lock(mutex_);
  while (messages.size() > kMaxMessages) messages.pop_front();
  Entry& entry = entries_[conversationId];
  entry.notificationId = id;
  entry.ids.insert(id);
  entry.messages = std::move(messages);
}

bool ChatState::addReply(const std::string& conversationId, const Message& message) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto entry = entries_.find(conversationId);
  if (entry == entries_.end()) return false;
  auto& messages = entry->second.messages;
  messages.push_back(message);
  while (messages.size() > kMaxMessages) messages.pop_front();
  return true;
}

std::vector<int64_t> ChatState::forget(const std::string& conversationId) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto entry = entries_.find(conversationId);
  if (entry == entries_.end()) return {};
  std::vector<int64_t> ids(entry->second.ids.begin(), entry->second.ids.end());
  entries_.erase(entry);
  return ids;
}

void ChatState::forgetNotification(int64_t id) {
  std::lock_guard<std::mutex> lock(mutex_);
  for (auto entry = entries_.begin(); entry != entries_.end();) {
    entry->second.ids.erase(id);
    if (entry->second.notificationId == id || entry->second.ids.empty()) {
      entry = entries_.erase(entry);
    } else {
      ++entry;
    }
  }
}

std::vector<std::string> ChatState::conversationsIn(const std::vector<int64_t>& activeIds) {
  std::lock_guard<std::mutex> lock(mutex_);
  std::vector<std::string> conversations;
  for (const auto& entry : entries_) {
    for (auto id : activeIds) {
      if (entry.second.ids.count(id)) {
        conversations.push_back(entry.first);
        break;
      }
    }
  }
  return conversations;
}

// MARK: - Builder

ChatBuilder::ChatBuilder(std::shared_ptr<awn::NotificationBuilder> inner,
                         std::shared_ptr<ChatState> state)
    : awn::NotificationBuilder(std::move(inner)), state_(std::move(state)) {}

std::optional<awn::BuiltNotification> ChatBuilder::build(const ValueMap& model) {
  ValueMap content = NotificationBuilder::content(model);
  std::string layout = awn::getString(content, awn::defs::NOTIFICATION_LAYOUT).value_or("");
  bool isMessaging = layout == keys::LAYOUT_MESSAGING || layout == keys::LAYOUT_MESSAGING_GROUP;
  auto block = model.find(keys::CONVERSATION);
  bool hasBlock = block != model.end() && !block->second.isNull();

  if (!hasBlock) {
    if (isMessaging) {
      invalid("The " + layout + " layout requires a NotificationConversation",
              ".notificationConversation");
    }
    return next(model);
  }
  if (!isMessaging) {
    invalid("A NotificationConversation requires the Messaging or MessagingGroup layout",
            ".notificationConversation.layout");
  }

  bool isGroup = layout == keys::LAYOUT_MESSAGING_GROUP;
  std::string error;
  auto conversation = Conversation::parse(block->second, isGroup, &error);
  if (!conversation) invalid(error, ".notificationConversation");

  int64_t id = NotificationBuilder::readId(content).value_or(0);
  std::deque<Message> messages;
  if (!conversation->replaceHistory) messages = state_->history(conversation->id, id);
  messages.push_back(conversation->message);
  while (messages.size() > kMaxMessages) messages.pop_front();

  // Desktop systems have no conversation: the notification shows it.
  if (isEmptyText(content, awn::defs::NOTIFICATION_TITLE)) {
    content[awn::defs::NOTIFICATION_TITLE] = conversation->displayName(isGroup, messages);
  }
  if (isEmptyText(content, awn::defs::NOTIFICATION_BODY)) {
    content[awn::defs::NOTIFICATION_BODY] = renderMessages(messages, conversation->me, isGroup);
  }
  std::string picture = conversation->picture(isGroup, messages);
  if (isEmptyText(content, awn::defs::NOTIFICATION_LARGE_ICON) && !picture.empty()) {
    content[awn::defs::NOTIFICATION_LARGE_ICON] = picture;
    content[awn::defs::NOTIFICATION_ROUNDED_LARGE_ICON] = true;
  }
  ValueMap payload = awn::getMap(content, awn::defs::NOTIFICATION_PAYLOAD);
  if (!awn::has(payload, keys::CONVERSATION_ID)) payload[keys::CONVERSATION_ID] = conversation->id;
  content[awn::defs::NOTIFICATION_PAYLOAD] = payload;

  ValueMap updated = model;
  updated[awn::defs::NOTIFICATION_CONTENT] = content;
  auto built = next(updated);
  if (built) state_->record(conversation->id, id, std::move(messages));
  return built;
}

// MARK: - Methods

ChatMethodHandler::ChatMethodHandler(awn::AwesomeNotifications& core,
                                     std::shared_ptr<ChatState> state,
                                     std::function<bool()> canReply)
    : core_(core), state_(std::move(state)), canReply_(std::move(canReply)) {}

bool ChatMethodHandler::handle(const std::string& method, const Value& arguments,
                               awn::MethodResult result) {
  return handle(method, arguments, result,
                [result](const std::string&, const std::string&, const Value&) {
                  result(Value());
                });
}

bool ChatMethodHandler::handle(const std::string& method, const Value& arguments,
                               awn::MethodResult result, awn::MethodError error) {
  if (method == keys::METHOD_ADD_REPLY) {
    ValueMap args = arguments.isMap() ? arguments.map() : ValueMap{};
    auto id = nonBlank(args, keys::ID);
    auto message = args.count(keys::MESSAGE) ? Message::parse(args.at(keys::MESSAGE))
                                             : std::nullopt;
    if (!id || !message) {
      error(code::INVALID_ARGUMENTS, "addReply needs a conversation id and a message",
            std::string(code::DETAILED_INVALID_ARGUMENTS) + ".addReply");
      return true;
    }
    // The notification left the screen with the reply (Windows, Linux): the
    // reply is shown with the conversation's next message.
    result(Value(state_->addReply(*id, *message)));
    return true;
  }
  if (method == keys::METHOD_MARK_AS_READ || method == keys::METHOD_REMOVE_CONVERSATION) {
    if (auto id = arguments.asString()) {
      for (auto notificationId : state_->forget(*id)) core_.dismiss(notificationId);
    }
    result(Value(true));
    return true;
  }
  if (method == keys::METHOD_LIST_ACTIVE) {
    ValueList ids;
    for (auto& id : state_->conversationsIn(core_.activeIdsOnStatusBar())) ids.push_back(Value(id));
    result(Value(std::move(ids)));
    return true;
  }
  if (method == keys::METHOD_CAPABILITIES) {
    result(Value(ValueMap{{"history", true},
                          {"reply", canReply_ ? canReply_() : false},
                          {"avatar", true},
                          {"systemConversation", false}}));
    return true;
  }
  return false;
}

// MARK: - Registration

void RegisterChat(awn::AwesomeNotifications& core, std::function<bool()> canReply) {
  auto state = std::make_shared<ChatState>();
  awn::NotificationBuilderRegistry::shared().registerDecorator(
      kChatPriority, [state](std::shared_ptr<awn::NotificationBuilder> inner) {
        return std::make_shared<ChatBuilder>(std::move(inner), state);
      });
  awn::AwesomeMethodHandlerRegistry::shared().registerHandler(
      std::make_shared<ChatMethodHandler>(core, state, std::move(canReply)));
  // The app removed notifications: their conversations start again.
  core.addRemovalObserver([state](const std::vector<int64_t>& ids) {
    for (auto id : ids) state->forgetNotification(id);
  });
  // So did the user, dismissing one or opening the app from it (a button,
  // such as a reply, keeps the conversation, as on Android).
  awn::AwesomeEventsReceiver::shared().subscribe(
      [state](const std::string& event, const ValueMap& content) {
        bool dismissed = event == awn::defs::EVENT_NOTIFICATION_DISMISSED;
        bool opened = event == awn::defs::EVENT_DEFAULT_ACTION &&
                      awn::getString(content, awn::defs::NOTIFICATION_BUTTON_KEY_PRESSED)
                          .value_or("")
                          .empty();
        if (!dismissed && !opened) return;
        if (auto id = awn::NotificationBuilder::readId(content)) state->forgetNotification(*id);
      });
}

}  // namespace awn_chat
