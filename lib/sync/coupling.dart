import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/sync_crypto.dart';

enum CouplingState {
  /// Same version as the newest one any coupled phone announced.
  upToDate,

  /// Edited here; the new version is about to be announced.
  localChanges,

  /// Another phone announced a newer version that can be pulled cleanly.
  changesAvailable,

  /// Another phone announced content that doesn't build on this phone's,
  /// while this phone has content changes of its own (unpublished, or
  /// published but never pulled by that phone). Pulling asks whether to
  /// overwrite them.
  conflict,
}

/// A set shared with other phones. Holds the version bookkeeping; the sync
/// work itself is done by `CouplingService`.
///
/// The *content* signature (cards, playlists, items) is tracked; a change
/// is published as a new version. Music server songs aren't part of it:
/// every phone downloads those from its own server.
class SetCoupling {
  CouplingRecord _record;

  /// Signature of the set as it is now on this phone.
  String _currentSignature;

  /// Versions the newest announced version was built on, and its content
  /// signature, if known.
  List<int> _headLineage = const [];
  String? _headContent;

  final List<void Function()> _onModify = [];

  SetCoupling(this._record)
      : _currentSignature = _record.baseSignature;

  CouplingRecord get record => _record;
  String get setId => _record.setId;
  String get coupleId => _record.coupleId;
  String get groupKey => _record.groupKey;
  String get coupleTag => _coupleTag;
  SyncCrypto get crypto => _crypto;
  late String _coupleTag = SyncCrypto.coupleTag(_record.coupleId);
  late SyncCrypto _crypto = SyncCrypto.fromBase64(_record.groupKey);
  List<String> get members => _record.members;

  int get baseVersion => _record.baseVersion;
  String get baseSignature => _record.baseSignature;
  List<int> get lineage => _record.lineage;
  int get headVersion => _record.headVersion;
  String get headAuthor => _record.headAuthor;
  String get currentSignature => _currentSignature;
  bool get ownContentPending => _record.ownContentPending;

  /// Content edited here since the last publish or pull.
  bool get isDirty => _currentSignature != _record.baseSignature;

  bool get isRemoteAhead => _record.headVersion > _record.baseVersion;

  /// Whether the newest announced version has the same content as this
  /// phone's, so taking it needs no transfer and can't lose anything.
  bool get isHeadSameContent =>
      isRemoteAhead && _headContent == _record.baseSignature;

  CouplingState get state {
    if (isRemoteAhead) {
      if (isHeadSameContent) return CouplingState.changesAvailable;
      final buildsOnMine = _headLineage.isEmpty ||
          _headLineage.contains(_record.baseVersion);
      return isDirty || (!buildsOnMine && ownContentPending)
          ? CouplingState.conflict
          : CouplingState.changesAvailable;
    }
    return isDirty
        ? CouplingState.localChanges
        : CouplingState.upToDate;
  }

  /// Whether pulling a version with [remoteLineage] and content
  /// [remoteSignature] would drop content changes made on this phone.
  bool wouldLoseLocalChanges(List<int> remoteLineage, String remoteSignature) {
    if (remoteSignature == _record.baseSignature) return false;
    return isDirty ||
        (!remoteLineage.contains(_record.baseVersion) && ownContentPending);
  }

  void updateSignature(String content) {
    if (content == _currentSignature) return;
    _currentSignature = content;
    _notify();
  }

  /// Records another phone's announcement. Returns whether it was newer
  /// than anything seen before.
  bool noteAnnouncement(
      int version, List<int> lineage, String author, String? content) {
    if (version <= _record.headVersion || version <= _record.baseVersion) {
      return false;
    }
    _record = _copy(headVersion: version, headAuthor: author);
    _headLineage = lineage;
    _headContent = content;
    _notify();
    return true;
  }

  /// This phone now has [version] (published or pulled) whose content has
  /// [signature].
  void settle(
    int version,
    List<int> lineage, {
    required String signature,
    required bool ownContentPending,
  }) {
    _record = _copy(
      baseVersion: version,
      lineage: lineage.take(50).toList(),
      baseSignature: signature,
      ownContentPending: ownContentPending,
    );
    _notify();
  }

  /// Adds [device] to the known members; returns whether it was new.
  bool addMember(String device) {
    if (device.isEmpty || _record.members.contains(device)) return false;
    _record = _copy(members: [..._record.members, device]);
    return true;
  }

  /// Removes [device] from the known members; returns whether it was one.
  bool removeMember(String device) {
    if (!_record.members.contains(device)) return false;
    _record = _copy(
        members: [for (final m in _record.members) if (m != device) m]);
    return true;
  }

  /// The group got a new id and key (a phone left).
  void rekey(String coupleId, String groupKey) {
    _record = _copy(coupleId: coupleId, groupKey: groupKey);
    _coupleTag = SyncCrypto.coupleTag(coupleId);
    _crypto = SyncCrypto.fromBase64(groupKey);
    _notify();
  }

  void onModify(void Function() callback) => _onModify.add(callback);
  void offModify(void Function() callback) => _onModify.remove(callback);

  void _notify() {
    for (final cb in List.of(_onModify)) {
      cb();
    }
  }

  CouplingRecord _copy({
    String? coupleId,
    String? groupKey,
    List<String>? members,
    int? baseVersion,
    List<int>? lineage,
    String? baseSignature,
    bool? ownContentPending,
    int? headVersion,
    String? headAuthor,
  }) =>
      CouplingRecord(
        setId: _record.setId,
        coupleId: coupleId ?? _record.coupleId,
        groupKey: groupKey ?? _record.groupKey,
        members: members ?? _record.members,
        baseVersion: baseVersion ?? _record.baseVersion,
        baseSignature: baseSignature ?? _record.baseSignature,
        ownContentPending: ownContentPending ?? _record.ownContentPending,
        lineage: lineage ?? _record.lineage,
        headVersion: headVersion ?? _record.headVersion,
        headAuthor: headAuthor ?? _record.headAuthor,
        createdAt: _record.createdAt,
      );
}
