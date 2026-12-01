import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_localizations/awesome_notifications_localizations.dart';
import 'package:awesome_notifications_localizations/src/web/java_format.dart';
import 'package:awesome_notifications_localizations/src/web/localized_strings.dart';
import 'package:awesome_notifications_localizations/src/web/web_localization_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// The same cases (and answers) as the desktop engine's tests, which follow
/// the 0.12.1 Android core.
void main() {
  const folder = 'awesome_notifications/strings';
  const files = {
    '$folder/default.json':
        r'{"greeting":"Hi, %@!","news":"%@ has %@ news","plain":"Plain text",'
            r'"empty_es":"Default","escaped":"\\%@ stays","number":7}',
    '$folder/pt-BR.json': '{"greeting":"Olá, %@!","news":"%@ tem %@ novidades",'
        '"plain":"Texto simples"}',
    '$folder/es.json': '{"greeting":"¡Hola, %@!","empty_es":""}',
    '$folder/de.json': 'not json',
    '$folder/ko.json': '["a list"]',
  };

  late Map<String, String> storage;
  late List<String> loaded;
  late bool offline;
  late WebLocalizationController controller;

  WebLocalizationController build({bool blockedStorage = false}) =>
      WebLocalizationController(
        read: (key) => blockedStorage ? null : storage[key],
        write: (key, value) {
          if (blockedStorage) return;
          value == null ? storage.remove(key) : storage[key] = value;
        },
        systemLanguage: () => 'pt-BR',
        strings: LocalizedStrings((key) async {
          loaded.add(key);
          if (offline) throw Exception('offline');
          return files[key];
        }),
      );

  setUp(() {
    storage = {};
    loaded = [];
    offline = false;
    controller = build();
  });

  Map<String, dynamic> translatable() => {
        NOTIFICATION_CONTENT: {'id': 1, 'title': 'Hello', 'body': 'World'},
        NOTIFICATION_BUTTONS: [
          {'key': 'OK', 'label': 'Ok'},
          {'key': 'NO', 'label': 'No'},
          'not a button',
        ],
        'localizations': {
          'pt': {
            'title': 'Olá',
            'body': '',
            'summary': 'Resumo',
            'largeIcon': 'asset://l.png',
            'bigPicture': 'asset://b.png',
            'buttonLabels': {'OK': 'Certo'},
          },
          'es-ES': {'title': 'Hola'},
        },
      };

  Map contentOf(Map<String, dynamic> model) =>
      model[NOTIFICATION_CONTENT] as Map;

  Future<Map> shown(String language, Map<String, dynamic> content,
      [Map<String, dynamic>? localizations]) async {
    controller.setLocalization(language);
    return contentOf(await controller.transform({
      NOTIFICATION_CONTENT: {'title': 'Hello', ...content},
      if (localizations != null) 'localizations': localizations,
    }));
  }

  group('language', () {
    test('defaults to the browser\'s, lowercased', () {
      expect(controller.getLocalization(), 'pt-br');
    });

    test('is kept lowercased across reloads', () {
      expect(controller.setLocalization('ES-mx'), isTrue);
      expect(build().getLocalization(), 'es-mx');
    });

    test('null goes back to the browser\'s', () {
      controller.setLocalization('es');
      expect(controller.setLocalization(null), isTrue);
      expect(controller.getLocalization(), 'pt-br');
    });

    test('an empty code is kept as is', () {
      controller.setLocalization('');
      expect(controller.getLocalization(), '');
    });

    test('lives in the page when the storage is blocked', () {
      final blocked = build(blockedStorage: true);
      expect(blocked.getLocalization(), 'pt-br');
      expect(blocked.setLocalization('de'), isTrue);
      expect(blocked.getLocalization(), 'de');
    });

    test('the Dart API answers through the bridge', () async {
      AwesomeNotificationsLocalizations.bridge = controller;
      addTearDown(() => AwesomeNotificationsLocalizations.bridge = null);
      final api = AwesomeNotificationsLocalizations();
      expect(await api.setLocalization(languageCode: 'KO'), isTrue);
      expect(await api.getLocalization(), 'ko');
      expect(await api.setLocalization(languageCode: null), isTrue);
      expect(await api.getLocalization(), 'pt-br');
    });
  });

  test('matchLanguage falls back by prefix', () {
    const keys = ['en', 'pt', 'pt-BR', 'es_ES'];
    String? match(String code) =>
        WebLocalizationController.matchLanguage(keys, code);
    expect(match('PT-br'), 'pt-BR');
    expect(match('pt-pt'), 'pt');
    expect(match('es-es'), 'es_ES');
    expect(match('es'), 'es_ES');
    expect(match('fr'), isNull);
  });

  group('localizations block', () {
    test('overrides texts, images and button labels', () async {
      final model = translatable();
      final result = await controller.transform(model);
      expect(contentOf(result), {
        'id': 1,
        'title': 'Olá',
        'body': 'World', // an empty translation keeps the original
        'summary': 'Resumo',
        'largeIcon': 'asset://l.png',
        'bigPicture': 'asset://b.png',
      });
      expect(result[NOTIFICATION_BUTTONS], [
        {'key': 'OK', 'label': 'Certo'},
        {'key': 'NO', 'label': 'No'},
        'not a button',
      ]);
      expect(model, translatable(), reason: 'the given model is not changed');
    });

    test('without a match keeps the model', () async {
      controller.setLocalization('fr');
      expect(await controller.transform(translatable()), translatable());
    });

    test('may be a JSON string', () async {
      controller.setLocalization('es');
      final model = translatable();
      Future<Object?> title(String block) async => contentOf(await controller
          .transform({...model, 'localizations': block}))['title'];
      expect(await title('{"es":{"title":"Hola"}}'), 'Hola');
      expect(await title('not json'), 'Hello');
      expect(await title('[]'), 'Hello');
    });

    test('a translation that is not a map is ignored', () async {
      expect((await shown('pt', {}, {'pt': 'Olá'}))['title'], 'Hello');
    });

    test('wins over the loc key', () async {
      final content = await shown('pt-br', {
        'titleLocKey': 'greeting',
        'titleLocArgs': ['Ana'],
        'bodyLocKey': 'plain',
      }, {
        'pt-br': {'title': 'Do bloco'},
      });
      expect(content['title'], 'Do bloco');
      expect(content['body'], 'Texto simples');
    });

    test('a model without content is untouched', () async {
      final model = {'localizations': <String, dynamic>{}};
      expect(await controller.transform(model), same(model));
    });
  });

  group('loc keys', () {
    const greeting = {
      'titleLocKey': 'greeting',
      'titleLocArgs': ['Ana'],
      'bodyLocKey': 'plain',
    };

    test('follow the chosen language, then the default', () async {
      final es = await shown('es', greeting);
      expect(es['title'], '¡Hola, Ana!');
      expect(es['body'], 'Plain text'); // missing in es → default
      expect((await shown('pt-br', greeting))['title'], 'Olá, Ana!');
      expect((await shown('es-mx', greeting))['title'], '¡Hola, Ana!');
      for (final code in ['pt', 'fr', '', 'PT_BR', 'de', 'ko']) {
        expect((await shown(code, greeting))['title'], 'Hi, Ana!',
            reason: code);
      }
    });

    test('a failure keeps the original', () async {
      Future<Object?> title(String code, String key,
              [List<String>? args]) async =>
          (await shown(code, {
            'titleLocKey': key,
            if (args != null) 'titleLocArgs': args,
          }))['title'];
      // One argument at a time: two placeholders fail, as on Android.
      expect(await title('pt-br', 'news', ['Ana', '3']), 'Hello');
      expect(await title('pt-br', 'missing'), 'Hello');
      expect(await title('pt-br', 'number'), 'Hello');
      expect(await title('pt-br', ''), 'Hello');
      // An empty text is used (no fallback to the default file), then dropped.
      expect(await title('es', 'empty_es'), 'Hello');
    });

    test('without arguments keep the placeholders', () async {
      expect((await shown('pt-br', {'titleLocKey': 'greeting'}))['title'],
          'Olá, %s!');
      expect((await shown('en', {'titleLocKey': 'escaped'}))['title'],
          r'\%@ stays');
    });

    test('each file is loaded once, and asked again after a failure', () async {
      offline = true;
      expect((await shown('es', greeting))['title'], 'Hello');
      offline = false;
      loaded.clear();
      await shown('es', greeting);
      await shown('es', greeting);
      expect(loaded, ['$folder/es.json', '$folder/default.json']);
    });
  });

  group('String.format of Java', () {
    String? format(String text, [String argument = 'Ana']) =>
        formatWithOneArgument(text, argument);

    test('formats as Java', () {
      const cases = {
        'Olá, %s!': 'Olá, Ana!',
        'no placeholder': 'no placeholder',
        '100%%': '100%',
        '[%3%]': '[  %]',
        'a%nb': 'a\nb',
        r'%1$s e %1$s': 'Ana e Ana',
        '%s e %<s': 'Ana e Ana',
        '[%5s]': '[  Ana]',
        '[%-5s]': '[Ana  ]',
        '[%.2s]': '[An]',
        '[%4.1s]': '[   A]',
        '%S': 'ANA',
        '%b': 'true',
        '%B': 'TRUE',
        '%h': '101b4',
      };
      cases.forEach((text, expected) => expect(format(text), expected));
      expect(format('%H', 'ação'), '2F9712');
    });

    test('fails where Java throws', () {
      for (final text in [
        '%s tem %s novidades',
        '%b %B',
        r'%2$s',
        '%<s',
        '%d',
        '%f',
        '%tY',
        '%q',
        '50% off',
        '100%',
        '%-s',
        '%#s',
        '%05s',
        '%.1%',
        '%+5%',
        '%5n',
        '%.s',
        '%1234567890s',
      ]) {
        expect(format(text), isNull, reason: text);
      }
    });
  });
}
