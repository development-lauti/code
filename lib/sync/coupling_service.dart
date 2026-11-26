import 'dart:async';
import 'dart:convert';
import 'package:lauti/sync/sync_log.dart';
import 'dart:io';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/coupling.dart';
import 'package:lauti/sync/device_ecdh.dart';
import 'package:lauti/sync/invite_code.dart';
import 'package:lauti/sync/set_applier.dart';
import 'package:lauti/sync/set_snapshot.dart';
import 'package:lauti/sync/sync_crypto.dart';
import 'package:lauti/sync/sync_link.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ConflictChoice { overwriteMine, uncouple }

enum PullStatus { updated, upToDate, unreachable, uncoupled, cancelled, failed }

class PullResult {
  final PullStatus status;
  final SetDiff diff;
  const PullResult(this.status, [this.diff = const SetDiff()]);
}

/// What a phone that scanned a couple code is about to receive.
class JoinPreview {
  final InviteCode code;

  /// The group the inviting phone let this phone into.
  final String coupleId;
  final String groupKey;
  final SyncChannel channel;
  final SyncManifest manifest;
  JoinPreview._(
      this.code, this.coupleId, this.groupKey, this.channel, this.manifest);

  /// Name of the set on the inviting phone; empty for its Cards tab.
  String get setName => manifest.setName;
  int get cardCount => manifest.snapshot.cards.length;
}

class SyncException implements Exception {
  final String message;
  const SyncException(this.message);

  /// The inviting phone's user didn't allow joining (or didn't answer).
  bool get isDenied => message == 'denied';
  @override
  String toString() => 'SyncException: $message';
}

/// A couple code shown on this phone that no phone used yet.
class _Invite {
  final String setId;
  final InviteCode code;
  final SyncCrypto crypto;
  final Future<bool> Function(String deviceId) approve;

  /// A join request is waiting for the user's answer.
  bool busy = false;
  _Invite(this.setId, this.code, this.approve)
      : crypto = SyncCrypto.fromBase64(code.token);
}

/// Tells the remaining phones of a group this phone left that they have a
/// new group key. Kept until every one of them got it, since phones only
/// reach each other on the same Wi-Fi.
class _LeaveNotice {
  /// Tag and key of the group that was left.
  final String coupleTag;
  final String groupKey;
  final Map<String, dynamic> payload;

  /// Members that didn't get it yet.
  final Set<String> to;
  final DateTime createdAt;

  _LeaveNotice(
      this.coupleTag, this.groupKey, this.payload, this.to, this.createdAt);

  /// Given up on after this long (the member is probably gone for good).
  static const maxAge = Duration(days: 90);

  bool get isExpired => DateTime.now().difference(createdAt) > maxAge;

  SyncCrypto get crypto => SyncCrypto.fromBase64(groupKey);

  Map<String, dynamic> toJson() => {
        'tag': coupleTag,
        'key': groupKey,
        'payload': payload,
        'to': to.toList(),
        'at': createdAt.millisecondsSinceEpoch,
      };

  static _LeaveNotice? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return _LeaveNotice(
        json['tag'] as String,
        json['key'] as String,
        json['payload'] as Map<String, dynamic>,
        {for (final d in json['to'] as List) d as String},
        DateTime.fromMillisecondsSinceEpoch((json['at'] as num).toInt()),
      );
    } catch (_) {
      return null;
    }
  }
}

/// A version of a coupled set as another phone serves it.
class SyncManifest {
  final int version;
  final List<int> lineage;
  final String setName;
  final SetSnapshot snapshot;
  const SyncManifest(this.version, this.lineage, this.setName, this.snapshot);
}

/// Keeps coupled sets in sync with other phones.
///
/// - **Publishing:** every local edit of a coupled set (noticed through
///   [LautiRepository.changes], debounced) gets a new version datetime that
///   is announced to the coupled phones on the same Wi-Fi.
/// - **Pulling:** [pull] fetches the newest announced version from a phone
///   that has it, downloads the audio it lacks and replaces the set. Music
///   server songs are never sent between phones: each phone downloads them
///   from its own server.
/// - **Serving:** requests from other phones are answered in
///   [handleRequest].
class CouplingService implements SyncHost {
  static CouplingService? _instance;

  /// The app-wide service, set up in `main()` with [install].
  static CouplingService? get instance => _instance;

  static void install(CouplingService? service) => _instance = service;

  final Lauti lauti;
  final List<SyncLink> links;
  @override
  final String deviceId;

  /// Limits the service to some sets. Tests run two "phones" on one
  /// database and give each its own sets.
  final bool Function(String setId) ownsSet;
  final Duration publishDelay;

  /// Whether to download the music server songs and covers of a received
  /// set from this phone's own server. Off in tests (no server).
  final bool prefetchServerFiles;

  /// How long joining waits for the inviting phone to show up on the local
  /// network before giving up.
  final Duration lanDiscoveryWait;

  /// This phone's private key (hex). Needed to hand a new group key to the
  /// remaining phones when this one uncouples, and to receive one. Without
  /// it (tests) groups keep their key.
  final String? privateKey;

  /// How long a joining phone waits for the user of the inviting phone.
  final Duration joinApprovalTimeout;

  final Map<String, SetCoupling> _couplings = {};

  /// New group keys of groups this phone left, for members not reached yet.
  final List<_LeaveNotice> _leaves = [];

  /// `tag|device` of leave notices being delivered right now.
  final Set<String> _delivering = {};

