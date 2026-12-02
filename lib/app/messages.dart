import 'package:material_ui/material_ui.dart';

/// Tells the user something they need to know, usually that something
/// failed, in a dialog with OK. Filbert has no snackbars: they covered the
/// screen's bottom controls, and an action kept them up until tapped.
///
/// Takes the root navigator (captured before any await, as
/// `Navigator.of(context, rootNavigator: true)`), so it works after the
/// screen that asked has gone. Completes when the dialog is closed.
Future<void> showMessage(NavigatorState navigator, String message) async {
  if (!navigator.mounted) return;
  await showDialog<void>(
    context: navigator.context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// The root navigator, for [showMessage].
NavigatorState rootNavigator(BuildContext context) =>
    Navigator.of(context, rootNavigator: true);
