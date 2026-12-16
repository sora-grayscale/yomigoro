import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/ndl_search_result.dart';

/// One edition, whether it arrived as a suggestion or a final match.
class EditionCard extends StatelessWidget {
  const EditionCard({
    super.key,
    required this.book,
    required this.source,
    required this.owned,
    required this.wanted,
    this.savingStatus,
    required this.onEdit,
    required this.onQuickAdd,
    this.onAddRead,
    this.cover,
  });

  final NDLSearchResult book;
  final String source;
  final bool owned;
  final bool wanted;
  final BookStatus? savingStatus;
  final VoidCallback onEdit;
  final VoidCallback? onQuickAdd;
  final VoidCallback? onAddRead;
  final String? cover;

  @override
  Widget build(BuildContext context) {
    final saving = savingStatus != null;
    const spinner = SizedBox.square(
        dimension: 18, child: CircularProgressIndicator(strokeWidth: 2));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final info = [
      if (book.edition != null &&
          !(book.subtitle ?? '').contains(book.edition!))
        book.edition,
      book.publisher,
      book.series,
      book.publicationYear?.toString(),
      if (book.pages != null)
        '${book.pages} ${LocaleKeys.pages_lowercase.tr()}',
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final volume =
        RegExp(r'^(?:vol\.?\s*|第|巻)?([0-9]{1,3})(?:巻)?$', caseSensitive: false)
            .firstMatch(book.volume?.trim() ?? '')
            ?.group(1);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        border: BorderDirectional(
            start: BorderSide(
                width: 4, color: colors.primary.withValues(alpha: .28))),
      ),
      child: Center(
          child: volume == null
              ? Icon(Icons.auto_stories_rounded,
                  color: colors.onSecondaryContainer, size: 26)
              : ExcludeSemantics(
                  child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.auto_stories_rounded,
                                color: colors.onSecondaryContainer, size: 16),
                            Text(volume,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                    color: colors.onSecondaryContainer,
                                    fontWeight: FontWeight.bold)),
                          ]))))),
    );
    return Card.outlined(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      clipBehavior: Clip.antiAlias,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .6)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: InkWell(
        onTap: saving ? null : onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 54,
                height: 78,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: cover == null
                      ? placeholder
                      : CachedNetworkImage(
                          imageUrl: cover!,
                          fit: BoxFit.contain,
                          memCacheWidth: 180,
                          placeholder: (_, __) => placeholder,
                          errorWidget: (_, __, ___) => placeholder,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                        [book.title, book.subtitle]
                            .whereType<String>()
                            .join(' '),
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    if (book.authors.isNotEmpty)
                      Text(book.authors.join('、'),
                          style: theme.textTheme.bodyMedium),
                    if (info.isNotEmpty)
                      Text(info,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant)),
                  ])),
            ]),
            const SizedBox(height: 8),
            Text([source, book.isbn].whereType<String>().join(' · '),
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: colors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (owned)
                  TextButton.icon(
                    onPressed: null,
                    style: TextButton.styleFrom(
                        disabledForegroundColor: colors.primary),
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: Text(LocaleKeys.on_shelf.tr()),
                  )
                else if (onQuickAdd != null)
                  FilledButton.icon(
                    onPressed: saving ? null : onQuickAdd,
                    icon: savingStatus == BookStatus.forLater
                        ? spinner
                        : Icon(
                            wanted
                                ? Icons.favorite_border_rounded
                                : Icons.bookmark_add_outlined,
                            size: 19),
                    label: Text((wanted
                            ? LocaleKeys.add_to_wanted
                            : LocaleKeys.add_to_pile)
                        .tr()),
                  ),
                if (!owned && onAddRead != null)
                  FilledButton.tonalIcon(
                    onPressed: saving ? null : onAddRead,
                    icon: savingStatus == BookStatus.read
                        ? spinner
                        : const Icon(Icons.task_alt_rounded, size: 19),
                    label: Text(LocaleKeys.add_as_read.tr()),
                  ),
                TextButton.icon(
                  onPressed: saving ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: Text(LocaleKeys.review_before_add.tr()),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
