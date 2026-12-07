import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// This device's Web Push keys: what an application server encrypts the
/// messages with (RFC 8291). Kept by the app; the public part goes to the
/// server with the endpoint.
class WebPushKeys {
  WebPushKeys({
    required this.privateKey,
    required this.publicKey,
    required this.authSecret,
  });

  /// New random keys: a P-256 key pair and a 16-byte authentication secret.
  factory WebPushKeys.generate([Random? random]) {
    final source = random ?? Random.secure();
    final seed =
        Uint8List.fromList(List.generate(32, (_) => source.nextInt(256)));
    final secure = FortunaRandom()..seed(KeyParameter(seed));
    final generator = ECKeyGenerator()
      ..init(ParametersWithRandom(ECKeyGeneratorParameters(_curve), secure));
    final pair = generator.generateKeyPair();
    final private = pair.privateKey;
    final public = pair.publicKey;
    return WebPushKeys(
      privateKey: _bytesOf(private.d!, 32),
      publicKey: public.Q!.getEncoded(false),
      authSecret:
          Uint8List.fromList(List.generate(16, (_) => source.nextInt(256))),
    );
  }

  /// The private scalar (32 bytes).
  final Uint8List privateKey;

  /// The public point, uncompressed (65 bytes): the subscription's `p256dh`.
  final Uint8List publicKey;

  /// The subscription's `auth` (16 bytes).
  final Uint8List authSecret;

  String get p256dh => base64UrlNoPad(publicKey);
  String get auth => base64UrlNoPad(authSecret);

  Map<String, String> toMap() => {
        'privateKey': base64UrlNoPad(privateKey),
        'publicKey': p256dh,
        'auth': auth,
      };

  static WebPushKeys? fromMap(Object? map) {
    if (map is! Map) return null;
    try {
      final keys = WebPushKeys(
        privateKey: base64UrlDecodeLoose(map['privateKey'] as String),
        publicKey: base64UrlDecodeLoose(map['publicKey'] as String),
        authSecret: base64UrlDecodeLoose(map['auth'] as String),
      );
      if (keys.privateKey.length != 32 ||
          keys.publicKey.length != 65 ||
          keys.authSecret.length != 16) {
        return null;
      }
      return keys;
    } catch (_) {
      return null;
    }
  }

  static final ECDomainParameters _curve = ECCurve_prime256v1();

  /// Decrypts a message encrypted for these keys with the `aes128gcm` content
  /// coding (RFC 8188, keys of RFC 8291). Throws [FormatException] when it
  /// isn't one.
  Uint8List decrypt(Uint8List body) {
    // Header: salt (16) | record size (4) | key id length (1) | key id.
    if (body.length < 21) throw const FormatException('Too short');
    final salt = body.sublist(0, 16);
    final recordSize = ByteData.sublistView(body, 16, 20).getUint32(0);
    final idLength = body[20];
    if (recordSize < 18 || body.length < 21 + idLength) {
      throw const FormatException('Bad header');
    }
    final senderKey = body.sublist(21, 21 + idLength);
    if (senderKey.length != 65) {
      throw const FormatException('The key id is not a P-256 public key');
    }

    final ECPoint? senderPoint;
    try {
      senderPoint = _curve.curve.decodePoint(senderKey);
    } catch (_) {
      throw const FormatException('The key id is not a P-256 public key');
    }
    final agreement = ECDHBasicAgreement()
      ..init(ECPrivateKey(_bigIntOf(privateKey), _curve));
    final shared = _bytesOf(
        agreement.calculateAgreement(ECPublicKey(senderPoint, _curve)), 32);

    // RFC 8291 section 3.3, then RFC 8188 section 2.2.
    final prkKey = _hmac(authSecret, shared);
    final keyInfo = BytesBuilder()
      ..add(utf8.encode('WebPush: info'))
      ..addByte(0)
      ..add(publicKey)
      ..add(senderKey)
      ..addByte(1);
    final ikm = _hmac(prkKey, keyInfo.toBytes());
    final prk = _hmac(salt, ikm);
    final cek = _hmac(prk, _info('Content-Encoding: aes128gcm')).sublist(0, 16);
    final nonce = _hmac(prk, _info('Content-Encoding: nonce')).sublist(0, 12);

    final records = body.sublist(21 + idLength);
    if (records.isEmpty) throw const FormatException('No content');
    final plain = BytesBuilder();
    for (var start = 0, index = 0;
        start < records.length;
        start += recordSize, index++) {
      final end = min(start + recordSize, records.length);
      final last = end == records.length;
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
            false,
            AEADParameters(
                KeyParameter(cek), 128, _nonceOf(nonce, index), Uint8List(0)));
      final Uint8List record;
      try {
        record = cipher.process(records.sublist(start, end));
      } on InvalidCipherTextException {
        throw const FormatException('Not encrypted for these keys');
      }
      // Padding: the delimiter (2 in the last record, 1 before) and zeros.
      var delimiter = record.length - 1;
      while (delimiter >= 0 && record[delimiter] == 0) {
        delimiter--;
      }
      if (delimiter < 0 || record[delimiter] != (last ? 2 : 1)) {
        throw const FormatException('Bad padding');
      }
      plain.add(record.sublist(0, delimiter));
    }
    return plain.toBytes();
  }

  static Uint8List _info(String label) =>
      Uint8List.fromList([...utf8.encode(label), 0, 1]);

  static Uint8List _nonceOf(Uint8List base, int index) {
    final nonce = Uint8List.fromList(base);
    for (var i = 0; i < 6; i++) {
      nonce[11 - i] ^= (index >> (8 * i)) & 0xff;
    }
    return nonce;
  }

  static Uint8List _hmac(Uint8List key, Uint8List data) {
    final mac = HMac(SHA256Digest(), 64)..init(KeyParameter(key));
    return mac.process(data);
  }

  static BigInt _bigIntOf(Uint8List bytes) => bytes.fold(
      BigInt.zero, (value, byte) => (value << 8) | BigInt.from(byte));

  static Uint8List _bytesOf(BigInt value, int length) {
    final bytes = Uint8List(length);
    var rest = value;
    for (var i = length - 1; i >= 0; i--) {
      bytes[i] = (rest & BigInt.from(0xff)).toInt();
      rest = rest >> 8;
    }
    return bytes;
  }
}

/// Base64url without padding (RFC 7515), as Web Push keys are written.
String base64UrlNoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// Base64url with or without padding.
Uint8List base64UrlDecodeLoose(String text) =>
    base64Url.decode(base64Url.normalize(text.trim()));
