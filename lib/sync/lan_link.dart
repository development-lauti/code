import 'dart:async';
import 'package:lauti/sync/sync_log.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:lauti/sync/sync_link.dart';

/// Reaches coupled phones on the same Wi-Fi. Each phone runs a small HTTP
/// server and announces it via mDNS (`_lauti._tcp`). Requests and responses
/// are sealed with the group key by `CouplingService`, so plain HTTP is
/// fine.
///
/// The server is open to the whole network, so it limits what it does for
/// strangers: requests for unknown groups are refused before their body is
/// read, bodies are small and must arrive quickly, only a few requests run
/// at once, and an address that keeps sending refused requests is blocked
/// for a while.
class LanLink implements SyncLink {
  static const serviceType = '_lauti._tcp';
  static const _tagHeader = 'x-lauti-tag';

  /// Requests are small sealed JSON; files travel in responses.
  static const maxBodyBytes = 64 * 1024;
  static const bodyTimeout = Duration(seconds: 10);
  static const maxInFlight = 16;
  static const maxInFlightPerAddress = 6;

  /// Refused requests per address within [strikeWindow] before it gets
  /// blocked for [blockDuration]. Phones of other groups on the same Wi-Fi
  /// cause a few legitimately (head queries), hence the headroom.
  static const strikeLimit = 60;
  static const strikeWindow = Duration(minutes: 1);
  static const blockDuration = Duration(minutes: 1);

  int _inFlightTotal = 0;
  final Map<String, int> _inFlight = {};
  final Map<String, List<DateTime>> _strikes = {};
  final Map<String, DateTime> _blockedUntil = {};

  SyncHost? _host;
  HttpServer? _server;
  BonsoirBroadcast? _broadcast;
  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _discoverySub;

  /// Device id → address, and mDNS service name → device id.
  final Map<String, ({String host, int port})> _peers = {};
  final Map<String, String> _deviceByService = {};

  /// Whether to announce and discover via mDNS; off in tests (no plugin).
  final bool useMdns;

  LanLink({this.useMdns = true});

  @override
  String get name => 'lan';

  /// Port of the local server once started.
  int? get port => _server?.port;

  /// Makes [deviceId] reachable at [host]:[port] without mDNS.
  @visibleForTesting
  void addPeerForTest(String deviceId, String host, int port) {
    _peers[deviceId] = (host: host, port: port);
    _host?.onDeviceReachable(deviceId);
  }

  @override
  Set<String> get reachableDevices => _peers.keys.toSet();

  @override
  Future<void> start(SyncHost host) async {
    _host = host;
    final server = _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    server.listen(_serve, onError: (Object e) => log('LanLink: $e'));
    if (!useMdns) return;
    try {
      final service = BonsoirService(
        name: 'lauti-${host.deviceId.substring(0, 12)}',
        type: serviceType,
        port: server.port,
        attributes: {'id': host.deviceId},
      );
      final broadcast = _broadcast = BonsoirBroadcast(service: service);
      await broadcast.initialize();
      await broadcast.start();

      final discovery = _discovery = BonsoirDiscovery(type: serviceType);
      await discovery.initialize();
      _discoverySub = discovery.eventStream?.listen(_onDiscovery);
      await discovery.start();
    } catch (e) {
      // No mDNS (e.g. no avahi on Linux): the server still answers phones
      // that reach us otherwise.
      log('LanLink: discovery unavailable: $e');
    }
  }

  void _onDiscovery(BonsoirDiscoveryEvent event) {
    switch (event) {
      case BonsoirDiscoveryServiceFoundEvent():
        event.service.resolve(_discovery!.serviceResolver);
      case BonsoirDiscoveryServiceResolvedEvent():
      case BonsoirDiscoveryServiceUpdatedEvent():
        final service = event.service;
        if (service == null) return;
        final id = service.attributes['id'];
        if (id == null || id == _host?.deviceId) return;
        final address = _pickAddress(service.hostAddresses);
        if (address == null) return;
        final isNew = !_peers.containsKey(id);
        _peers[id] = (host: address, port: service.port);
        _deviceByService[service.name] = id;
        if (isNew) _host?.onDeviceReachable(id);
      case BonsoirDiscoveryServiceLostEvent():
        final id = _deviceByService.remove(event.service.name);
        if (id != null) _peers.remove(id);
      default:
        break;
    }
  }

