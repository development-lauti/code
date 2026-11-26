import 'dart:async';
import 'dart:typed_data';

import 'package:lauti/sync/sync_link.dart';

/// Stands in for the Wi-Fi between coupled phones in tests. Links of the
/// same hub reach each other; [online] false makes every phone unreachable,
/// and [FakeSyncLink.away] takes a single phone off the network.
class FakeSyncHub {
  final Map<String, FakeSyncLink> _links = {};
  bool _online = true;
  int requests = 0;

  bool get online => _online;

  /// Back online, the phones discover each other again.
  set online(bool value) {
    if (value == _online) return;
    _online = value;
    if (value) {
      for (final link in List.of(_links.values)) {
        link._discoverOthers();
      }
    }
  }

  /// The link of the phone with [deviceId].
  FakeSyncLink? linkOf(String deviceId) => _links[deviceId];
}

class FakeSyncLink implements SyncLink {
  final FakeSyncHub hub;
  SyncHost? _host;
  bool _away = false;

  FakeSyncLink(this.hub);

  @override
  String get name => 'fake-lan';

  bool get _present => hub.online && !_away && _host != null;

  /// Whether this phone left the Wi-Fi. Coming back, it and the others
  /// discover each other like after an mDNS announcement.
  bool get away => _away;
  set away(bool value) {
    if (value == _away) return;
    _away = value;
    if (!value) _discoverOthers();
  }

  void _discoverOthers() {
    if (!_present) return;
    final me = _host!.deviceId;
    for (final other in List.of(hub._links.values)) {
      if (other == this || !other._present) continue;
      other._host!.onDeviceReachable(me);
      _host!.onDeviceReachable(other._host!.deviceId);
    }
  }

  @override
  Future<void> start(SyncHost host) async {
    _host = host;
    hub._links[host.deviceId] = this;
    _discoverOthers();
  }

  @override
  Future<void> stop() async {
    hub._links.remove(_host?.deviceId);
  }

  @override
  Set<String> get reachableDevices => _present
      ? {
          for (final e in hub._links.entries)
            if (e.key != _host!.deviceId && e.value._present) e.key
        }
      : {};

  @override
  Future<SyncChannel?> open(String deviceId,
      {Duration timeout = const Duration(seconds: 5)}) async {
    if (!_present) return null;
    final other = hub._links[deviceId];
    if (other == null || !other._present) return null;
    return _FakeChannel(hub, other._host!);
  }
}

class _FakeChannel implements SyncChannel {
  final FakeSyncHub hub;
  final SyncHost host;
  _FakeChannel(this.hub, this.host);

  @override
  Stream<Uint8List> request(String coupleTag, Uint8List sealedRequest) {
    hub.requests++;
    return host.handleRequest(coupleTag, sealedRequest);
  }

  @override
  Future<void> close() async {}
}
