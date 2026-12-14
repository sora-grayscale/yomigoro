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
                    width: 120,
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
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (owned)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle,
                                      size: 16,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      LocaleKeys.on_shelf.tr(),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Text(
                              title,
                              softWrap: true,
                              overflow: TextOverflow.clip,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle != null
                                ? Text(
                                    subtitle!,
                                    softWrap: true,
                                    overflow: TextOverflow.clip,
                                    style: const TextStyle(fontSize: 13),
                                  )
                                : const SizedBox(),
                            const SizedBox(height: 5),
                            Text(
                              author,
                              softWrap: true,
                              overflow: TextOverflow.clip,
                              style: const TextStyle(fontSize: 14),
                            ),
                            SizedBox(
                              height:
                                  ((editions != null && editions!.isNotEmpty) ||
                                          pagesMedian != null ||
                                          firstPublishYear != null)
                                      ? 10
                                      : 0,
                            ),
                            Row(
                              children: [
                                (editions != null && editions!.isNotEmpty)
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${editions!.length}',
                                            softWrap: true,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            LocaleKeys.editions_lowercase.tr(),
                                            softWrap: true,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          )
                                        ],
                                      )
                                    : const SizedBox(),
                                const SizedBox(width: 10),
                                (pagesMedian != null)
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '$pagesMedian',
                                            softWrap: true,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            LocaleKeys.pages_lowercase.tr(),
                                            softWrap: true,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          )
                                        ],
                                      )
                                    : const SizedBox(),
                                const SizedBox(width: 10),
                                (firstPublishYear != null)
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '$firstPublishYear',
                                            softWrap: true,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            LocaleKeys.published_lowercase.tr(),
                                            softWrap: true,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          )
                                        ],
                                      )
                                    : const SizedBox(),
                              ],
                            ),
                            SizedBox(
                              height:
                                  ((editions != null && editions!.isNotEmpty) ||
                                          pagesMedian != null ||
                                          firstPublishYear != null)
                                      ? 10
                                      : 0,
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                children: [
                                  (editions != null && editions!.isNotEmpty)
                                      ? ElevatedButton(
                                          onPressed: onChooseEditionPressed,
                                          style: TextButton.styleFrom(
                                            elevation: 0,
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .secondary,
                                            foregroundColor: Theme.of(context)
                                                .colorScheme
                                                .onSecondary,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                      cornerRadius),
                                              side: BorderSide(
                                                // color: dividerColor,
                                                width: 1,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            LocaleKeys.choose_edition.tr(),
                                            style:
                                                const TextStyle(fontSize: 12),
                                          ),
                                        )
                                      : const SizedBox(),
                                  Padding(
                                    padding: EdgeInsets.only(
                                      left: (editions != null &&
                                              editions!.isNotEmpty)
                                          ? 10
                                          : 0,
                                    ),
                                    child: ElevatedButton(
                                      onPressed: onAddBookPressed,
                                      style: ElevatedButton.styleFrom(
                                        elevation: 0,
                                        backgroundColor: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        foregroundColor: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              cornerRadius),
                                        ),
                                      ),
                                      child: Text(
                                        LocaleKeys.add_book.tr(),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
