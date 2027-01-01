import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/datamodel/lauti_set_overview.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

class HistoryEntry {
  final String playlistName;
  String _cardId;
  String get cardId => _cardId;
  final String setId;
  final int playlistId;
  final LautiPlaylist? playlist;
  final DateTime playedAt;

  /// The played playlist's [LautiPlaylist.contentSignature] captured at play
  /// time; `''` for entries loaded from rows written before this was tracked.
  final String contentSignature;

  HistoryEntry._({
    required this.playlistName,
    required String cardId,
    required this.setId,
    required this.playlistId,
    this.playlist,
    required this.playedAt,
    this.contentSignature = '',
  }) : _cardId = cardId;

  factory HistoryEntry.fromPlaylist(LautiPlaylist playlist) {
    return HistoryEntry._(
      playlistName: playlist.name,
      cardId: playlist.card.cardId,
      setId: playlist.card.set.setId,
      playlistId: playlist.playlistId,
      playlist: playlist,
      playedAt: DateTime.now(),
      contentSignature: playlist.contentSignature(),
    );
  }

  factory HistoryEntry.fromRecord(HistoryRecord record) {
    return HistoryEntry._(
      playlistName: record.playlistName,
      cardId: record.cardId,
      setId: record.setId,
      playlistId: record.playlistId,
      playlist: null,
      playedAt: record.playedAt,
      contentSignature: record.contentSignature,
    );
  }

  String get displayName =>
      (playlist != null && playlist!.name.isNotEmpty) ? playlist!.name : playlistName;
}

class History {
  final List<HistoryEntry> _entries = [];
  final int _maxEntries = 200;
  final List<Function()> _onModifyCallbacks = [];

  void addPlaylist(LautiPlaylist playlist) {
    final entry = HistoryEntry.fromPlaylist(playlist);
    _entries.insert(0, entry);
    if (_entries.length > _maxEntries) {
      _entries.removeRange(_maxEntries, _entries.length);
    }
    unawaited(_persistEntry(entry));
    _notifyListeners();
  }

  Future<void> _persistEntry(HistoryEntry entry) async {
    await LautiRepository.instance.addHistory(HistoryRecord(
      playlistId: entry.playlistId,
      playlistName: entry.playlistName,
      cardId: entry.cardId,
      setId: entry.setId,
      playedAt: entry.playedAt,
      contentSignature: entry.contentSignature,
    ));
    await LautiRepository.instance.pruneHistory(_maxEntries);
  }

  /// The card [oldCardId] of [setId] is now [newCardId] (see
  /// [LautiRepository.relinkCard], which updates the stored rows).
  void relinkCard(String setId, String oldCardId, String newCardId) {
    for (final entry in _entries) {
      if (entry.setId == setId && entry.cardId == oldCardId) {
        entry._cardId = newCardId;
      }
    }
    _notifyListeners();
  }

  Future<void> loadFromDb() async {
    final records = await LautiRepository.instance.loadHistory(_maxEntries);
    for (final record in records) {
      _entries.add(HistoryEntry.fromRecord(record));
    }
  }

  List<HistoryEntry> get entries => List.unmodifiable(_entries);

  void clear() {
    _entries.clear();
    _notifyListeners();
  }

  void onModify(Function()? callback) {
    if (callback != null) {
      _onModifyCallbacks.add(callback);
    }
  }

  void offModify(Function()? callback) {
    if (callback != null) {
      _onModifyCallbacks.remove(callback);
    }
  }

  void _notifyListeners() {
    for (var callback in _onModifyCallbacks) {
      callback();
    }
  }
}

class Lauti {
  final LautiAudio _audio = LautiAudioFactory.create();
  PasswordService? _passwordService;
  LautiSet? _currentSet;
  LautiMode _mode = LautiMode.parent;
  final List<void Function(LautiMode mode)> _callbacksOnModeChanged = [];
  final List<void Function(String cardId)> _callbackOnCardAttached = [];
  final List<void Function()> _callbacksOnCurrentSetChanged = [];
  LautiSetOverview? _setOverview;
  final List<LautiSet> _sets = [];
  final History _history = History();

  Lauti() {
    Nfc nfc = NfcFactory.getInstance();
    nfc.registerListener(_onCardAttached);
    chooseSet('');
  }

  Future<void> initialize() async {
    await setOverview.load();
    await _history.loadFromDb();
  }

  PasswordService get passwordService {
    _passwordService ??= PasswordService(lauti: this);
    return _passwordService!;
  }

  LautiSet get currentSet {
    if (_currentSet == null) {
      chooseSet('');
    }
    return _currentSet!;
  }

  void testCardAttached(String cardId) {
    _onCardAttached(cardId);
  }

  void setMode(LautiMode mode) {
    _mode = mode;
    if (mode == LautiMode.kid) {
      passwordService.kids();
    } else {
      passwordService.display();
    }
    for (void Function(LautiMode mode) callback in _callbacksOnModeChanged) {
      callback.call(_mode);
    }
  }

  LautiMode get mode {
    return _mode;
  }

  void registerOnModeChanged(void Function(LautiMode mode) callback) {
    _callbacksOnModeChanged.add(callback);
  }

  void deregisterOnModeChanged(void Function(LautiMode mode) callback) {
    _callbacksOnModeChanged.remove(callback);
  }

  void registerOnCardAttached(void Function(String cardId) callback) {
    _callbackOnCardAttached.add(callback);
  }

  void deregisterOnCardAttached(void Function(String cardId) callback) {
    _callbackOnCardAttached.remove(callback);
  }