  /// Open couple codes by invite tag. Each one lets one phone ask to join.
  final Map<String, _Invite> _invites = {};

  /// Pending sets whose code a phone was allowed to use; they stay pending
  /// until its `hello` even if the sheet closes.
  final Set<String> _admitted = {};

  /// Groups whose couple code is shown but that no other phone joined yet.
  /// They only live in memory and show nowhere; the first phone that joins
  /// turns one into a coupling.
  final Map<String, SetCoupling> _pending = {};
  final Map<String, SetSnapshot> _served = {};

  /// Version each device last told us it has, per couple tag.
  final Map<String, Map<String, int>> _deviceVersions = {};
  final _joinedController = StreamController<String>.broadcast();
  StreamSubscription<void>? _changesSub;
  Timer? _publishTimer;
  bool _linksStarted = false;
  int _applying = 0;

  /// Pulls in progress per set, so an automatic pull and a manual one
  /// don't run at the same time.
  final Map<String, Future<PullResult>> _pulls = {};

  /// Bumped when a set is coupled or uncoupled, so lists can show the icon.
  final ValueNotifier<int> revision = ValueNotifier(0);

  CouplingService({
    required this.lauti,
    required this.deviceId,
    this.links = const [],
    bool Function(String setId)? ownsSet,
    this.publishDelay = const Duration(seconds: 3),
    this.prefetchServerFiles = true,
    this.lanDiscoveryWait = const Duration(seconds: 4),
    this.privateKey,
    this.joinApprovalTimeout = const Duration(minutes: 2),
  }) : ownsSet = ownsSet ?? ((_) => true);

  /// Set ids of sets a phone just joined via this phone's couple code.
  Stream<String> get joined => _joinedController.stream;

  SetCoupling? couplingFor(String setId) => _couplings[setId];

  bool isCoupled(String setId) => _couplings.containsKey(setId);

  @override
  Set<String> get coupleTags => {
        for (final c in _couplings.values) c.coupleTag,
        for (final c in _pending.values) c.coupleTag,
      };

  @override
  bool acceptsTag(String tag) =>
      _invites.containsKey(tag) || _byTag(tag) != null;

  SetCoupling? _byTag(String tag) {
    for (final c in [..._couplings.values, ..._pending.values]) {
      if (c.coupleTag == tag) return c;
    }
    return null;
  }

  // -- Lifecycle -------------------------------------------------------------

  /// Loads the coupled sets and starts listening for local edits.
  Future<void> load() async {
    final records = await LautiRepository.instance.loadCouplings();
    for (final r in records.where((r) => ownsSet(r.setId))) {
      _couplings[r.setId] = SetCoupling(r);
    }
    _changesSub =
        LautiRepository.instance.changes.listen((_) => _schedulePublish());
    await _loadLeaves();
    revision.value++;
  }

  /// Whether there is anything to exchange with other phones.
  bool get _hasWork => _couplings.isNotEmpty || _leaves.isNotEmpty;

  /// Connects to other phones (if any set is coupled), announces this
  /// phone's versions and publishes edits made while offline.
  Future<void> connect() async {
    if (!_hasWork) return;
    await ensureLinks();
    await _checkLocalChanges();
    for (final c in _couplings.values) {
      unawaited(_announce(c));
      unawaited(_queryReachableHeads(c));
    }
    unawaited(_deliverLeaves(_reachableDevices));
  }

  Future<void> start() async {
    await load();
    await connect();
  }

  Future<void> stop() async {
    _publishTimer?.cancel();
    await _changesSub?.cancel();
    for (final link in links) {
      await link.stop();
    }
    _linksStarted = false;
  }

  /// The app came back to the foreground: look for news from other phones.
  Future<void> refresh() async {
    if (!_hasWork) return;
    await ensureLinks();
    for (final c in _couplings.values) {
      await _queryReachableHeads(c);
    }
    await _deliverLeaves(_reachableDevices);
  }

  Set<String> get _reachableDevices =>
      {for (final l in links) ...l.reachableDevices};

  /// Starts the links (server, discovery). Called early by the join screen
  /// so the local network is searched while the user scans.
  Future<void> ensureLinks() async {
    if (_linksStarted) return;
    _linksStarted = true;
    for (final link in links) {
      try {
        await link.start(this);
      } catch (e) {
        log('CouplingService: ${link.name} failed to start: $e');
      }
    }
  }

  // -- Coupling and uncoupling -----------------------------------------------

  /// Returns a new one-time code another phone scans to join [setId]. For
  /// a set that isn't coupled yet this starts a pending group, which
  /// becomes a coupling once a phone joins.
  ///
  /// When a phone uses the code, [approve] is asked (with that phone's
  /// device id) whether to let it in. Either way the code is used up; ask
  /// for a new one to let another phone join. [closeInvite] withdraws it.
  Future<InviteCode> couple(String setId,
      {required Future<bool> Function(String deviceId) approve}) async {
    var coupling = _couplings[setId] ?? _pending[setId];
    if (coupling == null) {
      final version = _newVersion(0);
      final snapshot = await _snapshotOf(setId);
      final record = CouplingRecord(
        setId: setId,
        coupleId: SyncCrypto.randomBase64(16),
        groupKey: base64Url.encode(SyncCrypto.randomBytes(32)),
        baseVersion: version,
        baseSignature: snapshot.signature,
        ownContentPending: true,
        lineage: [version],
        createdAt: DateTime.now(),
      );
      coupling = _pending[setId] = SetCoupling(record);
    }
    await ensureLinks();
    final code = InviteCode(
      token: base64Url.encode(SyncCrypto.randomBytes(32)),
      hostDeviceId: deviceId,
      setName: setId,
    );
    _invites[code.inviteTag] = _Invite(setId, code, approve);
    return code;
  }

