import 'package:flutter/material.dart';

const colorTileBackground = Color.fromARGB(255, 1, 42, 48);
const cardDecoration = BoxDecoration(
  borderRadius: BorderRadius.all(Radius.circular(4)),
);

class LautiAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final List<Widget>? actions;

  /// Overrides the automatic leading widget (hamburger / back button). Left
  /// `null` everywhere except the top-level home app bar, which supplies a
  /// custom hamburger to run the first-run menu popup.
  final Widget? leading;

  const LautiAppBar({super.key, this.title, this.actions, this.leading});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: title,
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surfaceBright,
      elevation: 4,
      leading: leading,
      actions: actions,
    );
  }
}
