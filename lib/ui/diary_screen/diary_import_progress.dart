import 'package:flutter/material.dart';

/// [work] done under a dialog that says [text] and can't be closed, so that
/// nothing else is pressed meanwhile
Future<T> withDiaryProgress<T>(
    NavigatorState navigator, String text, Future<T> Function() work) async {
  final dialog = DialogRoute<void>(
    context: navigator.context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Semantics(
          liveRegion: true,
          child: Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(text)),
          ]),
        ),
      ),
    ),
  );
  navigator.push(dialog);
  try {
    return await work();
  } finally {
    if (dialog.isActive) navigator.removeRoute(dialog);
  }
}