  /// Codes that can still be used, newest last.
  @visibleForTesting
  List<InviteCode> get openInvites => [for (final i in _invites.values) i.code];

  /// The couple sheet showing [code] closed: the code stops working. A set
  /// no phone was let into stays uncoupled.
  Future<void> closeInvite(InviteCode code) async {
    final setId = _invites.remove(code.inviteTag)?.setId ?? code.setName;
    if (_invites.values.any((i) => i.setId == setId)) return;
    if (_admitted.contains(setId)) return;
    _pending.remove(setId);
  }

  /// A phone joined the pending group of [c]: it is a coupling now.
  Future<void> _confirmPending(SetCoupling c) async {
    if (_pending[c.setId] != c) return;
    _pending.remove(c.setId);
    _admitted.remove(c.setId);
    _couplings[c.setId] = c;
    await LautiRepository.instance.saveCoupling(c.record);
    revision.value++;
    unawaited(_announce(c));
  }

  /// Leaves the group of [setId]. The remaining phones get a new group key
  /// from this phone, so the old key (and anything that leaked with it)
  /// stops working.
  Future<void> uncouple(String setId) async {
    _pending.remove(setId);
    _admitted.remove(setId);
    _invites.removeWhere((_, i) => i.setId == setId);
    final coupling = _couplings.remove(setId);
    if (coupling == null) return;
    _served.remove(setId);
    await LautiRepository.instance.deleteCoupling(setId);
    revision.value++;
    try {
      await _handOverNewKey(coupling);
    } catch (e) {
      log('CouplingService: handing over a new key failed: $e');
    }
    _deviceVersions.remove(coupling.coupleTag);
  }

  /// Tells the other members that this phone left, with a new group id and
  /// key sealed for each of them alone. Members not on this Wi-Fi now get
  /// it when they show up ([_deliverLeaves]).
  Future<void> _handOverNewKey(SetCoupling c) async {
    final others = c.members.where((m) => m != deviceId);
    if (privateKey == null || others.isEmpty) return;
    final rekey = _sealNewKey(others, SyncCrypto.randomBase64(16),
        base64Url.encode(SyncCrypto.randomBytes(32)));
    await _queueKeyNotice(c.coupleTag, c.groupKey,
        {'device': deviceId, 'left': true, 'rekey': rekey});
  }

  /// The group id and key sealed for each of [members] alone.
  Map<String, String> _sealNewKey(
          Iterable<String> members, String coupleId, String groupKey) =>
      {
        for (final m in members)
          if (_pairCrypto(m) case final pair?)
            m: pair.sealJson({'coupleId': coupleId, 'groupKey': groupKey}),
      };

  /// Keeps [payload] (with a `rekey` map) for the old group [tag]/[key]
  /// until every phone it names got it, and hands it to those here now.
  Future<void> _queueKeyNotice(
      String tag, String key, Map<String, dynamic> payload) async {
    final to = (payload['rekey'] as Map).keys.cast<String>().toSet();
    if (to.isEmpty) return;
    _leaves.add(_LeaveNotice(tag, key, payload, to, DateTime.now()));
    await _saveLeaves();
    await ensureLinks();
    await _deliverLeaves(_reachableDevices);
  }

  /// Hands pending leave notices to those of [devices] still waiting for
  /// one.
  Future<void> _deliverLeaves(Set<String> devices) async {
    if (_leaves.isEmpty) return;
    var changed = false;
    for (final notice in List.of(_leaves)) {
      final due = devices.where(notice.to.contains).toList();
      await Future.wait([
        for (final device in due)
          _deliverLeave(notice, device).then((ok) {
            if (ok && notice.to.remove(device)) changed = true;
          }),
      ]);
    }
    final before = _leaves.length;
    _leaves.removeWhere((n) => n.to.isEmpty || n.isExpired);
    if (changed || _leaves.length != before) await _saveLeaves();
  }

  Future<bool> _deliverLeave(_LeaveNotice notice, String device) async {
    final key = '${notice.coupleTag}|$device';
    if (!_delivering.add(key)) return false;
    try {
      final channel = await _openTo(device);
      if (channel == null) return false;
      try {
        await _send(channel, notice.coupleTag, notice.crypto,
            {'op': 'announce', ...notice.payload});
        log('CouplingService: new group key handed to ${_short(device)}');
        return true;
      } catch (e) {
        log('CouplingService: new key for ${_short(device)} not delivered: $e');
        return false;
      } finally {
        await channel.close();
      }
    } finally {
      _delivering.remove(key);
    }
  }

  String get _leavesPrefsKey => 'lauti.sync.pending_leaves.$deviceId';

