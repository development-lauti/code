import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

/// What one phone shows (as QR code or text) so another can join a coupled
/// set: `LAUTI-COUPLE|3|<token>|<hostDeviceId>|<setName>`. The set name is
/// URI-encoded and empty for the Cards tab.
///
/// The code doesn't contain the group key. [token] is a random one-time
/// secret: the joining phone uses it to ask the inviting phone to be let
/// in, and only after the user there allows it does the group key travel,
/// sealed with the token. The inviting phone forgets the token after one
/// join attempt or when its couple sheet closes.
class InviteCode {
  static const _prefix = 'LAUTI-COUPLE';
  static const _version = '3';

  final String token;
  final String hostDeviceId;
  final String setName;

  const InviteCode({
    required this.token,
    required this.hostDeviceId,
    required this.setName,
  });

  /// Public tag the join request is sent under; reveals nothing about
  /// [token].
  String get inviteTag =>
      crypto.sha256.convert(utf8.encode('lauti-invite:$token')).toString();

  String encode() => [
        _prefix,
        _version,
        token,
        hostDeviceId,
        Uri.encodeComponent(setName),
      ].join('|');

  /// Null for anything that isn't a version 3 lauti couple code. Leading and
  /// trailing whitespace (e.g. from a pasted message) is ignored.
  static InviteCode? tryParse(String text) {
    final parts = text.trim().split('|');
    if (parts.length != 5 || parts[0] != _prefix || parts[1] != _version) {
      return null;
    }
    if (parts[3].isEmpty) return null;
    try {
      if (base64Url.decode(parts[2]).length != 32) return null;
      return InviteCode(
        token: parts[2],
        hostDeviceId: parts[3],
        setName: Uri.decodeComponent(parts[4]),
      );
    } catch (_) {
      return null;
    }
  }
}
