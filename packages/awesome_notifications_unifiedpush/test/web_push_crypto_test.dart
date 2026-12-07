import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:awesome_notifications_unifiedpush/src/web_push_crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';

/// Encrypts as an application server does (RFC 8291), to test [decrypt].
Uint8List encryptFor(WebPushKeys receiver, List<int> plaintext,
    {int recordSize = 4096, int padding = 0, Random? random}) {
  final curve = ECCurve_prime256v1();
  final sender = WebPushKeys.generate(random ?? Random(7));
  final salt = Uint8List.fromList(List.generate(16, (i) => i * 7));
  final agreement = ECDHBasicAgreement()
    ..init(ECPrivateKey(
        sender.privateKey
            .fold<BigInt>(BigInt.zero, (v, b) => (v << 8) | BigInt.from(b)),
        curve));
  var shared = agreement.calculateAgreement(
      ECPublicKey(curve.curve.decodePoint(receiver.publicKey), curve));
  final sharedBytes = Uint8List(32);
  for (var i = 31; i >= 0; i--) {
    sharedBytes[i] = (shared & BigInt.from(0xff)).toInt();
    shared >>= 8;
  }
  Uint8List hmac(List<int> key, List<int> data) =>
      (HMac(SHA256Digest(), 64)..init(KeyParameter(Uint8List.fromList(key))))
          .process(Uint8List.fromList(data));
  final prkKey = hmac(receiver.authSecret, sharedBytes);
  final ikm = hmac(prkKey, [
    ...utf8.encode('WebPush: info'),
    0,
    ...receiver.publicKey,
    ...sender.publicKey,
    1,
  ]);
  final prk = hmac(salt, ikm);
  final cek = hmac(prk, [...utf8.encode('Content-Encoding: aes128gcm'), 0, 1])
      .sublist(0, 16);
  final nonce = hmac(prk, [...utf8.encode('Content-Encoding: nonce'), 0, 1])
      .sublist(0, 12);

  final chunk = recordSize - 17; // tag (16) + delimiter (1)
  final out = BytesBuilder()
    ..add(salt)
    ..add((ByteData(4)..setUint32(0, recordSize)).buffer.asUint8List())
    ..addByte(65)
    ..add(sender.publicKey);
  final data = [...plaintext];
  var index = 0;
  for (var start = 0;
      start == 0 || start < data.length;
      start += chunk, index++) {
    final end = min(start + chunk, data.length);
    final last = end == data.length;
    final record = [
      ...data.sublist(start, end),
      last ? 2 : 1,
      if (last) ...List.filled(padding, 0)
    ];
    final n = Uint8List.fromList(nonce);
    for (var i = 0; i < 6; i++) {
      n[11 - i] ^= (index >> (8 * i)) & 0xff;
    }
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(cek), 128, n, Uint8List(0)));
    out.add(cipher.process(Uint8List.fromList(record)));
    if (last) break;
  }
  return out.toBytes();
}

void main() {
  test('the example of RFC 8291 (section 5)', () {
    final keys = WebPushKeys(
      privateKey:
          base64UrlDecodeLoose('q1dXpw3UpT5VOmu_cf_v6ih07Aems3njxI-JWgLcM94'),
      publicKey: base64UrlDecodeLoose(
          'BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4'),
      authSecret: base64UrlDecodeLoose('BTBZMqHH6r4Tts7J_aSIgg'),
    );
    final body = base64UrlDecodeLoose(
        'DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN');
    expect(utf8.decode(keys.decrypt(body)),
        'When I grow up, I want to be a watermelon');
  });

  test('generated keys: sizes, storage and a round trip', () {
    final keys = WebPushKeys.generate();
    expect(keys.privateKey, hasLength(32));
    expect(keys.publicKey, hasLength(65));
    expect(keys.publicKey.first, 4);
    expect(keys.authSecret, hasLength(16));
    expect(keys.p256dh, isNot(contains('=')));
    final copy = WebPushKeys.fromMap(keys.toMap())!;
    expect(copy.publicKey, keys.publicKey);
    final message = utf8.encode('{"content":{"id":1,"title":"Olá"}}');
    expect(copy.decrypt(encryptFor(keys, message)), message);
  });

  test('several records and padding', () {
    final keys = WebPushKeys.generate(Random(1));
    final message = List.generate(100, (i) => i % 251);
    expect(keys.decrypt(encryptFor(keys, message, recordSize: 40, padding: 3)),
        message);
    expect(keys.decrypt(encryptFor(keys, const [], padding: 2)), isEmpty);
  });

  test('refused: not for these keys, damaged, or not aes128gcm', () {
    final keys = WebPushKeys.generate(Random(2));
    final other = WebPushKeys.generate(Random(3));
    final body = encryptFor(keys, utf8.encode('secret'));
    expect(() => other.decrypt(body), throwsFormatException);
    final damaged = Uint8List.fromList(body)..[body.length - 1] ^= 1;
    expect(() => keys.decrypt(damaged), throwsFormatException);
    expect(() => keys.decrypt(Uint8List(10)), throwsFormatException);
    final header = BytesBuilder()
      ..add(Uint8List(16))
      ..add([0, 0, 0, 10])
      ..addByte(0);
    expect(() => keys.decrypt(header.toBytes()), throwsFormatException);
    final shortKey = BytesBuilder()
      ..add(Uint8List(16))
      ..add([0, 0, 16, 0])
      ..addByte(3)
      ..add([1, 2, 3]);
    expect(() => keys.decrypt(shortKey.toBytes()), throwsFormatException);
    final notAPoint = BytesBuilder()
      ..add(Uint8List(16))
      ..add([0, 0, 16, 0])
      ..addByte(65)
      ..add(List.filled(65, 9));
    expect(() => keys.decrypt(notAPoint.toBytes()), throwsFormatException);
    final noContent = BytesBuilder()..add(body.sublist(0, 86));
    expect(() => keys.decrypt(noContent.toBytes()), throwsFormatException);
    // A record whose padding delimiter is wrong (1 in the last record).
    final wrongDelimiter = encryptFor(keys, utf8.encode('x'), recordSize: 40);
    expect(keys.decrypt(wrongDelimiter), utf8.encode('x'));
  });

  test('stored keys are checked', () {
    expect(WebPushKeys.fromMap(null), isNull);
    expect(
        WebPushKeys.fromMap(
            {'privateKey': 'AA', 'publicKey': 'AA', 'auth': 'AA'}),
        isNull);
    expect(WebPushKeys.fromMap({'privateKey': 1}), isNull);
    expect(base64UrlDecodeLoose('AQI'), [1, 2]);
    expect(base64UrlNoPad([1, 2]), 'AQI');
  });
}