  Future<void> _loadLeaves() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_leavesPrefsKey);
      if (raw == null) return;
      _leaves
        ..clear()
        ..addAll([
          for (final j in jsonDecode(raw) as List)
            if (_LeaveNotice.fromJson(j) case final n? when !n.isExpired) n
        ]);
    } catch (e) {
      log('CouplingService: could not load pending leaves: $e');
    }
  }

  Future<void> _saveLeaves() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_leaves.isEmpty) {
        await prefs.remove(_leavesPrefsKey);
      } else {
        await prefs.setString(_leavesPrefsKey,
            jsonEncode([for (final n in _leaves) n.toJson()]));
      }
    } catch (e) {
      log('CouplingService: could not save pending leaves: $e');
    }
  }

  /// Members of groups this phone left that haven't got the new key yet.
  @visibleForTesting
  Set<String> get pendingLeaveDevices => {for (final n in _leaves) ...n.to};

  /// Cipher only this phone and [device] can use, from their keypairs.
  SyncCrypto? _pairCrypto(String device) {
    final key = privateKey;
    if (key == null) return null;
    try {
      final secret = sharedSecret(key, device);
      return SyncCrypto(Uint8List.fromList(crypto.sha256
          .convert([...utf8.encode('lauti-rekey:'), ...secret]).bytes));
    } catch (_) {
      return null;
    }
  }

  static bool _isGroupKey(Object? key) {
    if (key is! String) return false;
    try {
      return base64Url.decode(key).length == 32;
    } catch (_) {
      return false;
    }
  }

  // -- Joining ---------------------------------------------------------------

  /// Connects to the phone that showed [code], asks to be let in (its user
  /// confirms) and fetches what it shares. Throws [SyncException] when that
  /// phone can't be reached, the code is no longer valid, or joining was
  /// refused ([SyncException.isDenied]).
  Future<JoinPreview> fetchForJoin(InviteCode code) async {
    await ensureLinks();
    final channel = await _openTo(code.hostDeviceId, waitForLan: true);
    if (channel == null) throw const SyncException('unreachable');
    try {
      final grant = await _send(channel, code.inviteTag,
          SyncCrypto.fromBase64(code.token), {'op': 'join', 'device': deviceId},
          timeout: joinApprovalTimeout + const Duration(seconds: 15));
      final coupleId = grant['coupleId'];
      final groupKey = grant['groupKey'];
      if (coupleId is! String || coupleId.isEmpty || !_isGroupKey(groupKey)) {
        throw const SyncException('bad grant');
      }
      final manifest = await _fetchManifest(channel,
          SyncCrypto.coupleTag(coupleId), SyncCrypto.fromBase64(groupKey));
      return JoinPreview._(code, coupleId, groupKey, channel, manifest);
    } catch (e) {
      await channel.close();
      rethrow;
    }
  }

  /// Receives [preview]'s set into [targetSetId] (replacing its cards) and
  /// couples it. [onProgress] reports downloaded bytes of the total.
  Future<SetDiff> completeJoin(
    JoinPreview preview,
    String targetSetId, {
    void Function(int done, int total)? onProgress,
  }) async {
    final code = preview.code;
    final tag = SyncCrypto.coupleTag(preview.coupleId);
    final crypto = SyncCrypto.fromBase64(preview.groupKey);
    try {
      final previous = _couplings[targetSetId];
      if (previous != null && previous.coupleId != preview.coupleId) {
        await uncouple(targetSetId);
      }
      final diff = await _receive(preview.channel, tag, crypto, targetSetId,
          preview.manifest, onProgress);
      final local = await _snapshotOf(targetSetId);
      final record = CouplingRecord(
        setId: targetSetId,
        coupleId: preview.coupleId,
        groupKey: preview.groupKey,
        members: [code.hostDeviceId],
        baseVersion: preview.manifest.version,
        baseSignature: local.signature,
        lineage: preview.manifest.lineage,
        createdAt: DateTime.now(),
      );
      await LautiRepository.instance.saveCoupling(record);
      final coupling = _couplings[targetSetId] = SetCoupling(record);
      revision.value++;
      await ensureLinks();
      await _send(preview.channel, tag, crypto, {'op': 'hello'});
      unawaited(_announce(coupling));
      // Learns the other members on this Wi-Fi (their answers name them).
      unawaited(_queryReachableHeads(coupling));
      _schedulePublish();
      return diff;
    } finally {
      await preview.channel.close();
    }
  }

  // -- Pulling ---------------------------------------------------------------

  /// Brings [setId] to the newest version any coupled phone has. When that
  /// version would drop changes made here, [onConflict] decides.
  Future<PullResult> pull(
    String setId, {
    required Future<ConflictChoice?> Function() onConflict,
    void Function(int done, int total)? onProgress,
  }) async {
    final running = _pulls[setId];
    if (running != null) await running;
    final pull = _pull(setId, onConflict: onConflict, onProgress: onProgress);
    _pulls[setId] = pull;
    try {
      return await pull;
    } finally {
      if (identical(_pulls[setId], pull)) _pulls.remove(setId);
    }
  }

  Future<PullResult> _pull(
    String setId, {
    required Future<ConflictChoice?> Function() onConflict,
    void Function(int done, int total)? onProgress,
  }) async {
    final coupling = _couplings[setId];
    if (coupling == null) return const PullResult(PullStatus.failed);
    await ensureLinks();
    log('pull $setId: asking reachable phones');
    await _queryReachableHeads(coupling);
    log('pull $setId: base ${coupling.baseVersion}, head '
        '${coupling.headVersion} by ${_short(coupling.headAuthor)}');
    if (!coupling.isRemoteAhead) {
      await _checkLocalChanges();
      return const PullResult(PullStatus.upToDate);
    }

    final candidates = _candidatesFor(coupling);
    for (final device in candidates) {
      log('pull $setId: connecting to ${_short(device)}');
      final channel = await _openTo(device);
      if (channel == null) {
        log('pull $setId: ${_short(device)} not reachable');
        continue;
      }
      try {
        final manifest =
            await _fetchManifest(channel, coupling.coupleTag, coupling.crypto);
        log('pull $setId: manifest ${manifest.version}, '
            '${manifest.snapshot.files.length} files');
        if (manifest.version < coupling.headVersion) continue;
        final remoteContent = manifest.snapshot.signature;
        final SetDiff diff;
        if (remoteContent == coupling.baseSignature) {
          // Same cards (e.g. an older app version announced new songs):
          // nothing to fetch. Local edits made meanwhile stay and are
          // published afterwards.
          diff = const SetDiff();
        } else {
          if (coupling.wouldLoseLocalChanges(
              manifest.lineage, remoteContent)) {
            final choice = await onConflict();
            if (choice == null) return const PullResult(PullStatus.cancelled);
            if (choice == ConflictChoice.uncouple) {
              await uncouple(setId);
              return const PullResult(PullStatus.uncoupled);
            }
          }
          diff = await _receive(channel, coupling.coupleTag, coupling.crypto,
              setId, manifest, onProgress);
        }
        final local = await _snapshotOf(setId);
        coupling.settle(
          manifest.version,
          manifest.lineage,
          signature: remoteContent == coupling.baseSignature
              ? coupling.baseSignature
              : local.signature,
          ownContentPending: false,
        );
        coupling.updateSignature(local.signature);
        await LautiRepository.instance.saveCoupling(coupling.record);
        // Other phones may now fetch this version from here too, and edits
        // of this phone go out as the next version.
        unawaited(_announce(coupling));
        _schedulePublish();
        log('pull $setId: done');
        return PullResult(PullStatus.updated, diff);
      } on SyncException catch (e) {
        log('CouplingService: pull from $device failed: $e');
      } finally {
        await channel.close();
      }
    }
    return const PullResult(PullStatus.unreachable);
  }

  static String _short(String device) =>
      device.length > 8 ? device.substring(0, 8) : device;

  List<String> _candidatesFor(SetCoupling c) {
    final versions = _deviceVersions[c.coupleTag] ?? const {};
    final reachable = _reachableDevices;
    final withHead = versions.entries
        .where((e) => e.value >= c.headVersion)
        .map((e) => e.key)
        .toList()
      ..sort((a, b) =>
          (reachable.contains(a) ? 0 : 1) - (reachable.contains(b) ? 0 : 1));
    return {...withHead, if (c.headAuthor.isNotEmpty) c.headAuthor}
        .where((d) => d != deviceId)
        .toList();
  }

  Future<SyncManifest> _fetchManifest(
      SyncChannel channel, String tag, SyncCrypto crypto) async {
    final response = await _send(channel, tag, crypto, {'op': 'manifest'});
    try {
      return SyncManifest(
        (response['version'] as num).toInt(),
        [for (final v in response['lineage'] as List) (v as num).toInt()],
        response['setName'] as String? ?? '',
        SetSnapshot.fromJson(response['snapshot'] as Map<String, dynamic>),
      );
    } catch (e) {
      throw SyncException('bad manifest: $e');
    }
  }

  /// Downloads the files [manifest] needs and writes it into [targetSetId].
  Future<SetDiff> _receive(
    SyncChannel channel,
    String tag,
    SyncCrypto crypto,
    String targetSetId,
    SyncManifest manifest,
    void Function(int done, int total)? onProgress,
  ) async {
    final watch = Stopwatch()..start();
    final set = lauti.getOrCreateSet(targetSetId);
    final diff = SetDiff.between(await SetSnapshot.fromSet(set), manifest.snapshot);
    final missing = await BlobStore.missingFiles(manifest.snapshot);
    final total = missing.values.fold<int>(0, (sum, f) => sum + f.size);
    log('receive: ${missing.length} files ($total bytes) missing, '
        'checked in ${watch.elapsedMilliseconds} ms');
    var done = 0;
    onProgress?.call(0, total);

    final staging = await _stagingDir();
    final staged = <String, File>{};
    _applying++;
    try {
      for (final file in missing.values) {
        final target = File('${staging.path}/${file.sha256}');
        final ok = await _download(channel, tag, crypto, file, target, (n) {
          done += n;
          onProgress?.call(done, total);
        });
        if (ok) staged[file.sha256] = target;
      }
      log('receive: downloaded after ${watch.elapsedMilliseconds} ms');
      await SetApplier.apply(lauti, targetSetId, manifest.snapshot, staged);
      log('receive: applied after ${watch.elapsedMilliseconds} ms');
      if (prefetchServerFiles) {
        unawaited(SetApplier.downloadFromServer(set));
      }
    } finally {
      _applying--;
      try {
        await staging.delete(recursive: true);
      } catch (_) {}
    }
    return diff.withFiles(staged.length);
  }

  Future<bool> _download(SyncChannel channel, String tag, SyncCrypto crypto,
      SnapshotFile file, File target, void Function(int bytes) onBytes) async {
    final request = crypto.seal(
        utf8.encode(jsonEncode({'op': 'file', 'sha256': file.sha256})));
    final sink = target.openWrite();
    final hashOut = _DigestSink();
    final hashIn = _sha256Chunked(hashOut);
    var first = true;
    var ok = false;
    try {
      await for (final frame
          in channel.request(tag, request).timeout(_responseTimeout)) {
        final plain = crypto.open(frame);
        if (plain == null) throw const SyncException('bad frame');
        if (first) {
          first = false;
          final header = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
          if (header['ok'] != true) return false;
          continue;
        }
        sink.add(plain);
        hashIn.add(plain);
        onBytes(plain.length);
        // Buffered frames arrive back to back as microtasks; let the UI
        // (same thread on Android) handle input in between.
        await Future<void>.delayed(Duration.zero);
      }
      hashIn.close();
      ok = hashOut.value.toString() == file.sha256;
      log('received ${file.sha256.substring(0, 8)}: ${ok ? 'ok' : 'bad hash'}');
      return ok;
    } on TimeoutException {
      throw const SyncException('file transfer stalled');
    } finally {
      await sink.close();
      if (!ok && await target.exists()) await target.delete();
    }
  }

  Future<Directory> _stagingDir() async {
    final base = await BlobStore.directory();
    final dir = Directory(
        '${base.parent.path}/sync_staging_${DateTime.now().microsecondsSinceEpoch}');
    await dir.create(recursive: true);
    return dir;
  }

  // -- Publishing ------------------------------------------------------------

  void _schedulePublish() {
    if (_couplings.isEmpty) return;
    _publishTimer?.cancel();
    _publishTimer = Timer(publishDelay, () => unawaited(_checkLocalChanges()));
  }

  /// Recomputes the signatures of coupled sets and announces a new version
  /// for every set that was edited here.
  Future<void> _checkLocalChanges() async {
    if (_applying > 0) {
      _schedulePublish();
      return;
    }
    for (final c in List.of(_couplings.values)) {
      try {
        final snapshot = await _snapshotOf(c.setId);
        c.updateSignature(snapshot.signature);
        if (c.isRemoteAhead) {
          // A version with the same content is taken without asking;
          // content waits for the user to pull.
          if (c.isHeadSameContent) _autoPull(c.setId);
        } else if (c.isDirty) {
          await _publish(c);
        }
      } catch (e) {
        log('CouplingService: checking ${c.setId} failed: $e');
      }
    }
  }

  /// Flushes pending debounce work; used by tests.
  @visibleForTesting
  Future<void> checkNow() async {
    _publishTimer?.cancel();
    await _checkLocalChanges();
  }

  Future<void> _publish(SetCoupling c) async {
    final version = _newVersion(max(c.baseVersion, c.headVersion));
    c.settle(
      version,
      [version, ...c.lineage],
      signature: c.currentSignature,
      ownContentPending: c.ownContentPending || c.isDirty,
    );
    _served.remove(c.setId);
    if (_pending.containsKey(c.setId)) return;
    await LautiRepository.instance.saveCoupling(c.record);
    await _announce(c);
  }

  Map<String, dynamic> _announcement(SetCoupling c) => {
        'device': deviceId,
        'version': c.baseVersion,
        'lineage': c.lineage,
        'content': c.baseSignature,
      };

  /// Takes a version with the same content, in the background.
  void _autoPull(String setId) {
    if (_pulls.containsKey(setId)) return;
    unawaited(pull(setId, onConflict: () async => null).catchError(
        (Object e) {
      log('CouplingService: background pull of $setId failed: $e');
      return const PullResult(PullStatus.failed);
    }));
  }

  /// Tells the phones on this Wi-Fi which version this phone has. Phones
  /// that show up later ask for it ([onDeviceReachable]).
  Future<void> _announce(SetCoupling c) async {
    final payload = _announcement(c);
    try {
      await Future.wait([
        for (final link in links)
          for (final device in link.reachableDevices)
            _announceDirect(link, device, c, payload),
      ]).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      log('CouplingService: announcing ${c.setId} timed out');
    }
  }

  Future<void> _announceDirect(SyncLink link, String device, SetCoupling c,
      Map<String, dynamic> payload) async {
    final channel = await link.open(device, timeout: const Duration(seconds: 5));
    if (channel == null) return;
    try {
      await _send(channel, c.coupleTag, c.crypto, {'op': 'announce', ...payload});
    } catch (_) {
      // Phones not in this group answer with an empty response.
    } finally {
      await channel.close();
    }
  }

  int _newVersion(int after) =>
      max(DateTime.now().toUtc().millisecondsSinceEpoch, after + 1);

  Future<SetSnapshot> _snapshotOf(String setId) =>
      SetSnapshot.fromSet(lauti.getOrCreateSet(setId));

  // -- Announcements from other phones ---------------------------------------

  @override
  void onAnnouncement(String coupleTag, String sealed, String fromDevice) {
    final c = _byTag(coupleTag);
    if (c == null) return;
    final payload = c.crypto.openJson(sealed);
    if (payload != null) _noteHead(c, payload, fromDevice);
  }

  void _noteHead(SetCoupling c, Map<String, dynamic> payload, String from) {
    try {
      final device = payload['device'] as String? ?? from;
      if (device == deviceId || device.isEmpty) return;
      if (payload['left'] == true) {
        _onLeft(c, device, payload['rekey']);
        return;
      }
      if (payload['moved'] == true) {
        _onMoved(c, device, payload);
        return;
      }
      if (c.addMember(device)) _saveIfCoupled(c);
      final version = (payload['version'] as num).toInt();
      final lineage = [
        for (final v in payload['lineage'] as List? ?? const []) (v as num).toInt()
      ];
      final known = _deviceVersions.putIfAbsent(c.coupleTag, () => {});
      known[device] = max(known[device] ?? 0, version);
      if (c.noteAnnouncement(
          version, lineage, device, payload['content'] as String?)) {
        unawaited(LautiRepository.instance.saveCoupling(c.record));
        if (c.isHeadSameContent) _autoPull(c.setId);
      }
    } catch (e) {
      log('CouplingService: bad announcement: $e');
    }
  }

  void _saveIfCoupled(SetCoupling c) {
    if (identical(_couplings[c.setId], c)) {
      unawaited(LautiRepository.instance.saveCoupling(c.record));
    }
  }

  /// [device] uncoupled. If it was a member and sealed a new group key for
  /// this phone, the group moves to that key.
  void _onLeft(SetCoupling c, String device, Object? rekey) {
    _deviceVersions[c.coupleTag]?.remove(device);
    if (!c.removeMember(device)) return;
    if (!_adoptNewKey(c, device, rekey, gone: device)) _saveIfCoupled(c);
  }

  /// Member [from] moved to a new group key after [payload]'s `gone` phone
  /// left, and passes it on because that phone didn't know this one.
  void _onMoved(SetCoupling c, String from, Map<String, dynamic> payload) {
    if (!c.members.contains(from)) return;
    final gone = payload['gone'] is String ? payload['gone'] as String : null;
    if (gone != null && gone != deviceId) {
      _deviceVersions[c.coupleTag]?.remove(gone);
      c.removeMember(gone);
    }
    if (!_adoptNewKey(c, from, payload['rekey'], gone: gone)) {
      _saveIfCoupled(c);
    }
  }

  /// Moves [c] to the group id and key [from] sealed for this phone in
  /// [rekey], after [gone] left. Members [rekey] doesn't name get it from
  /// here, so a phone the leaving one never met isn't left behind on the
  /// old key.
  bool _adoptNewKey(SetCoupling c, String from, Object? rekey,
      {String? gone}) {
    final sealed = rekey is Map ? rekey[deviceId] : null;
    final grant = sealed is String ? _pairCrypto(from)?.openJson(sealed) : null;
    final newId = grant?['coupleId'];
    final newKey = grant?['groupKey'];
    if (newId is! String || newId.isEmpty || !_isGroupKey(newKey) ||
        !identical(_couplings[c.setId], c)) {
      return false;
    }
    final oldTag = c.coupleTag;
    final oldKey = c.groupKey;
    c.rekey(newId, newKey as String);
    final versions = _deviceVersions.remove(oldTag);
    if (versions != null) _deviceVersions[c.coupleTag] = versions;
    log('CouplingService: ${c.setId} moved to a new group key '
        '(from ${_short(from)})');
    final covered = (rekey as Map).keys.toSet();
    final uncovered = c.members
        .where((m) =>
            m != deviceId && m != from && m != gone && !covered.contains(m));
    final forward = _sealNewKey(uncovered, newId, newKey);
    unawaited(() async {
      await LautiRepository.instance.saveCoupling(c.record);
      if (forward.isNotEmpty) {
        await _queueKeyNotice(oldTag, oldKey, {
          'device': deviceId,
          'moved': true,
          if (gone != null) 'gone': gone,
          'rekey': forward,
        });
      }
      await _announce(c);
    }());
    return true;
  }

  @override
  void onDeviceReachable(String device) {
    for (final c in _couplings.values) {
      unawaited(_queryHead(c, device));
    }
    unawaited(_deliverLeaves({device}));
  }

  Future<void> _queryReachableHeads(SetCoupling c) async {
    await Future.wait([for (final d in _reachableDevices) _queryHead(c, d)]);
  }

  Future<void> _queryHead(SetCoupling c, String device) async {
    final channel = await _openTo(device);
    if (channel == null) return;
    try {
      final head = await _send(channel, c.coupleTag, c.crypto,
          {'op': 'head', ..._announcement(c)});
      _noteHead(c, head, device);
    } catch (_) {
      // Not in this group.
    } finally {
      await channel.close();
    }
  }

  // -- Serving requests ------------------------------------------------------

  @override
  Stream<Uint8List> handleRequest(String coupleTag, Uint8List sealed) async* {
    final invite = _invites[coupleTag];
    if (invite != null) {
      yield* _handleJoin(invite, sealed);
      return;
    }
    final c = _byTag(coupleTag);
    if (c == null) return;
    // Answer with the key the request came with, even if handling it moves
    // the group to a new key (a `left` announcement).
    final groupCrypto = c.crypto;
    final request = _openRequest(groupCrypto, sealed);
    if (request == null) return;
    Uint8List reply(Map<String, dynamic> json) =>
        groupCrypto.seal(utf8.encode(jsonEncode(json)));

    if (request['op'] != 'file') log('serving ${request['op']} of ${c.setId}');
    switch (request['op']) {
      case 'head':
        _noteHead(c, request, '');
        yield reply({'ok': true, ..._announcement(c)});
      case 'announce':
        _noteHead(c, request, '');
        yield reply({'ok': true});
      case 'hello':
        await _confirmPending(c);
        _joinedController.add(c.setId);
        yield reply({'ok': true});
      case 'manifest':
        // Serve what is on this phone right now, under a version that
        // describes exactly that.
        final snapshot = await _snapshotOf(c.setId);
        c.updateSignature(snapshot.signature);
        if (c.isDirty && c.isRemoteAhead) {
          yield reply({'ok': false, 'error': 'conflict'});
          return;
        }
        if (c.isDirty) {
          await _publish(c);
        }
        _served[c.setId] = snapshot;
        yield reply({
          'ok': true,
          'version': c.baseVersion,
          'lineage': c.lineage,
          'setName': c.setId,
          'snapshot': snapshot.toJson(),
        });
      case 'file':
        final sha = request['sha256'];
        final path = _served[c.setId]?.filePaths[sha];
        final file = path == null ? null : File(path);
        if (file == null || !await file.exists()) {
          yield reply({'ok': false, 'error': 'unknown file'});
          return;
        }
        yield reply({'ok': true, 'size': await file.length()});
        await for (final chunk in _chunks(file)) {
          yield groupCrypto.seal(chunk);
          await Future<void>.delayed(Duration.zero);
        }
      default:
        yield reply({'ok': false, 'error': 'unknown op'});
    }
  }

  static Map<String, dynamic>? _openRequest(SyncCrypto crypto, Uint8List sealed) {
    try {
      final plain = crypto.open(sealed);
      if (plain == null) return null;
      final json = jsonDecode(utf8.decode(plain));
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// A phone used one of this phone's couple codes. Asks the user, uses up
  /// the code and, if allowed, hands out the group's id and key.
  Stream<Uint8List> _handleJoin(_Invite invite, Uint8List sealed) async* {
    final request = _openRequest(invite.crypto, sealed);
    if (request == null || request['op'] != 'join') return;
    Uint8List reply(Map<String, dynamic> json) =>
        invite.crypto.seal(utf8.encode(jsonEncode(json)));
    final device = request['device'];
    if (device is! String || device.isEmpty || device == deviceId) {
      yield reply({'ok': false, 'error': 'bad request'});
      return;
    }
    if (invite.busy) {
      yield reply({'ok': false, 'error': 'busy'});
      return;
    }
    invite.busy = true;
    log('join request for ${invite.setId} from ${_short(device)}');
    bool allowed;
    try {
      allowed = await invite.approve(device).timeout(joinApprovalTimeout);
    } catch (_) {
      allowed = false;
    }
    final stillOpen = identical(_invites.remove(invite.code.inviteTag), invite);
    final c = _couplings[invite.setId] ?? _pending[invite.setId];
    if (!allowed || !stillOpen || c == null) {
      yield reply({'ok': false, 'error': 'denied'});
      return;
    }
    if (identical(_pending[invite.setId], c)) _admitted.add(invite.setId);
    if (c.addMember(device)) _saveIfCoupled(c);
    yield reply({'ok': true, 'coupleId': c.coupleId, 'groupKey': c.groupKey});
  }

  static Stream<List<int>> _chunks(File file) async* {
    const chunkSize = 60 * 1024;
    final buffer = BytesBuilder(copy: false);
    await for (final data in file.openRead()) {
      buffer.add(data);
      while (buffer.length >= chunkSize) {
        final bytes = buffer.takeBytes();
        yield Uint8List.sublistView(bytes, 0, chunkSize);
        buffer.add(Uint8List.sublistView(bytes, chunkSize));
      }
    }
    if (buffer.isNotEmpty) yield buffer.takeBytes();
  }

  // -- Channels --------------------------------------------------------------

  /// A channel to [device] if it is on the same Wi-Fi. With [waitForLan],
  /// waits [lanDiscoveryWait] for it to be discovered.
  Future<SyncChannel?> _openTo(String device, {bool waitForLan = false}) async {
    for (final link in links) {
      if (link.reachableDevices.contains(device)) {
        final channel = await link.open(device);
        if (channel != null) return channel;
      }
    }
    if (waitForLan) {
      // Discovery on the local network takes a moment after start.
      final deadline = DateTime.now().add(lanDiscoveryWait);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        for (final link in links) {
          if (link.reachableDevices.contains(device)) {
            final channel = await link.open(device);
            if (channel != null) return channel;
          }
        }
      }
    }
    return null;
  }

  /// Sends a JSON request and returns the JSON response; throws
  /// [SyncException] for errors and empty responses.
  /// Longest wait for the next frame of a response before giving up.
  static const _responseTimeout = Duration(seconds: 30);

  Future<Map<String, dynamic>> _send(SyncChannel channel, String tag,
      SyncCrypto crypto, Map<String, dynamic> request,
      {Duration timeout = _responseTimeout}) async {
    final sealed = crypto.seal(utf8.encode(jsonEncode(request)));
    Map<String, dynamic>? response;
    try {
      await for (final frame in channel.request(tag, sealed).timeout(timeout)) {
        final plain = crypto.open(frame);
        if (plain == null) throw const SyncException('bad frame');
        response ??= jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      }
    } on SyncException {
      rethrow;
    } catch (e) {
      throw SyncException('request failed: $e');
    }
    if (response == null) throw const SyncException('no response');
    if (response['ok'] != true) {
      throw SyncException(response['error'] as String? ?? 'refused');
    }
    return response;
  }
}

class _DigestSink implements Sink<crypto.Digest> {
  late crypto.Digest value;
  @override
  void add(crypto.Digest data) => value = data;
  @override
  void close() {}
}

ByteConversionSink _sha256Chunked(Sink<crypto.Digest> out) =>
    crypto.sha256.startChunkedConversion(out);
