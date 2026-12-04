import 'dart:convert';

/// A push's text, read with the rules of the family's push packages: a JSON
/// object with a `content` section is a notification for the core (the same
/// payload `awesome_notifications_fcm` takes, with its sections as objects or
/// as JSON strings); anything else is the app's own data.
class PushPayload {
  PushPayload._(this.text, this.json);

  /// Reads [text]; [json] is its JSON object, when it is one.
  factory PushPayload.parse(String text) {
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) json = decoded.cast<String, dynamic>();
    } on FormatException {
      json = null;
    }
    return PushPayload._(text, json);
  }

  final String text;
  final Map<String, dynamic>? json;

  /// A notification to show (vs. data for the app): a `content` section, and
  /// no `isSilentData` flag.
  bool get isNotification {
    final json = this.json;
    if (json == null || !json.containsKey('content')) return false;
    final silent = json['isSilentData'];
    return silent != true && silent != 'true';
  }
}
