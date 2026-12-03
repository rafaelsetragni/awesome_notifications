import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_chat/awesome_notifications_chat.dart';
import 'package:awesome_notifications_chat/src/web/web_chat_controller.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';

/// The same cases (and answers) as the desktop decorator's tests, which follow
/// the Android decorator's rules.
void main() {
  const me = NotificationPerson(key: 'me', name: 'Rafael');
  const ana =
      NotificationPerson(key: 'ana', name: 'Ana', avatar: 'https://x/ana.png');
  const bob = NotificationPerson(key: 'bob', name: 'Bob');

  late Set<int> shown;
  late List<int> dismissed;
  late WebChatController chat;

  setUp(() {
    shown = {};
    dismissed = [];
    chat = WebChatController(
      isShown: shown.contains,
      shownIds: () => shown.toList(),
      dismiss: (id) async => dismissed.add(id),
    );
  });

  Map<String, dynamic> conversation(
          String id, NotificationPerson sender, String text,
          {List<NotificationPerson> participants = const [],
          String? title,
          ConversationHistory history = ConversationHistory.append}) =>
      NotificationConversation(
        id: id,
        me: me,
        message: NotificationMessage(sender: sender, text: text),
        participants: participants,
        title: title,
        history: history,
      ).toMap()['conversation'] as Map<String, dynamic>;

  Map<String, dynamic> model(int id, String layout, Object? block,
          [Map<String, dynamic> extra = const {}]) =>
      {
        NOTIFICATION_CONTENT: {
          NOTIFICATION_ID: id,
          NOTIFICATION_CHANNEL_KEY: 'chat',
          NOTIFICATION_LAYOUT: layout,
          ...extra,
        },
        if (block != null) 'conversation': block,
      };

  /// Shows [map] (as the browser would) and answers its content.
  Future<Map> show(Map<String, dynamic> map) async {
    final result = await chat.transform(map);
    final content = result[NOTIFICATION_CONTENT] as Map;
    shown.add(content[NOTIFICATION_ID] as int);
    return content;
  }

  Matcher invalid(String message, String details) =>
      throwsA(isA<PlatformException>()
          .having((e) => e.code, 'code', 'INVALID_ARGUMENTS')
          .having((e) => e.message, 'message', message)
          .having((e) => e.details, 'details', 'arguments.invalid$details'));

  group('validation', () {
    test('the Messaging layouts require a conversation', () {
      expect(
          () => chat.transform(model(1, 'Messaging', null)),
          invalid('The Messaging layout requires a NotificationConversation',
              '.notificationConversation'));
      expect(
          () => chat.transform(model(1, 'MessagingGroup', null)),
          invalid(
              'The MessagingGroup layout requires a NotificationConversation',
              '.notificationConversation'));
    });

    test('a conversation requires a Messaging layout', () {
      expect(
          () =>
              chat.transform(model(1, 'Default', conversation('c', ana, 'Hi'))),
          invalid(
              'A NotificationConversation requires the Messaging or MessagingGroup layout',
              '.notificationConversation.layout'));
    });

    test('other notifications are untouched', () async {
      final map = model(1, 'Default', null, {NOTIFICATION_TITLE: 'T'});
      expect(await chat.transform(map), same(map));
    });

    test('invalid conversations are rejected', () {
      void rejects(String layout, Object block, String reason) => expect(
          () => chat.transform(model(1, layout, block)),
          invalid(reason, '.notificationConversation'),
          reason: reason);
      final ok = conversation('c', ana, 'Hi');
      rejects('Messaging', 'not a map', 'The conversation is not a map');
      rejects('Messaging', {...ok, 'id': ' '},
          'The conversation needs a non-empty id');
      rejects(
          'Messaging',
          {
            ...ok,
            'me': {'key': 'me', 'name': ''}
          },
          'The conversation needs a person (key and name) as me');
      rejects(
          'Messaging',
          {
            ...ok,
            'me': {'key': ' ', 'name': 'X'}
          },
          'The conversation needs a person (key and name) as me');
      rejects('Messaging', {...ok, 'me': 'me'},
          'The conversation needs a person (key and name) as me');
      rejects(
          'Messaging',
          {
            ...ok,
            'message': {'sender': ana.toMap(), 'text': ' '}
          },
          'The conversation needs a message with a sender (key and name) and a text');
      rejects('Messaging', {...ok, 'message': 'hi'},
          'The conversation needs a message with a sender (key and name) and a text');
      rejects(
          'Messaging',
          {
            ...ok,
            'participants': [
              {'key': '', 'name': 'X'}
            ]
          },
          'Every participant needs a key and a name');
      rejects(
          'Messaging',
          {
            ...ok,
            'participants': [
              ana.toMap(),
              {'key': 'me', 'name': 'Again'}
            ]
          },
          'The person key "me" is repeated in the conversation');
      rejects(
          'MessagingGroup',
          conversation('g', ana, 'Hi', participants: [ana]),
          'A MessagingGroup conversation needs a title');
      rejects('MessagingGroup', conversation('g', ana, 'Hi', title: 'Family'),
          'A MessagingGroup conversation needs its participants');
    });
  });

  group('the notification', () {
    test('one-to-one: the sender, the text and the avatar', () async {
      final content = await show(
          model(7, 'Messaging', conversation('ana', ana, 'On my way')));
      expect(content[NOTIFICATION_TITLE], 'Ana');
      expect(content[NOTIFICATION_BODY], 'On my way');
      expect(content[NOTIFICATION_LARGE_ICON], 'https://x/ana.png');
      expect(content[NOTIFICATION_ROUNDED_LARGE_ICON], isTrue);
      expect(content[NOTIFICATION_PAYLOAD], {'conversationId': 'ana'});
    });

    test("the app's own texts, icon and payload win", () async {
      final content =
          await show(model(7, 'Messaging', conversation('ana', ana, 'Hi'), {
        NOTIFICATION_TITLE: 'T',
        NOTIFICATION_BODY: 'B',
        NOTIFICATION_LARGE_ICON: 'asset://mine.png',
        NOTIFICATION_PAYLOAD: {'conversationId': 'mine', 'k': 'v'},
      }));
      expect(content[NOTIFICATION_TITLE], 'T');
      expect(content[NOTIFICATION_BODY], 'B');
      expect(content[NOTIFICATION_LARGE_ICON], 'asset://mine.png');
      expect(content.containsKey(NOTIFICATION_ROUNDED_LARGE_ICON), isFalse);
      expect(
          content[NOTIFICATION_PAYLOAD], {'conversationId': 'mine', 'k': 'v'});
    });

    test('my own message shows the other person', () async {
      await show(model(7, 'Messaging', conversation('ana', ana, 'Hi')));
      final content =
          await show(model(7, 'Messaging', conversation('ana', me, 'Hello!')));
      expect(content[NOTIFICATION_TITLE], 'Ana'); // the other person, not me
      expect(content[NOTIFICATION_BODY], 'Ana: Hi\nRafael: Hello!');
      expect(content[NOTIFICATION_LARGE_ICON], 'https://x/ana.png');
      // Without history: a participant, or me when there is no one else.
      final withParticipant = await show(model(
          8, 'Messaging', conversation('bob', me, 'Yo', participants: [bob])));
      expect(withParticipant[NOTIFICATION_TITLE], 'Bob');
      final alone =
          await show(model(9, 'Messaging', conversation('notes', me, 'Note')));
      expect(alone[NOTIFICATION_TITLE], 'Rafael');
      expect(alone.containsKey(NOTIFICATION_LARGE_ICON), isFalse);
    });

    test("a group's picture: the sender's, or the group's when I wrote",
        () async {
      Map<String, dynamic> group(NotificationPerson sender) => {
            ...conversation('family', sender, 'Hi',
                participants: [ana, bob], title: 'Family'),
            'image': 'asset://family.png',
          };
      expect(
          (await show(
              model(9, 'MessagingGroup', group(ana))))[NOTIFICATION_LARGE_ICON],
          'https://x/ana.png');
      expect(
          (await show(
              model(9, 'MessagingGroup', group(me))))[NOTIFICATION_LARGE_ICON],
          'asset://family.png');
      expect(
          (await show(model(9, 'MessagingGroup', group(bob))))
              .containsKey(NOTIFICATION_LARGE_ICON),
          isFalse);
    });

    test('a group shows its name and every sender', () async {
      Future<Map> send(NotificationPerson sender, String text) => show(model(
          9,
          'MessagingGroup',
          conversation('family', sender, text,
              participants: [ana, bob], title: 'Family')));
      expect((await send(ana, 'Hi'))[NOTIFICATION_TITLE], 'Family');
      expect((await send(bob, 'Hey'))[NOTIFICATION_BODY], 'Ana: Hi\nBob: Hey');
    });

    test('the history follows the same notification, still shown', () async {
      Future<Object?> body(int id, String text,
              [ConversationHistory history =
                  ConversationHistory.append]) async =>
          (await show(model(
              id,
              'Messaging',
              conversation('ana', ana, text,
                  history: history))))[NOTIFICATION_BODY];
      expect(await body(7, '1'), '1');
      expect(await body(7, '2'), '1\n2');
      expect(await body(8, '3'), '3');
      expect(await body(8, '4', ConversationHistory.replace), '4');
      shown.remove(8); // the user closed it or clicked it
      expect(await body(8, '5'), '5');
    });

    test('the history keeps the last 25 messages', () async {
      late Map content;
      for (var i = 1; i <= 30; i++) {
        content =
            await show(model(7, 'Messaging', conversation('ana', ana, '$i')));
      }
      final lines = (content[NOTIFICATION_BODY] as String).split('\n');
      expect(lines, hasLength(WebChatController.maxMessages));
      expect(lines.first, '6');
    });

    test('a model without content id still works', () async {
      final result = await chat.transform({
        NOTIFICATION_CONTENT: {NOTIFICATION_LAYOUT: 'Messaging'},
        'conversation': conversation('ana', ana, 'Hi'),
      });
      expect((result[NOTIFICATION_CONTENT] as Map)[NOTIFICATION_TITLE], 'Ana');
      expect(await chat.transform({'conversation': null}), isNotNull);
    });

    test('the app removing the notification forgets it', () async {
      await show(model(7, 'Messaging', conversation('ana', ana, 'Hi')));
      chat.onRemoved((model) =>
          (model[NOTIFICATION_CONTENT] as Map)[NOTIFICATION_ID] == 7);
      expect(
          (await show(model(7, 'Messaging', conversation('ana', ana, 'New'))))[
              NOTIFICATION_BODY],
          'New');
      chat.onRemoved((_) => false);
      expect(
          (await show(
                  model(7, 'Messaging', conversation('ana', ana, 'Newer'))))[
              NOTIFICATION_BODY],
          'New\nNewer');
    });
  });

  group('methods', () {
    Map reply(String text) => {
          'id': 'ana',
          'message': NotificationMessage(sender: me, text: text).toMap(),
        };

    test('a reply shows with the next message', () async {
      expect(await chat.invokeMethod('chatAddReply', reply('Ok')), isFalse);
      await show(model(7, 'Messaging', conversation('ana', ana, 'Hi')));
      expect(await chat.invokeMethod('chatAddReply', reply('Ok')), isTrue);
      final content =
          await show(model(7, 'Messaging', conversation('ana', ana, 'Great')));
      expect(content[NOTIFICATION_BODY], 'Ana: Hi\nRafael: Ok\nAna: Great');
    });

    test('replies keep the last 25 messages too', () async {
      await show(model(7, 'Messaging', conversation('ana', ana, 'Hi')));
      for (var i = 0; i < 30; i++) {
        await chat.invokeMethod('chatAddReply', reply('$i'));
      }
      final content =
          await show(model(7, 'Messaging', conversation('ana', ana, 'Last')));
      expect((content[NOTIFICATION_BODY] as String).split('\n'),
          hasLength(WebChatController.maxMessages));
    });

    test('an invalid reply fails', () {
      for (final args in [
        null,
        {'id': 'ana'},
        {'id': ' ', 'message': reply('x')['message']},
        {
          'id': 'ana',
          'message': {'sender': me.toMap()}
        },
      ]) {
        expect(
            () => chat.invokeMethod('chatAddReply', args),
            invalid(
                'addReply needs a conversation id and a message', '.addReply'));
      }
    });

    test('mark as read and remove dismiss and forget', () async {
      await show(model(7, 'Messaging', conversation('ana', ana, 'Hi')));
      await show(model(9, 'Messaging', conversation('bob', bob, 'Yo')));
      expect(await chat.invokeMethod('chatListActiveConversations'),
          unorderedEquals(['ana', 'bob']));
      expect(await chat.invokeMethod('chatMarkAsRead', 'ana'), isTrue);
      expect(dismissed, [7]);
      expect(await chat.invokeMethod('chatListActiveConversations'), ['bob']);
      expect(await chat.invokeMethod('chatRemoveConversation', 'bob'), isTrue);
      expect(await chat.invokeMethod('chatMarkAsRead', 'unknown'), isTrue);
      expect(await chat.invokeMethod('chatMarkAsRead'), isTrue);
      expect(dismissed, [7, 9]);
    });

    test('capabilities', () async {
      expect(await chat.invokeMethod('chatCapabilities'), {
        'history': true,
        'reply': false,
        'avatar': true,
        'systemConversation': false,
      });
    });

    test('an unknown method throws', () {
      expect(() => chat.invokeMethod('other'), throwsUnsupportedError);
    });

    test('the Dart API answers through the bridge', () async {
      AwesomeNotificationsChat.bridge = chat;
      addTearDown(() => AwesomeNotificationsChat.bridge = null);
      final api = AwesomeNotificationsChat();
      await show(model(7, 'Messaging', conversation('ana', ana, 'Hi')));
      expect(await api.listActiveConversations(), ['ana']);
      final caps = await api.capabilities();
      expect([caps.history, caps.reply, caps.avatar, caps.systemConversation],
          [true, false, true, false]);
      await api.addReply(
          'ana', const NotificationMessage(sender: me, text: 'Ok'));
      await api.markAsRead('ana');
      await api.removeConversation('ana');
      expect(dismissed, [7]);
    });
  });
}
