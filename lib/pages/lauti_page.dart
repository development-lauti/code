import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/export_import/lauti_exporter.dart';
import 'package:lauti/kids_mode.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/pages/lauti_card_page.dart';
import 'package:lauti/pages/lauti_extras_page.dart';
import 'package:lauti/pages/lauti_player_page.dart';
import 'package:lauti/pages/lauti_set_page.dart';
import 'package:lauti/sync/coupling_service.dart';
import 'package:lauti/sync/ui/coupling_ui.dart';
import 'package:lauti/kiosk_util.dart';
import 'package:lauti/wakelock_util.dart';
import 'package:lauti/widgets/audio_player_bar.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:lauti/widgets/pinned_settings_panel.dart';

class LautiHome extends StatefulWidget {
  final Lauti lauti;
  const LautiHome({super.key, required this.lauti});
  @override
  State<LautiHome> createState() => _HomeState();
}

class _HomeState extends State<LautiHome> {
  final FocusNode _focusNode = FocusNode();
  bool _isOverlayActive = false;
  int _pageIndex = 0;
  List<Widget> _pages = [];
  final _settingsOpen = SettingsPanelOpen();

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus(); // Required on Linux
    _pages = <Widget>[
      LautiCardPage(lauti: widget.lauti, settingsOpen: _settingsOpen),
      LautiSetPage(lauti: widget.lauti),
      LautiPlayerPage(lauti: widget.lauti),
      LautiExtrasPage(lauti: widget.lauti),
    ];

