import 'dart:convert';

/// The app's localized strings for `titleLocKey` / `bodyLocKey`: the same
/// Flutter assets as on Windows and Linux, the counterpart of Android's
/// `res/values*/strings.xml`. Flat JSON objects (key → text):
///
///     awesome_notifications/strings/default.json   ≙ values/strings.xml
///     awesome_notifications/strings/pt.json        ≙ values-pt/strings.xml
///     awesome_notifications/strings/pt-BR.json     ≙ values-pt-rBR/strings.xml
///
/// Resolved like Android resources: language + region, then the language, then
/// the default file.
class LocalizedStrings {
  LocalizedStrings(this._load);

  /// The text of an asset, null when the app doesn't have it.
  final Future<String?> Function(String assetKey) _load;

  static const assetFolder = 'awesome_notifications/strings';

  final Map<String, Map<String, dynamic>> _cache = {};

  /// The text of [key] for [languageCode] (`<language>-<country>…`), null when
  /// no file has it.
  Future<String?> lookup(String languageCode, String key) async {
    final parts = languageCode.split('-');
    final language = parts.first.toLowerCase();
    final country = parts.length > 1 ? parts[1].toUpperCase() : '';
    for (final name in [
      if (language.isNotEmpty && country.isNotEmpty) '$language-$country',
      if (language.isNotEmpty) language,
      'default',
    ]) {
      final text = (await _file(name))[key];
      if (text is String) return text;
    }
    return null;
  }

  Future<Map<String, dynamic>> _file(String name) async {
    final cached = _cache[name];
    if (cached != null) return cached;
    final String? text;
    try {
      text = await _load('$assetFolder/$name.json');
    } catch (_) {
      // Not loaded (offline): asked again next time.
      return const {};
    }
    return _cache[name] = _decode(text);
  }

  static Map<String, dynamic> _decode(String? text) {
    if (text == null) return const {};
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }
}
