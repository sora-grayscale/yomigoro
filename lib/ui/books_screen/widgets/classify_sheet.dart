import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/shelf_classifier.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hiddenKey = 'ja_classify_hidden';

/// Offers to classify the books that were there before, in the row above a
/// list: only while there are some to do, and until it is told not to
class ClassifyChip extends StatefulWidget {
  const ClassifyChip({super.key});

  /// Fewer aren't worth asking about
  static const least = 5;

  @override
  State<ClassifyChip> createState() => _ClassifyChipState();
}

class _ClassifyChipState extends State<ClassifyChip> {
  // until it's known
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _hidden = prefs.getBool(_hiddenKey) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox();
    return ValueListenableBuilder<ClassifyProgress?>(
      valueListenable: ShelfClassifier.shelf.progress,
      builder: (context, progress, _) {
        final running = progress?.running ?? false;
        if (!running &&
            ShelfClassifier.pending(bookCubit.allBooksNow ?? const []).length <
                ClassifyChip.least) {
          return const SizedBox();
        }
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          child: ActionChip(
            side: BorderSide.none,
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            avatar: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
            label: Text(running
                ? LocaleKeys.classify_running
                    .tr(args: ['${progress!.done}', '${progress.total}'])
                : LocaleKeys.classify.tr()),
            onPressed: () async {
              await showClassifySheet(context, canHide: true);
              await _load();
            },
          ),
        );
      },
    );
  }
}

/// Tells what classifying does and sends, starts it and shows how far it is
Future<void> showClassifySheet(BuildContext context, {bool canHide = false}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _ClassifySheet(canHide: canHide),
    );

class _ClassifySheet extends StatefulWidget {
  const _ClassifySheet({required this.canHide});

  final bool canHide;

  @override
  State<_ClassifySheet> createState() => _ClassifySheetState();
}

class _ClassifySheetState extends State<_ClassifySheet> {
  // of a time before, only one still running is told
  late bool _started = ShelfClassifier.shelf.progress.value?.running ?? false;

  void _start() {
    setState(() => _started = true);
    unawaited(ShelfClassifier.shelf.run(bookCubit.allBooksNow ?? const []));
  }

  Future<void> _hide() async {
    final navigator = Navigator.of(context);
    await (await SharedPreferences.getInstance()).setBool(_hiddenKey, true);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final text = DiaryText(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(LocaleKeys.classify.tr(),
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (_started)
          ValueListenableBuilder<ClassifyProgress?>(
            valueListenable: ShelfClassifier.shelf.progress,
            builder: (context, progress, _) => _progress(text, progress),
          )
        else
          ..._offer(text),
      ]),
    );
  }

  List<Widget> _offer(DiaryText text) {
    final count =
        ShelfClassifier.pending(bookCubit.allBooksNow ?? const []).length;
    return [
      Text(
          count == 0
              ? LocaleKeys.classify_nothing.tr()
              : LocaleKeys.classify_about.tr(),
          style: text.feeling),
      if (count > 0) ...[
        const SizedBox(height: 8),
        Text(LocaleKeys.classify_privacy.tr(args: ['$count']),
            style: text.meta),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: _start, child: Text(LocaleKeys.classify_start.tr())),
        if (widget.canHide)
          TextButton(
              onPressed: _hide, child: Text(LocaleKeys.classify_hide.tr())),
      ],
    ];
  }

  Widget _progress(DiaryText text, ClassifyProgress? progress) {
    final done = progress?.done ?? 0;
    final total = progress?.total ?? 0;
    final running = progress?.running ?? true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: total == 0 ? null : done / total,
        minHeight: 6,
        borderRadius: BorderRadius.circular(3),
      ),
      const SizedBox(height: 12),
      Text(
        running
            ? LocaleKeys.classify_running.tr(args: ['$done', '$total'])
            : progress!.stopped
                ? LocaleKeys.classify_stopped.tr(args: ['$done'])
                : LocaleKeys.classify_done.tr(),
        style: text.feeling,
      ),
      if (running) ...[
        const SizedBox(height: 4),
        Text(LocaleKeys.classify_background.tr(), style: text.meta),
      ],
      const SizedBox(height: 24),
      FilledButton.tonal(
        onPressed: () => Navigator.pop(context),
        child: Text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    ]);
  }
}