    widget.lauti.setCardsTabVisible(true);
    widget.lauti.registerOnModeChanged(_onModeChanged);
    widget.lauti.setOverview.registerOnSwitchToCards(() {
      widget.lauti.setCardsTabVisible(true);
      setState(() {
        _pageIndex = 0;
      });
    });
  }

  @override
  void dispose() {
    _settingsOpen.dispose();
    super.dispose();
  }

  void _onModeChanged(LautiMode mode) {
    if (!mounted) {
      return;
    }
    _isOverlayActive = mode == LautiMode.kid;
    if (_isOverlayActive) {
      safeWakelockEnable();
    } else {
      safeWakelockDisable();
    }
    setState(() {});
  }

  Future<void> _onTap(int index) async {
    if (_pageIndex == index) return;
    _pageIndex = index;
    widget.lauti.setCardsTabVisible(index == 0);
    setState(() {});
  }

  void _openMenu(BuildContext iconContext) {
    Scaffold.of(iconContext).openDrawer();
  }

  Future<void> _showSaveAsSetSheet() async {
    final l10n = AppLocalizations.of(context)!;
    final name = await showNameSheet(
      context,
      title: l10n.textSaveAsSet,
      confirmLabel: l10n.buttonConfirm,
      initialText: widget.lauti.currentSet.setId,
      existingNames: widget.lauti.setOverview.sets.map((s) => s.setId).toSet(),
    );
    if (name == null || !mounted) return;
    await widget.lauti.setOverview
        .cloneSetAs(widget.lauti.currentSet.setId, name);
  }

  @override
  Widget build(BuildContext context) {
    String label = '';
    switch (_pageIndex) {
      case 0:
        label = AppLocalizations.of(context)!.cards;
        break;
      case 1:
        label = AppLocalizations.of(context)!.sets;
        break;
      case 2:
        label = AppLocalizations.of(context)!.history;
        break;
      case 3:
        label = AppLocalizations.of(context)!.extras;
        break;
      default:
    }
    return LautiStackedModeWidget(
        lauti: widget.lauti,
        body: Scaffold(
            // Sheets handle the keyboard themselves; don't let the page (and
            // its empty-state image) shrink behind them.
            resizeToAvoidBottomInset: false,
            appBar: LautiAppBar(
              title: _pageIndex == 0
                  ? CoupledTitle(setId: '', title: label)
                  : Text(label),
              leading: Builder(
                builder: (iconContext) => IconButton(
                  icon: const Icon(Icons.menu),
                  tooltip: MaterialLocalizations.of(iconContext)
                      .openAppDrawerTooltip,
                  onPressed: () => _openMenu(iconContext),
                ),
              ),
              actions: [
                if (_pageIndex == 0)
                  IconButton(
                    icon: const Icon(Icons.more_vert),
                    onPressed: () => showMenuSheet(
                      context,
                      entries: [
                        LautiMenuEntry(
                            Icons.library_add_outlined,
                            AppLocalizations.of(context)!.textSaveAsSet,
                            _showSaveAsSetSheet),
                        // One group: no divider between saving and sharing.
                        LautiMenuEntry(
                            Icons.share_outlined,
                            AppLocalizations.of(context)!.textShareSet,
                            () => LautiExporter.exportSet(
                                widget.lauti.currentSet,
                                name: LautiExporter.defaultCardsName())),
                        ...couplingMenuEntries(context, ''),
                        if (!(CouplingService.instance?.isCoupled('') ?? true))
                          LautiMenuEntry(
                              Icons.qr_code_scanner,
                              AppLocalizations.of(context)!.textJoinCoupledSet,
                              () => joinCoupledSet(context, widget.lauti,
                                  target: JoinTarget.cards)),
                      ],
                    ),
                  ),
              ],
            ),
            drawer: Drawer(
              // NavigationDrawer wraps its children in a SafeArea; drop the top
              // inset so the header background reaches behind the status bar.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: NavigationDrawer(
                  indicatorShape: const RoundedRectangleBorder(),
                  tilePadding: EdgeInsets.zero,
                  selectedIndex: _pageIndex,
                  onDestinationSelected: (index) {
                    Navigator.pop(context);
                    _onTap(index);
                  },
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Stack(
                        children: [
                          // The drawer's default background colour.
                          Positioned.fill(
                            child: CardAvatar('drawer:lauti',
                                tinted: true,
                                tintColor: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerLow,
                                width: double.infinity,
                                height: double.infinity,
                                borderRadius: 0,
                                tiled: true,
                                tintVariation: 0.0,
                                cellSize: 30),
                          ),
                          Padding(
                            padding: EdgeInsets.fromLTRB(16,
                                24 + MediaQuery.paddingOf(context).top, 16, 16),
                            child: Center(
                              child: Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                alignment: Alignment.center,
                                child: Image.asset('assets/images/Hand.png',
                                    width: 60, height: 60),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    NavigationDrawerDestination(
                      icon: Icon(Icons.play_circle_outline),
                      label: Text(AppLocalizations.of(context)!.cards),
                    ),
                    NavigationDrawerDestination(
                      icon: Icon(Icons.menu_outlined),
                      label: Text(AppLocalizations.of(context)!.sets),
                    ),
                    NavigationDrawerDestination(
                      icon: Icon(Icons.history),
                      label: Text(AppLocalizations.of(context)!.history),
                    ),
                    NavigationDrawerDestination(
                      icon: Icon(Icons.settings),
                      label: Text(AppLocalizations.of(context)!.extras),
                    ),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: AudioPlayerBar(lauti: widget.lauti),
            floatingActionButton: _pageIndex == 0
                ? HideWhileSettingsOpen(
                    open: _settingsOpen,
                    child: FloatingActionButton.extended(
                      icon: const Icon(Icons.play_arrow),
                      label: Text(AppLocalizations.of(context)!.startKidsMode),
                      onPressed: () =>
                          startKidsMode(context, widget.lauti.currentSet),
                    ),
                  )
                : _pageIndex == 1
                    ? SpeedDial(
                        icon: Icons.add,
                        activeIcon: Icons.close,
                        spacing: 3,
                        overlayOpacity: 0.4,
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimaryContainer,
                        label: Text(AppLocalizations.of(context)!.buttonAdd),
                        children: [
                          if (CouplingService.instance != null)
                            lautiSpeedDialChild(
                              context,
                              icon: Icons.qr_code_scanner,
                              label: AppLocalizations.of(context)!
                                  .textJoinCoupledSet,
                              onTap: () => joinCoupledSet(context, widget.lauti,
                                  target: JoinTarget.newSet),
                            ),
                          lautiSpeedDialChild(
                            context,
                            icon: Icons.file_download_outlined,
                            label: AppLocalizations.of(context)!.textImportSet,
                            onTap: widget.lauti.setOverview.requestImport,
                          ),
                          // Last child renders closest to the dial's top.
                          lautiSpeedDialChild(
                            context,
                            icon: Icons.library_add_outlined,
                            label: AppLocalizations.of(context)!.textCreateSet,
                            onTap: widget.lauti.setOverview.requestAddSet,
                          ),
                        ],
                      )
                    : null,
            body: _pages[_pageIndex]));
  }
}

class LautiStackedModeWidget extends StatefulWidget {
  final Lauti lauti;
  final Widget body;
  const LautiStackedModeWidget(
      {super.key, required this.lauti, required this.body});
  @override
  State<LautiStackedModeWidget> createState() => _LautiStackedModeWidgetState();
}

class _LautiStackedModeWidgetState extends State<LautiStackedModeWidget> {
  final FocusNode _focusNode = FocusNode();
  bool _isOverlayActive = false;

  @override
  void initState() {
    super.initState();
    widget.lauti.registerOnModeChanged(_onModeChanged);
  }

  void _onModeChanged(LautiMode mode) {
    if (!mounted) {
      return;
    }
    _isOverlayActive = mode == LautiMode.kid;
    if (_isOverlayActive) {
      safeWakelockEnable();
      safeKioskEnter();
    } else {
      safeWakelockDisable();
      safeKioskExit();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (KeyEvent event) {
          if (event is KeyDownEvent) {
            switch (event.logicalKey) {
              case LogicalKeyboardKey.keyE:
                NfcLinuxImpl().simulateCardAttached('E');
                break;
              case LogicalKeyboardKey.keyR:
                NfcLinuxImpl().simulateCardAttached('R');
                break;
              case LogicalKeyboardKey.keyT:
                NfcLinuxImpl().simulateCardAttached(DateTime.now().toString());
                break;
              default:
            }
          }
        },
        child: Stack(
          children: [
            widget.body,
            if (_isOverlayActive) KidsModeCard(lauti: widget.lauti)
          ],
        ));
  }
}
