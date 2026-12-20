import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/widgets/audio_player_bar.dart';

class MusicServerListTile extends StatefulWidget {
  final Lauti lauti;
  const MusicServerListTile({super.key, required this.lauti});

  @override
  State<MusicServerListTile> createState() => _MusicServerListTileState();
}

class _MusicServerListTileState extends State<MusicServerListTile> {
  bool? _connectionOk;

  @override
  void initState() {
    super.initState();
    _checkConnection();
  }

  Future<void> _checkConnection() async {
    if (!NavidromeService.instance.isConfigured) return;
    final ok = await NavidromeService.instance.testConnection();
    if (mounted) setState(() => _connectionOk = ok);
  }

  Future<void> _navigate() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => MusicServerSettingsPage(lauti: widget.lauti)),
    );
    if (mounted) {
      setState(() => _connectionOk = null);
      _checkConnection();
    }
  }

  String _hostname(String url) {
    try {
      return Uri.parse(url).host;
    } catch (_) {
      return url;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final svc = NavidromeService.instance;
    return Material(
      child: InkWell(
        onTap: _navigate,
        child: Padding(
          padding: kSettingsRowPadding,
          child: Row(
            children: [
              SettingsIconAvatar('setting:music_server', Icons.cloud),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.textMusicServer,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        overflow: TextOverflow.ellipsis,
                      ),
                      maxLines: 1,
                    ),
                    const SizedBox(height: 6),
                    if (svc.isConfigured)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Shrinks a long hostname, never the status icon.
                          Flexible(
                            child: CardProperty(
                                _hostname(svc.serverUrl), Icons.dns),
                          ),
                          if (_connectionOk != null) ...[
                            const CardPropertySeparator(),
                            Icon(
                              _connectionOk!
                                  ? Icons.check_circle
                                  : Icons.cloud_off,
                              size: 12,
                              color: _connectionOk!
                                  ? Colors.green
                                  : Theme.of(context).colorScheme.error,
                            ),
                          ],
                        ],
                      )
                    else
                      CardProperty(
                          l10n.textMusicServerNotConfigured, Icons.cloud_off),
                  ],
                ),
              ),
              const SizedBox(width: kRowChevronGap),
              const RowChevron(),
            ],
          ),
        ),
      ),
    );
  }
}

class MusicServerSettingsPage extends StatefulWidget {
  final Lauti lauti;
  const MusicServerSettingsPage({super.key, required this.lauti});

  @override
  State<MusicServerSettingsPage> createState() =>
      _MusicServerSettingsPageState();
}

class _MusicServerSettingsPageState extends State<MusicServerSettingsPage> {
  final _urlController = TextEditingController();
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  bool _obscurePass = true;
  bool? _testResult;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final svc = NavidromeService.instance;
    _urlController.text = svc.serverUrl;
    _userController.text = svc.username;
    _passController.text = svc.password;
    if (svc.isConfigured) _test(silent: true);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    super.dispose();
  }

  Future<void> _save({bool showSnackbar = false}) async {
    await NavidromeService.instance.save(
      _urlController.text,
      _userController.text,
      _passController.text,
    );
    if (!mounted) return;
    if (showSnackbar) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(AppLocalizations.of(context)!.snackbarMusicServerSaved)),
      );
    }
    setState(() => _testResult = null);
  }

  /// [silent] skips the initial save (used by the on-open connection probe,
  /// which must not touch stored credentials).
  Future<void> _test({bool silent = false}) async {
    if (!silent) await _save();
    if (!mounted) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final ok = await NavidromeService.instance.testConnection();
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = ok;
      });
    }
  }

  Future<void> _setCacheEnabled(bool enabled) async {
    await NavidromeService.instance.setCacheEnabled(enabled);
    if (mounted) setState(() {});
    if (enabled) {
      unawaited(SubsonicCache.instance.cacheAll());
      unawaited(SubsonicCoverCache.instance.cacheAll());
    }
  }

  Future<void> _saveAndConfirm() async {
    await _save(showSnackbar: true);
    await _test(silent: true);
  }

  Widget _statusHeader(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    final IconData icon;
    final Color color;
    final String label;
    if (_testing) {
      icon = Icons.cloud_queue;
      color = scheme.onSurfaceVariant;
      label = l10n.textMusicServerChecking;
    } else if (!NavidromeService.instance.isConfigured) {
      icon = Icons.cloud_off;
      color = scheme.onSurfaceVariant;
      label = l10n.textMusicServerNotConfigured;
    } else if (_testResult == true) {
      icon = Icons.cloud_done;
      color = Colors.green;
      label = l10n.textMusicServerConnected;
    } else if (_testResult == false) {
      icon = Icons.cloud_off;
      color = scheme.error;
      label = l10n.textMusicServerNotConnected;
    } else {
      icon = Icons.cloud_queue;
      color = scheme.onSurfaceVariant;
      label = l10n.textMusicServerChecking;
    }
    return LautiStatusBanner(
      icon: icon,
      color: color,
      label: label,
      leading: _testing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
    );
  }

  InputDecoration _fieldDecoration(String label,
      {String? hint, Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
      suffixIcon: suffix,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: LautiAppBar(title: Text(l10n.textMusicServer)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _statusHeader(l10n),
          const SizedBox(height: 16),
          Text(l10n.textMusicServerDescription),
          const SizedBox(height: 24),
          TextField(
            controller: _urlController,
            decoration: _fieldDecoration(
              l10n.textNavidromeServer,
              hint: 'https://music.example.com',
            ),
            keyboardType: TextInputType.url,
            onChanged: (_) => setState(() => _testResult = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _userController,
            decoration: _fieldDecoration(l10n.textNavidromeUsername),
            onChanged: (_) => setState(() => _testResult = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passController,
            obscureText: _obscurePass,
            decoration: _fieldDecoration(
              l10n.textNavidromePassword,
              suffix: IconButton(
                icon: Icon(
                    _obscurePass ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscurePass = !_obscurePass),
              ),
            ),
            onChanged: (_) => setState(() => _testResult = null),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _testing ? null : _test,
                icon: const Icon(Icons.wifi_tethering),
                label: Text(l10n.textNavidromeTest),
              ),
              const SizedBox(width: 12),
              if (_testing)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (_testResult != null)
                Icon(
                  _testResult! ? Icons.check_circle : Icons.error,
                  color: _testResult!
                      ? Colors.green
                      : Theme.of(context).colorScheme.error,
                  size: 20,
                ),
            ],
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.textMusicServerCacheSongs),
            subtitle: ValueListenableBuilder(
              valueListenable: SubsonicCache.instance.progress,
              builder: (context, progress, _) => Text(progress == null
                  ? l10n.textMusicServerCacheSongsDescription
                  : l10n.textMusicServerCacheProgress(
                      progress.done, progress.total)),
            ),
            value: NavidromeService.instance.isCacheEnabled,
            onChanged: _setCacheEnabled,
          ),
          const SizedBox(height: 96),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('music_server_save'),
        onPressed: _saveAndConfirm,
        icon: const Icon(Icons.save),
        label: Text(l10n.buttonTextSave),
      ),
      bottomNavigationBar: AudioPlayerBar(lauti: widget.lauti),
    );
  }
}
