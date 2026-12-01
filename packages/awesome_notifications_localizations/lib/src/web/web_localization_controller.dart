import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';

import '../../awesome_notifications_localizations.dart';
import 'java_format.dart';
import 'localized_strings.dart';

/// The web's localization: the rules of the 0.12.1 Android core, which Windows
/// and Linux follow too.
///
/// * The language is kept lowercased by the browser, defaulting to the
///   browser's own (an empty code is kept as is).
/// * `titleLocKey` / `bodyLocKey` take the app's strings for the language, with
///   the arguments formatted one at a time; a failure keeps the original text.
/// * The `localizations` entry matching the language overrides the texts, the
///   images and the button labels.
class WebLocalizationController implements LocalizationsPlatformBridge {
  WebLocalizationController({
    required String? Function(String key) read,
    required void Function(String key, String? value) write,
    required String Function() systemLanguage,
    required LocalizedStrings strings,
  })  : _read = read,
        _write = write,
        _systemLanguage = systemLanguage,
        _strings = strings;

  final String? Function(String key) _read;
  final void Function(String key, String? value) _write;
  final String Function() _systemLanguage;
  final LocalizedStrings _strings;

  static const storageKey = 'awesome_notifications.localization';
  static const _localizations = 'localizations';
  static const _translatable = [
    NOTIFICATION_TITLE,
    NOTIFICATION_BODY,
    NOTIFICATION_SUMMARY,
    NOTIFICATION_LARGE_ICON,
    NOTIFICATION_BIG_PICTURE,
  ];

  /// The language of this page, where the browser keeps nothing (blocked
  /// storage).
  String? _language;

  // MARK: - Language

  @override
  bool setLocalization(String? languageCode) {
    final code = (languageCode ?? _systemLanguage()).toLowerCase();
    _language = code;
    _write(storageKey, code);
    return true;
  }

  @override
  String getLocalization() =>
      _read(storageKey) ?? _language ?? _systemLanguage().toLowerCase();

  // MARK: - Translation

  /// [model] in the current language (the given map isn't changed).
  Future<Map<String, dynamic>> transform(Map<String, dynamic> model) async {
    final original = model[NOTIFICATION_CONTENT];
    if (original is! Map) return model;
    final content = Map<String, dynamic>.from(original);
    final language = getLocalization();

    // 1. Loc keys → the app's localized strings for the current language.
    for (final (text, key, args) in const [
      (NOTIFICATION_TITLE, NOTIFICATION_TITLE_KEY, NOTIFICATION_TITLE_ARGS),
      (NOTIFICATION_BODY, NOTIFICATION_BODY_KEY, NOTIFICATION_BODY_ARGS),
    ]) {
      final localized = await _resolve(language, content[key], content[args]);
      if (localized != null) content[text] = localized;
    }
    final result = {...model, NOTIFICATION_CONTENT: content};

    // 2. The localizations block (overrides the loc-key result).
    final localizations = _localizationsOf(model);
    final matched = matchLanguage(localizations.keys, language);
    final localization = matched == null ? null : localizations[matched];
    if (localization is! Map) return result;
    for (final key in _translatable) {
      final text = localization[key];
      if (text is String && text.isNotEmpty) content[key] = text;
    }
    final labels = localization[NOTIFICATION_BUTTON_LABELS];
    final buttons = model[NOTIFICATION_BUTTONS];
    if (labels is Map && buttons is List) {
      result[NOTIFICATION_BUTTONS] = [
        for (final button in buttons) _translated(button, labels),
      ];
    }
    return result;
  }

  static Object? _translated(Object? button, Map labels) {
    if (button is! Map) return button;
    final label = labels[button[NOTIFICATION_BUTTON_KEY]];
    return {
      ...Map<String, dynamic>.from(button),
      if (label is String && label.isNotEmpty) NOTIFICATION_BUTTON_LABEL: label,
    };
  }

  Future<String?> _resolve(String language, Object? key, Object? args) async {
    if (key is! String || key.isEmpty) return null;
    var text = await _strings.lookup(language, key);
    if (text == null) return null;
    text = iosPlaceholdersToJava(text);
    for (final argument in args is List ? args : const []) {
      text = formatWithOneArgument(text!, '$argument');
      if (text == null) return null;
    }
    return text!.isEmpty ? null : text;
  }

  /// iOS-style "%@" placeholders, not escaped by a backslash, as "%s". (No
  /// look-behind: Safari before 16.4 rejects it.)
  static String iosPlaceholdersToJava(String text) => text.replaceAllMapped(
      RegExp(r'\\?%@'), (match) => match[0] == '%@' ? '%s' : match[0]!);

  /// The localizations block, as a map or, in push / JSON payloads, as a JSON
  /// string.
  static Map<String, dynamic> _localizationsOf(Map<String, dynamic> model) {
    var block = model[_localizations];
    if (block is String) {
      try {
        block = jsonDecode(block);
      } on FormatException {
        return const {};
      }
    }
    return block is Map ? Map<String, dynamic>.from(block) : const {};
  }

  /// exact → key-as-prefix → code-as-prefix ("pt-br" falls back to "pt").
  static String? matchLanguage(Iterable<String> keys, String languageCode) {
    final code = languageCode.toLowerCase();
    for (final key in keys) {
      if (key.toLowerCase() == code) return key;
    }
    final wanted = code.replaceAll('-', '_');
    String? keyPrefix, codePrefix;
    for (final key in keys.toList()..sort((a, b) => b.compareTo(a))) {
      final normalized = key.toLowerCase().replaceAll('-', '_');
      if (normalized == wanted) return key;
      if (normalized.startsWith('${wanted}_')) {
        keyPrefix = key;
      } else if (wanted.startsWith('${normalized}_')) {
        codePrefix = key;
      }
    }
    return keyPrefix ?? codePrefix;
  }
}
