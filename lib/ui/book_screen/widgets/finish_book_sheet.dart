import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/widgets/quick_rating.dart';

/// A null sheet result cancels the finish. The rating itself is optional.
class FinishChoice {
  const FinishChoice(this.rating, this.openNext);
  final int? rating;
  final bool openNext;
}

class FinishBookSheet extends StatefulWidget {
  const FinishBookSheet({super.key, required this.book, this.next});

  final Book book;
  final Book? next;

  static Future<FinishChoice?> show(
          BuildContext context, Book book, Book? next) =>
      showModalBottomSheet<FinishChoice>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => FinishBookSheet(book: book, next: next),
      );

  @override
  State<FinishBookSheet> createState() => _FinishBookSheetState();
}

class _FinishBookSheetState extends State<FinishBookSheet> {
  int? _rating;
  bool _openNext = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = widget.book;
    final next = widget.next;
    final file = book.getCoverFile();
    final fallback = ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child:
            Icon(Icons.auto_stories_rounded, color: theme.colorScheme.primary));
    return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  SizedBox(
                      width: 52,
                      height: 78,
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: file == null
                              ? fallback
                              : Image.file(file,
                                  fit: BoxFit.cover,
                                  cacheWidth: 156,
                                  errorBuilder: (_, __, ___) => fallback))),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(
                            [book.title, book.subtitle]
                                .whereType<String>()
                                .join(' '),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        Text(
                            [
                              if (book.author.isNotEmpty) book.author,
                              if ((book.pages ?? 0) > 0)
                                '${book.pages} ${LocaleKeys.pages_lowercase.tr()}'
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium),
                      ])),
                  IconButton(
                      tooltip:
                          MaterialLocalizations.of(context).closeButtonTooltip,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context)),
                ]),
                const SizedBox(height: 18),
                Text(LocaleKeys.rate_book.tr(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium),
                QuickRating(
                    onRatingUpdate: (value) => setState(() =>
                        _rating = value > 0 ? (value * 10).round() : null)),
                Text(
                    _rating == null
                        ? LocaleKeys.rating_optional.tr()
                        : '${_rating! / 10} / 5',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall),
                if (next != null) ...[
                  const SizedBox(height: 18),
                  CheckboxListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    tileColor: theme.colorScheme.surfaceContainerHighest,
                    title: Text(LocaleKeys.open_after_finish.tr(),
                        style: theme.textTheme.labelLarge),
                    subtitle: Text(
                        [next.title, next.subtitle]
                            .whereType<String>()
                            .join(' '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium),
                    value: _openNext,
                    onChanged: (checked) =>
                        setState(() => _openNext = checked ?? false),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: () =>
                      Navigator.pop(context, FinishChoice(_rating, _openNext)),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(LocaleKeys.finish_reading.tr()),
                ),
              ]),
        ));
  }
}
