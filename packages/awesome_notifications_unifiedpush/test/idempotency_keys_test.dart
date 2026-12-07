import 'package:awesome_notifications_unifiedpush/src/idempotency_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the key is the payload’s, else the service id', () {
    expect(IdempotencyKeys.keyOf({'idempotencyKey': 'k'}, 'm'), 'k');
    expect(IdempotencyKeys.keyOf({'idempotencyKey': ' '}, 'm'), 'm');
    expect(IdempotencyKeys.keyOf({'idempotencyKey': 3}, 'm'), 'm');
    expect(IdempotencyKeys.keyOf(null, ''), isNull);
    expect(IdempotencyKeys.keyOf(null), isNull);
  });

  test('a key is received once, and the last ones are kept', () {
    final keys = IdempotencyKeys(['a', 3, null]);
    expect(keys.toList(), ['a']);
    expect(keys.isDuplicate('a'), isTrue);
    expect(keys.isDuplicate(null), isFalse);
    expect(keys.isDuplicate(''), isFalse);
    for (var i = 0; i < IdempotencyKeys.capacity; i++) {
      expect(keys.isDuplicate('k$i'), isFalse);
    }
    expect(keys.toList(), hasLength(IdempotencyKeys.capacity));
    expect(keys.isDuplicate('a'), isFalse,
        reason: 'the oldest one was forgotten');
  });
}
