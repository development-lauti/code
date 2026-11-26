import 'package:elliptic/elliptic.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// This phone's identity among coupled phones: a secp256k1 keypair created
/// on first use. The public key (x-only, 64 hex chars) is the device id
/// other phones address; the pair lets two phones derive a shared secret
/// (`device_ecdh.dart`) to hand over a new group key.
class DeviceIdentity {
  static const _prefsKey = 'lauti.sync.private_key';

  final String publicKey;
  final String privateKey;

  const DeviceIdentity({required this.publicKey, required this.privateKey});

  static Future<DeviceIdentity> loadOrCreate() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_prefsKey);
    final identity = existing != null ? fromPrivateKey(existing) : generate();
    if (existing == null) await prefs.setString(_prefsKey, identity.privateKey);
    return identity;
  }

  static final _curve = getSecp256k1();

  /// A new random keypair.
  static DeviceIdentity generate() =>
      fromPrivateKey(_curve.generatePrivateKey().D.toRadixString(16));

  /// The keypair of [privateKeyHex].
  static DeviceIdentity fromPrivateKey(String privateKeyHex) {
    final key = PrivateKey.fromHex(_curve, privateKeyHex);
    return DeviceIdentity(
      // Compressed key minus its parity byte: the x coordinate.
      publicKey: key.publicKey.toCompressedHex().substring(2),
      privateKey: key.D.toRadixString(16).padLeft(64, '0'),
    );
  }
}
