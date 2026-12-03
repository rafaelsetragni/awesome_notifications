import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../../awesome_notifications_chat.dart';
import '../chat_keys.dart';

/// The web's conversations, with the rules of the Windows and Linux decorator:
/// the browser has no conversation, so the notification shows it (the title is
/// the group's or the sender's name, the body the messages, the large icon the
/// sender's avatar) and the page keeps the messages while it is open.
class WebChatController implements ChatPlatformBridge {
  WebChatController({
    required bool Function(int id) isShown,
    required List<int> Function() shownIds,
    required Future<void> Function(int id) dismiss,
  })  : _isShown = isShown,
        _shownIds = shownIds,
        _dismiss = dismiss;

  final bool Function(int id) _isShown;
  final List<int> Function() _shownIds;
  final Future<void> Function(int id) _dismiss;

  /// The messages a conversation keeps, as Android's MessagingStyle.
  static const maxMessages = 25;
  static const _messaging = 'Messaging', _messagingGroup = 'MessagingGroup';

  final Map<String, _Entry> _entries = {};

  // MARK: - Notifications

  /// [model] as the browser shows it; throws the errors of the Android
  /// decorator for an invalid conversation.
  Future<Map<String, dynamic>> transform(Map<String, dynamic> model) async {
    final content = Map<String, dynamic>.from(
        (model[NOTIFICATION_CONTENT] as Map?) ?? const {});
    final layout = content[NOTIFICATION_LAYOUT];
    final isMessaging = layout == _messaging || layout == _messagingGroup;
    final block = model[ChatKeys.conversation];

    if (block == null) {
      if (isMessaging) {
        _invalid('The $layout layout requires a NotificationConversation',
            '.notificationConversation');
      }
      return model;
    }
    if (!isMessaging) {
      _invalid(
          'A NotificationConversation requires the Messaging or MessagingGroup layout',
          '.notificationConversation.layout');
    }
    final isGroup = layout == _messagingGroup;
    final conversation = _Conversation.parse(block, isGroup);

    final id = content[NOTIFICATION_ID] as int? ?? 0;
    final entry = _entries[conversation.id];
    // As on Android: the history is what notification `id` still shows.
    final messages = [
      if (!conversation.replaceHistory &&
          entry != null &&
          entry.notificationId == id &&
          _isShown(id))
        ...entry.messages,
      conversation.message,
    ];
    while (messages.length > maxMessages) {
      messages.removeAt(0);
    }

    if (_isEmpty(content[NOTIFICATION_TITLE])) {
      content[NOTIFICATION_TITLE] = conversation.displayName(isGroup, messages);
    }
    if (_isEmpty(content[NOTIFICATION_BODY])) {
      content[NOTIFICATION_BODY] =
          render(messages, conversation.me, isGroup: isGroup);
    }
    final picture = conversation.picture(isGroup, messages);
    if (_isEmpty(content[NOTIFICATION_LARGE_ICON]) && !_isEmpty(picture)) {
      content[NOTIFICATION_LARGE_ICON] = picture;
      content[NOTIFICATION_ROUNDED_LARGE_ICON] = true;
    }
    content[NOTIFICATION_PAYLOAD] = {
      ...?(content[NOTIFICATION_PAYLOAD] as Map?)?.cast<String, String?>(),
    }..putIfAbsent(ChatKeys.conversationId, () => conversation.id);

    (_entries[conversation.id] ??= _Entry())
      ..notificationId = id
      ..ids.add(id)
      ..messages = messages;
    return {...model, NOTIFICATION_CONTENT: content};
  }

  /// The text the notification shows: one line per message, with the
  /// sender's name in a group or when more than one person wrote.
  static String render(
      List<NotificationMessage> messages, NotificationPerson me,
      {required bool isGroup}) {
    final named = isGroup ||
        messages.map((message) => message.sender.key).toSet().length > 1;
    return [
      for (final message in messages)
        named
            ? '${message.sender.key == me.key ? me.name : message.sender.name}: ${message.text}'
            : message.text,
    ].join('\n');
  }

  /// The app removed notifications (by id, channel, group or all of them).
  void onRemoved(bool Function(Map<String, dynamic> model) matches) {
    _entries.removeWhere((_, entry) => entry.ids.any((id) => matches({
          NOTIFICATION_CONTENT: {NOTIFICATION_ID: id}
        })));
  }

  // MARK: - Methods

