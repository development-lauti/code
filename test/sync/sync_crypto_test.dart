import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/sync/sync_crypto.dart';

void main() {
  final a = SyncCrypto(SyncCrypto.randomBytes(32));

  test('sealed data opens with the same key only', () {
    final sealed = a.seal([1, 2, 3]);
    expect(a.open(sealed), [1, 2, 3]);
    expect(SyncCrypto(SyncCrypto.randomBytes(32)).open(sealed), isNull);
  });

  test('tampered data is refused', () {
    final sealed = a.seal(Uint8List(1000));
    for (final i in [0, 20, sealed.length - 1]) {
      final bad = Uint8List.fromList(sealed)..[i] ^= 1;
      expect(a.open(bad), isNull);
    }
    expect(a.open(sealed.sublist(0, 40)), isNull);
  });

  test('a 60 KB chunk seals and opens in well under a frame', () {
    final chunk = Uint8List(60 * 1024);
    // Warm up first so JIT compilation isn't measured, and take the fastest
    // of a few runs so a busy machine doesn't fail the test: it's meant to
    // catch a slow implementation, not a slow host.
    expect(a.open(a.seal(chunk)), chunk);
    var best = 1 << 30;
    for (var i = 0; i < 5; i++) {
      final sw = Stopwatch()..start();
      expect(a.open(a.seal(chunk)), chunk);
      if (sw.elapsedMilliseconds < best) best = sw.elapsedMilliseconds;
    }
    expect(best, lessThan(100));
  });
}
