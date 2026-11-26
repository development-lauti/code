import 'dart:async';
import 'dart:typed_data';

/// The side of the sync engine a [SyncLink] talks to: answers requests from
/// other phones and receives their announcements. Implemented by
/// `CouplingService`.
abstract class SyncHost {
  /// This device's id (its public key, see `DeviceIdentity`).
  String get deviceId;

  /// Tags of the couple groups this device belongs to.
  Set<String> get coupleTags;

  /// Whether requests for [tag] (a couple group or an open couple code)
  /// can be answered here. Links check this before reading a request.
  bool acceptsTag(String tag);

  /// Answers one request sealed with the group key of [coupleTag]. The
  /// response is a stream of sealed frames; an empty stream means "not
  /// mine / not allowed".
  Stream<Uint8List> handleRequest(String coupleTag, Uint8List sealedRequest);

  /// A sealed version announcement [fromDevice] published for [coupleTag].
  void onAnnouncement(String coupleTag, String sealed, String fromDevice);

  /// [deviceId] became reachable directly (e.g. found on the same Wi-Fi).
  void onDeviceReachable(String deviceId);
}

/// A connection to one other phone, carrying requests and their responses.
abstract class SyncChannel {
  /// Sends [sealedRequest] for [coupleTag]; emits the sealed response
  /// frames and closes when the response is complete. Errors when the
  /// connection breaks.
  Stream<Uint8List> request(String coupleTag, Uint8List sealedRequest);

  Future<void> close();
}

/// One way of reaching coupled phones, e.g. on the same Wi-Fi (`LanLink`).
abstract class SyncLink {
  String get name;

  Future<void> start(SyncHost host);

  Future<void> stop();

  /// Devices this link can reach right now.
  Set<String> get reachableDevices;

  /// Opens a channel to [deviceId], or null if this link can't reach it
  /// within [timeout].
  Future<SyncChannel?> open(String deviceId, {Duration timeout});
}

/// Length-prefixed frames (`u32 big endian length || bytes`) for byte
/// streams such as HTTP bodies.
class FrameCodec {
  static Uint8List encode(Uint8List frame) {
    final out = Uint8List(4 + frame.length);
    ByteData.view(out.buffer).setUint32(0, frame.length);
    out.setAll(4, frame);
    return out;
  }

  /// Splits a byte stream back into the frames [encode] produced.
  static Stream<Uint8List> decode(Stream<List<int>> bytes) async* {
    final buffer = BytesBuilder(copy: false);
    var pending = Uint8List(0);
    await for (final chunk in bytes) {
      buffer.add(pending);
      buffer.add(chunk);
      var data = buffer.takeBytes();
      var offset = 0;
      while (data.length - offset >= 4) {
        final length = ByteData.view(data.buffer, data.offsetInBytes + offset)
            .getUint32(0);
        if (data.length - offset - 4 < length) break;
        yield Uint8List.sublistView(data, offset + 4, offset + 4 + length);
        offset += 4 + length;
      }
      pending = Uint8List.sublistView(data, offset);
    }
    if (pending.isNotEmpty) {
      throw const FormatException('truncated sync frame');
    }
  }
}
