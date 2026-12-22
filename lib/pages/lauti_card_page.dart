import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/widgets/pinned_settings_panel.dart';

class LautiCardPage extends StatefulWidget {
  final Lauti lauti;
  final SettingsPanelOpen? settingsOpen;

  const LautiCardPage({super.key, required this.lauti, this.settingsOpen});

  @override
  State<LautiCardPage> createState() => _LautiCardPageState();
}

class _LautiCardPageState extends State<LautiCardPage> {
  @override
  void initState() {
    super.initState();
    widget.lauti.chooseSet('');
    widget.lauti.registerOnCurrentSetChanged(_onCurrentSetChanged);
  }

  void _onCurrentSetChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.lauti.deregisterOnCurrentSetChanged(_onCurrentSetChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LautiSetWidget(
        lautiSet: widget.lauti.currentSet, settingsOpen: widget.settingsOpen);
  }
}
