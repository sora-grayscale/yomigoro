import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';

/// [restore] done under a message that can't be closed, for nothing else to
/// be changed meanwhile. The message goes when it's over, or failed. What
/// is given to the callback is told below it.
Future<T> whileRestoring<T>(
  BuildContext context,
  Future<T> Function(ValueChanged<String> tell) restore,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<String?>(null);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _RestoreProgress(progress),
  );
  // for as long as it's shown, also while it goes
  route.completed.whenComplete(progress.dispose);
  navigator.push(route);
  try {
    return await restore((text) => progress.value = text);
  } finally {
    // the route itself: another may be over it
    if (route.isActive) navigator.removeRoute(route);
  }
}

class _RestoreProgress extends StatelessWidget {
  const _RestoreProgress(this.progress);

  final ValueNotifier<String?> progress;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          scrollable: true,
          content: Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(
              child: ValueListenableBuilder<String?>(
                valueListenable: progress,
                builder: (_, text, __) => Text([
                  LocaleKeys.backup_restoring.tr(),
                  if (text != null) text,
                ].join('\n')),
              ),
            ),
          ]),
        ),
      );
}
