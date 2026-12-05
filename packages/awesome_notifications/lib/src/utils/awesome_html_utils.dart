class AwesomeHtmlUtils {
  static final RegExp _lineBreaks =
      RegExp(r'<br\s*/?>|</p\s*>', caseSensitive: false);
  static final RegExp _tags = RegExp(r'<[a-zA-Z/!][^>]*>');
  static const Map<String, String> _entities = {
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&apos;': "'",
    '&#39;': "'",
    '&nbsp;': ' ',
  };

  /// The notification text without its HTML, as the platforms without inline
  /// formatting show it: `<br>` and `</p>` become line breaks, the other tags
  /// go, and the basic entities are read (`&amp;` → `&`).
  static String? removeAllHtmlTags(String? htmlText) {
    if (htmlText == null) return null;
    var text = htmlText.replaceAll(_lineBreaks, '\n').replaceAll(_tags, '');
    _entities.forEach((entity, char) => text = text.replaceAll(entity, char));
    // Last, so "&amp;lt;" reads as the text "&lt;".
    return text.replaceAll('&amp;', '&');
  }
}
