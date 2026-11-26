import 'package:flutter/material.dart';

class Message {
  String content;

  Message(this.content);

  void showSnackBar(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(content),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

class UndoMessage {
  final String content;
  final String actionLabel;

  UndoMessage(this.content, this.actionLabel);

  /// Shows a snackbar with an undo action. Resolves to `true` if the user
  /// tapped it, `false` once the snackbar times out or is otherwise closed —
  /// callers use that to decide whether to actually commit the action.
  ///
  /// Any undo snackbar still on screen is closed first, which commits its
  /// action right away — otherwise rapid deletions queue up behind each
  /// other (2 s each) and stay uncommitted if the app is closed meanwhile.
  Future<bool> showUndoSnackBar(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final reason = await messenger
        .showSnackBar(
          SnackBar(
            content: Text(content),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            // SnackBar defaults `persist` to true whenever an action is
            // present (Material 3 accessibility default), which makes the
            // auto-dismiss timer a no-op and leaves it on screen forever.
            // We want it to time out and commit the deletion, so opt out.
            persist: false,
            action: SnackBarAction(label: actionLabel, onPressed: () {}),
          ),
        )
        .closed;
    return reason == SnackBarClosedReason.action;
  }
}
