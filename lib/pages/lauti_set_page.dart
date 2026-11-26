import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set_overview.dart';

class LautiSetPage extends StatefulWidget {
  final Lauti lauti;

  const LautiSetPage({super.key, required this.lauti});

  @override
  State<LautiSetPage> createState() => _LautiSetPageState();
}

class _LautiSetPageState extends State<LautiSetPage> {
  @override
  void initState() {
    super.initState();
    widget.lauti.chooseSet('');
  }

  @override
  Widget build(BuildContext context) {
    return LautiSetOverviewWidget(lauti: widget.lauti);
  }
}
