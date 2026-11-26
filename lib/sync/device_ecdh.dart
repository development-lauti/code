// ECDH between two devices' secp256k1 keypairs (`DeviceIdentity`).
//
// Device ids are x-only public keys (32 bytes, no y-coordinate sign), so the
// point is reconstructed assuming an even y (a `02` compressed-key prefix);
// the x coordinate of the shared point doesn't depend on that choice.

import 'dart:typed_data';

import 'package:elliptic/ecdh.dart' as ecdh;
import 'package:elliptic/elliptic.dart';

final _curve = getSecp256k1();

/// ECDH shared secret (x-coordinate) of our private key and another
/// device's x-only public key. Both sides compute the same bytes.
Uint8List sharedSecret(String privateKeyHex, String xOnlyPublicKeyHex) =>
    _sharedSecret(privateKeyHex, xOnlyPublicKeyHex);

Uint8List _sharedSecret(String privateKeyHex, String xOnlyPublicKeyHex) {
  final priv = PrivateKey.fromHex(_curve, privateKeyHex);
  final pub = PublicKey.fromHex(_curve, '02$xOnlyPublicKeyHex');
  return Uint8List.fromList(ecdh.computeSecret(priv, pub));
}
