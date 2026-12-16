import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';

class BookCardOL extends StatelessWidget {
  BookCardOL({
    super.key,
    required this.title,
    required this.subtitle,
    required this.author,
    required this.coverKey,
    required this.onChooseEditionPressed,
    required this.onAddBookPressed,
    required this.editions,
    required this.pagesMedian,
    required this.firstPublishYear,
    this.customCoverUrl,
    this.owned = false,
  });

  // the book is in the library already, e.g. by its ISBN
  final bool owned;

  final String title;
  final String? subtitle;
  final String author;
  final String? coverKey;
  final Function() onChooseEditionPressed;
  final Function() onAddBookPressed;
  final List<String>? editions;
  final int? pagesMedian;
  final int? firstPublishYear;
  // e.g. a Hanmoto cover of a book from NDL Search, used instead of coverKey
  final String? customCoverUrl;

  static const String coverBaseUrl = 'https://covers.openlibrary.org/';
  late final String coverUrl =
      customCoverUrl ?? '${coverBaseUrl}b/olid/$coverKey-M.jpg';

  Widget _buildNoCover(BuildContext context) {
    return Container(
      width: 100,
      height: 120,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(cornerRadius),
      ),
      child: Center(
        child: Text(LocaleKeys.no_cover.tr()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasEditions = editions?.isNotEmpty == true;
    final stats = [
      if (hasEditions)
        '${editions!.length} ${LocaleKeys.editions_lowercase.tr()}',
      if (pagesMedian != null)
        '$pagesMedian ${LocaleKeys.pages_lowercase.tr()}',
      if (firstPublishYear != null) '$firstPublishYear',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      // the whole card adds the book, not only its small button
      child: Material(
        color: Theme.of(context).colorScheme.secondaryContainer.withAlpha(120),
        borderRadius: BorderRadius.circular(cornerRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onAddBookPressed,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  SizedBox(
                    width: MediaQuery.sizeOf(context).width < 360 ? 72 : 100,
                    child: (coverKey != null || customCoverUrl != null)
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: CachedNetworkImage(
                              imageUrl: coverUrl,
                              placeholder: (context, url) => Center(
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  child: Platform.isIOS
                                      ? CupertinoActivityIndicator(
                                          radius: 20,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        )
                                      : LoadingAnimationWidget
                                          .threeArchedCircle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          size: 24,
                                        ),
                                ),
                              ),
                              // e.g. no Hanmoto cover for the book
                              errorWidget: (context, url, error) =>
                                  customCoverUrl != null
                                      ? _buildNoCover(context)
                                      : const Icon(Icons.error),
                            ),
                          )
                        : _buildNoCover(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (owned)
                              Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 4,
                                  children: [
                                    Icon(Icons.check_circle_rounded,
                                        size: 16,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary),
                                    Text(LocaleKeys.on_shelf.tr(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium),
                                  ]),
                            Text(title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.bold)),
                            if (subtitle?.isNotEmpty == true)
                              Text(subtitle!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13)),
                            if (author.isNotEmpty)
                              Text(author,
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                            if (stats.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(stats,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall)),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(spacing: 8, runSpacing: 4, children: [
                            if (hasEditions)
                              FilledButton.tonal(
                                  onPressed: onChooseEditionPressed,
                                  child: Text(LocaleKeys.choose_edition.tr())),
                            FilledButton(
                                onPressed: onAddBookPressed,
                                child: Text(LocaleKeys.add_book.tr())),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