  LautiAudio get audio {
    return _audio;
  }

  History get history {
    return _history;
  }

  // Parent mode only adds cards while a set's card list is on screen: the
  // Cards tab or a set opened from the set overview.
  bool _cardsTabVisible = true;
  bool _setPageOpen = false;

  void setCardsTabVisible(bool visible) => _cardsTabVisible = visible;

  void setSetPageOpen(bool open) => _setPageOpen = open;

  void _onCardAttached(String cardId) {
    // A virtual card waiting for its tag gets it wherever its page was opened
    // from (also the history, whose cards may be from any set).
    if (_mode == LautiMode.parent) {
      final linking = _sets.where((s) => s.isLinking).firstOrNull;
      if (linking != null) {
        linking.onCardAttached(cardId);
        return;
      }
    }
    if (_mode == LautiMode.parent && !_cardsTabVisible && !_setPageOpen) {
      return;
    }
    for (final callback in _callbackOnCardAttached) {
      callback.call(cardId);
    }
  }

  LautiSetOverview get setOverview {
    _setOverview ??= LautiSetOverview(lauti: this);
    return _setOverview!;
  }

  List<LautiSet> getSets() => List.unmodifiable(_sets);

  LautiSet getOrCreateSet(String setId) {
    final index = _sets.indexWhere((s) => s.setId == setId);
    if (index != -1) return _sets[index];
    final newSet = LautiSet(lauti: this, setId: setId);
    _sets.add(newSet);
    return newSet;
  }

  void removeSet(String setId) {
    _sets.removeWhere((s) => s.setId == setId);
    if (_currentSet?.setId == setId) {
      _currentSet = null;
      chooseSet('');
    }
  }

  void registerOnCurrentSetChanged(void Function() callback) {
    _callbacksOnCurrentSetChanged.add(callback);
  }

  void deregisterOnCurrentSetChanged(void Function() callback) {
    _callbacksOnCurrentSetChanged.remove(callback);
  }

  void chooseSet(String setTitle) {
    if (_currentSet != null) {
      deregisterOnCardAttached(_currentSet!.onCardAttached);
    }
    _currentSet = getOrCreateSet(setTitle);
    registerOnCardAttached(_currentSet!.onCardAttached);
    for (final cb in _callbacksOnCurrentSetChanged) {
      cb();
    }
  }
}

abstract class Nfc {
  Future<bool> isAvailable();
  void registerListener(void Function(String cardId) callback);
  void unregisterListener();

  /// Re-arms tag scanning. Called on every app resume: Android drops reader
  /// mode when the activity pauses (e.g. screen off) and doesn't reliably
  /// restore it.
  Future<void> restart();
}

class _NfcImpl implements Nfc {
  void Function(String cardId)? _callback;
  Future<void>? _restarting;

  _NfcImpl() {
    _startNFCListener();
  }

  @override
  Future<bool> isAvailable() => _isNfcAvailable();

  Future<bool> _isNfcAvailable() async {
    try {
      final availability = await NfcManager.instance.checkAvailability();
      return availability == NfcAvailability.enabled;
    } catch (e) {
      return false;
    }
  }

  String _bytesToHex(Uint8List bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':');
  }

  Future<void> _startNFCListener() async {
    if (await _isNfcAvailable() == false) {
      return;
    }

    NfcManager.instance.startSession(
        noPlatformSoundsAndroid: true,
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        onDiscovered: (NfcTag tag) async {
          NfcAAndroid nfcA = NfcAAndroid.from(tag)!;
          String? uid;

          final bytes = nfcA.tag.id;
          uid = _bytesToHex(bytes);
          if (_callback != null) {
            _callback!.call(uid);
          }
        });
  }

  @override
  void registerListener(void Function(String cardId) callback) {
    _callback = callback;
  }

  @override
  void unregisterListener() {
    _callback = null;
  }

  @override
  Future<void> restart() {
    return _restarting ??= _restart().whenComplete(() => _restarting = null);
  }

  Future<void> _restart() async {
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      // No session running (e.g. NFC was off at startup).
    }
    try {
      await _startNFCListener();
    } catch (_) {
      // Activity not resumed yet or NFC unavailable; next resume retries.
    }
  }
}

class NfcFactory {
  static Nfc? _nfcInstance;
  static Nfc getInstance() {
    _nfcInstance ??= _NfcImpl();
    return _nfcInstance!;
  }

  static void setInstance(Nfc? nfc) {
    _nfcInstance = nfc;
  }
}

class NfcLinuxImpl implements Nfc {
  static final NfcLinuxImpl _instance = NfcLinuxImpl._internal();
  void Function(String cardId)? _callback;
  NfcLinuxImpl._internal();
  factory NfcLinuxImpl() => _instance;

  @override
  Future<bool> isAvailable() async => true;

  /// Development keys: E and R attach two fixed tags, T a new one.
  static void onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final cardId = switch (event.logicalKey) {
      LogicalKeyboardKey.keyE => 'E',
      LogicalKeyboardKey.keyR => 'R',
      LogicalKeyboardKey.keyT => DateTime.now().toString(),
      _ => null,
    };
    if (cardId != null) _instance.simulateCardAttached(cardId);
  }

  void simulateCardAttached(String cardId) {
    if (_callback != null) {
      _callback!.call(cardId);
    }
  }

  @override
  void registerListener(void Function(String cardId) callback) {
    _callback = callback;
  }

  @override
  void unregisterListener() {
    _callback = null;
  }

  @override
  Future<void> restart() async {}
}
