/// Idempotency of the pushes: a push already received (the same idempotency
/// key) creates no notification and emits no event again. Push services
/// deliver at least once: the same message may arrive twice.
class IdempotencyKeys {
  IdempotencyKeys([Iterable<Object?> recent = const []])
      : _recent = [
          for (final key in recent)
            if (key is String) key
        ];

  /// The payload key your server sets.
  static const payloadKey = 'idempotencyKey';

  /// How many of the last keys are kept.
  static const capacity = 100;

  final List<String> _recent;

  /// The key of a push: the payload's `idempotencyKey`, else the id the push
  /// service gave the message.
  static String? keyOf(Map<String, dynamic>? json, [String? serviceId]) {
    final own = json?[payloadKey];
    if (own is String && own.trim().isNotEmpty) return own;
    return serviceId == null || serviceId.isEmpty ? null : serviceId;
  }

  /// True when [key] was already received (it is remembered otherwise).
  bool isDuplicate(String? key) {
    if (key == null || key.isEmpty) return false;
    if (_recent.contains(key)) return true;
    _recent.add(key);
    if (_recent.length > capacity) {
      _recent.removeRange(0, _recent.length - capacity);
    }
    return false;
  }

  /// The keys to store.
  List<String> toList() => List.unmodifiable(_recent);
}