  /// IPv4 first: IPv6 link-local addresses need a zone id to be usable.
  static String? _pickAddress(List<String> addresses) {
    for (final a in addresses) {
      if (InternetAddress.tryParse(a)?.type == InternetAddressType.IPv4) {
        return a;
      }
    }
    for (final a in addresses) {
      final parsed = InternetAddress.tryParse(a);
      if (parsed != null && !parsed.isLinkLocal) return a;
    }
    return null;
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    final address = request.connectionInfo?.remoteAddress.address ?? '';
    if (_isBlocked(address)) {
      return _refuse(response, HttpStatus.tooManyRequests);
    }
    if (_inFlightTotal >= maxInFlight ||
        (_inFlight[address] ?? 0) >= maxInFlightPerAddress) {
      return _refuse(response, HttpStatus.serviceUnavailable);
    }
    _inFlightTotal++;
    _inFlight[address] = (_inFlight[address] ?? 0) + 1;
    try {
      final tag = request.headers.value(_tagHeader);
      final host = _host;
      if (request.method != 'POST' ||
          request.uri.path != '/sync' ||
          tag == null ||
          host == null ||
          !host.acceptsTag(tag)) {
        _strike(address);
        return await _refuse(response, HttpStatus.notFound);
      }
      if (request.contentLength > maxBodyBytes) {
        _strike(address);
        return await _refuse(response, HttpStatus.requestEntityTooLarge);
      }
      final Uint8List? body;
      try {
        body = await _readBody(request).timeout(bodyTimeout);
      } on TimeoutException {
        _strike(address);
        return await _refuse(response, HttpStatus.requestTimeout);
      }
      if (body == null) {
        _strike(address);
        return await _refuse(response, HttpStatus.requestEntityTooLarge);
      }
      response.headers.contentType = ContentType.binary;
      var answered = false;
      await for (final frame in host.handleRequest(tag, body)) {
        answered = true;
        response.add(FrameCodec.encode(frame));
      }
      // No answer: not sealed with the group's key.
      if (!answered) _strike(address);
      await response.close();
    } catch (e) {
      log('LanLink: serving failed: $e');
      try {
        await response.close();
      } catch (_) {}
    } finally {
      _inFlightTotal--;
      final left = (_inFlight[address] ?? 1) - 1;
      if (left <= 0) {
        _inFlight.remove(address);
      } else {
        _inFlight[address] = left;
      }
    }
  }

  static Future<Uint8List?> _readBody(HttpRequest request) async {
    final body = BytesBuilder(copy: false);
    await for (final chunk in request) {
      body.add(chunk);
      if (body.length > maxBodyBytes) return null;
    }
    return body.takeBytes();
  }

  static Future<void> _refuse(HttpResponse response, int status) async {
    try {
      response.statusCode = status;
      response.persistentConnection = false;
      await response.close();
    } catch (_) {}
  }

  bool _isBlocked(String address) {
    final until = _blockedUntil[address];
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _blockedUntil.remove(address);
    return false;
  }

  void _strike(String address) {
    final now = DateTime.now();
    // Many addresses can only mean someone is making them up.
    if (_strikes.length > 1000) _strikes.clear();
    if (_blockedUntil.length > 1000) _blockedUntil.clear();
    final strikes = _strikes.putIfAbsent(address, () => [])
      ..removeWhere((t) => now.difference(t) > strikeWindow)
      ..add(now);
    if (strikes.length >= strikeLimit) {
      _strikes.remove(address);
      _blockedUntil[address] = now.add(blockDuration);
      log('LanLink: blocking $address for ${blockDuration.inSeconds} s');
    }
  }

  @override
  Future<void> stop() async {
    await _discoverySub?.cancel();
    try {
      await _discovery?.stop();
      await _broadcast?.stop();
    } catch (_) {}
    await _server?.close(force: true);
    _server = null;
    _peers.clear();
    _deviceByService.clear();
  }

  @override
  Future<SyncChannel?> open(String deviceId,
      {Duration timeout = const Duration(seconds: 5)}) async {
    final peer = _peers[deviceId];
    if (peer == null) return null;
    return _HttpChannel(peer.host, peer.port, timeout);
  }
}

class _HttpChannel implements SyncChannel {
  final String host;
  final int port;
  final Duration connectTimeout;
  final HttpClient _client = HttpClient();

  _HttpChannel(this.host, this.port, this.connectTimeout) {
    _client.connectionTimeout = connectTimeout;
  }

  @override
  Stream<Uint8List> request(String coupleTag, Uint8List sealedRequest) async* {
    final request = await _client
        .postUrl(Uri(scheme: 'http', host: host, port: port, path: '/sync'));
    request.headers
      ..set(LanLink._tagHeader, coupleTag)
      ..contentType = ContentType.binary
      ..contentLength = sealedRequest.length;
    request.add(sealedRequest);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('status ${response.statusCode}');
    }
    yield* FrameCodec.decode(response);
  }

  @override
  Future<void> close() async => _client.close(force: true);
}
