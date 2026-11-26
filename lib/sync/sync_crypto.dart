import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

/// Authenticated encryption with the couple group's key: AES-256-CTR, then
/// an HMAC-SHA256 tag over IV and ciphertext (encrypt-then-MAC), with
/// separate keys derived from the group key. Everything coupled phones send
/// each other (announcements, requests, manifests, audio) is sealed with it,
/// so only phones that scanned the couple code can read or forge it.
///
/// Not AES-GCM: pointycastle's GCM runs at about 1 MB/s in Dart, and
/// sealing songs with it blocked the UI (Dart runs on Android's main
/// thread) until Android killed the app. This is ~40x faster.
class SyncCrypto {
  static const _ivLength = 16;
  static const _tagLength = 32;

  final Uint8List key;
  late final Uint8List _encKey = _derive('enc');
  late final crypto.Hmac _mac = crypto.Hmac(crypto.sha256, _derive('mac'));

  SyncCrypto(this.key) {
    if (key.length != 32) throw ArgumentError('group key must be 32 bytes');
  }

  factory SyncCrypto.fromBase64(String groupKey) =>
      SyncCrypto(Uint8List.fromList(base64Url.decode(groupKey)));

  Uint8List _derive(String purpose) => Uint8List.fromList(crypto.Hmac(
          crypto.sha256, key)
      .convert(utf8.encode('lauti-sync:$purpose'))
      .bytes);

  Uint8List _ctr(Uint8List iv, Uint8List input) =>
      (CTRStreamCipher(AESEngine())
            ..init(false, ParametersWithIV(KeyParameter(_encKey), iv)))
          .process(input);

  /// `iv || ciphertext || tag`.
  Uint8List seal(List<int> plaintext) {
    final iv = randomBytes(_ivLength);
    final body = _ctr(iv, Uint8List.fromList(plaintext));
    final out = Uint8List(_ivLength + body.length + _tagLength)
      ..setAll(0, iv)
      ..setAll(_ivLength, body);
    final tag = _mac.convert(Uint8List.sublistView(out, 0, out.length - _tagLength));
    out.setAll(out.length - _tagLength, tag.bytes);
    return out;
  }

  /// Inverse of [seal]; null if [sealed] was not made with this key or was
  /// tampered with.
  Uint8List? open(List<int> sealed) {
    if (sealed.length < _ivLength + _tagLength) return null;
    final bytes = sealed is Uint8List ? sealed : Uint8List.fromList(sealed);
    final macEnd = bytes.length - _tagLength;
    final expected = _mac.convert(Uint8List.sublistView(bytes, 0, macEnd)).bytes;
    var diff = 0;
    for (var i = 0; i < _tagLength; i++) {
      diff |= expected[i] ^ bytes[macEnd + i];
    }
    if (diff != 0) return null;
    return _ctr(Uint8List.fromList(bytes.sublist(0, _ivLength)),
        Uint8List.sublistView(bytes, _ivLength, macEnd));
  }

  String sealJson(Map<String, dynamic> json) =>
      base64Url.encode(seal(utf8.encode(jsonEncode(json))));

  Map<String, dynamic>? openJson(String sealed) {
    try {
      final plain = open(base64Url.decode(sealed));
      if (plain == null) return null;
      final decoded = jsonDecode(utf8.decode(plain));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Uint8List randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
        List<int>.generate(length, (_) => random.nextInt(256)));
  }

  static String randomBase64(int length) =>
      base64Url.encode(randomBytes(length)).replaceAll('=', '');

  /// Public tag for a couple group: lets phones find each other's
  /// announcements without revealing the couple id itself.
  static String coupleTag(String coupleId) =>
      crypto.sha256.convert(utf8.encode('lauti-couple:$coupleId')).toString();
}