  @override
  Future<Object?> invokeMethod(String method, [Object? arguments]) async {
    switch (method) {
      case ChatKeys.methodAddReply:
        final args = arguments is Map ? arguments : const {};
        final id = args[ChatKeys.id];
        final message = _Conversation.parseMessage(args[ChatKeys.message]);
        if (id is! String || id.trim().isEmpty || message == null) {
          _invalid(
              'addReply needs a conversation id and a message', '.addReply');
        }
        final entry = _entries[id];
        if (entry == null) return false;
        // A page notification has no reply box: the reply shows with the
        // conversation's next message.
        entry.messages = [...entry.messages, message];
        while (entry.messages.length > maxMessages) {
          entry.messages.removeAt(0);
        }
        return true;
      case ChatKeys.methodMarkAsRead:
      case ChatKeys.methodRemoveConversation:
        if (arguments is String) {
          final entry = _entries.remove(arguments);
          for (final id in entry?.ids ?? const <int>{}) {
            await _dismiss(id);
          }
        }
        return true;
      case ChatKeys.methodListActiveConversations:
        final shown = _shownIds().toSet();
        return [
          for (final entry in _entries.entries)
            if (entry.value.ids.any(shown.contains)) entry.key,
        ];
      case ChatKeys.methodCapabilities:
        return const {
          'history': true,
          'reply': false,
          'avatar': true,
          'systemConversation': false,
        };
    }
    throw UnsupportedError('Unknown chat method: $method');
  }

  static bool _isEmpty(Object? text) => text is! String || text.isEmpty;

  static Never _invalid(String message, String detail) =>
      throw PlatformException(
          code: 'INVALID_ARGUMENTS',
          message: message,
          details: 'arguments.invalid$detail');
}

class _Entry {
  int notificationId = 0;
  final Set<int> ids = {};
  List<NotificationMessage> messages = const [];
}

/// The `conversation` block, parsed with the rules of the native decorators
/// (a JSON payload never passes through the Dart models).
class _Conversation {
  _Conversation(this.id, this.me, this.message, this.title, this.image,
      {required this.participants, required this.replaceHistory});

  final String id;
  final NotificationPerson me;
  final NotificationMessage message;
  final String? title;
  final String? image;
  final List<NotificationPerson> participants;
  final bool replaceHistory;

  /// The other person of a one-to-one conversation: the sender, unless it is
  /// me; then a participant, or the last one who wrote in [history].
  NotificationPerson? otherPerson(List<NotificationMessage> history) {
    if (message.sender.key != me.key) return message.sender;
    if (participants.isNotEmpty) return participants.first;
    for (final previous in history.reversed) {
      if (previous.sender.key != me.key) return previous.sender;
    }
    return null;
  }

  /// The group's name or, one-to-one, the other person's (mine, when there is
  /// no one else).
  String displayName(bool isGroup, List<NotificationMessage> history) {
    if (isGroup && title != null) return title!;
    return (otherPerson(history) ?? message.sender).name;
  }

  /// The picture the notification shows: one-to-one, the other person's; in
  /// a group, the sender's, or the group's when I sent it.
  String? picture(bool isGroup, List<NotificationMessage> history) {
    if (isGroup) {
      return message.sender.key != me.key ? message.sender.avatar : image;
    }
    return otherPerson(history)?.avatar;
  }

  static NotificationPerson? parsePerson(Object? value) {
    if (value is! Map) return null;
    final key = value[NotificationPerson.keyKey];
    final name = value[NotificationPerson.keyName];
    if (key is! String || key.trim().isEmpty) return null;
    if (name is! String || name.trim().isEmpty) return null;
    final avatar = value[NotificationPerson.keyAvatar];
    return NotificationPerson(
        key: key, name: name, avatar: avatar is String ? avatar : null);
  }

  static NotificationMessage? parseMessage(Object? value) {
    if (value is! Map) return null;
    final sender = parsePerson(value[ChatKeys.sender]);
    final text = value[ChatKeys.text];
    if (sender == null || text is! String || text.trim().isEmpty) return null;
    return NotificationMessage(sender: sender, text: text);
  }

  static _Conversation parse(Object? block, bool isGroup) {
    Never fail(String reason) =>
        WebChatController._invalid(reason, '.notificationConversation');
    if (block is! Map) fail('The conversation is not a map');
    final id = block[ChatKeys.id];
    if (id is! String || id.trim().isEmpty) {
      fail('The conversation needs a non-empty id');
    }
    final me = parsePerson(block[ChatKeys.me]) ??
        fail('The conversation needs a person (key and name) as me');
    final message = parseMessage(block[ChatKeys.message]) ??
        fail(
            'The conversation needs a message with a sender (key and name) and a text');
    final keys = {me.key};
    final people = <NotificationPerson>[];
    final participants = block[ChatKeys.participants];
    for (final entry in participants is List ? participants : const []) {
      final participant = parsePerson(entry) ??
          fail('Every participant needs a key and a name');
      if (!keys.add(participant.key)) {
        fail(
            'The person key "${participant.key}" is repeated in the conversation');
      }
      people.add(participant);
    }
    final title = block[ChatKeys.title];
    final hasTitle = title is String && title.trim().isNotEmpty;
    if (isGroup && !hasTitle) {
      fail('A MessagingGroup conversation needs a title');
    }
    if (isGroup && keys.length < 2) {
      fail('A MessagingGroup conversation needs its participants');
    }
    final image = block[ChatKeys.image];
    return _Conversation(id, me, message, hasTitle ? title : null,
        image is String ? image : null,
        participants: people,
        replaceHistory: block[ChatKeys.history] == 'replace');
  }
}
