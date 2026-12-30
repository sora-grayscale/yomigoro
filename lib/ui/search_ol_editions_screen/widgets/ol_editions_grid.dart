import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/ol_edition_result.dart';
import 'package:openreads/resources/open_library_service.dart';
import 'package:openreads/ui/search_ol_editions_screen/widgets/widgets.dart';

class OLEditionsGrid extends StatefulWidget {
  const OLEditionsGrid({
    super.key,
    required this.editions,
    required this.saveEdition,
    required this.onlyEditionsWithCovers,
    this.getEdition,
  });

  final List<String> editions;
  final bool onlyEditionsWithCovers;

  final Function({
    required OLEditionResult result,
    required int? cover,
    String? work,
  }) saveEdition;

  /// Replaced in tests
  final Future<OLEditionResult> Function(String key)? getEdition;

  @override
  State<OLEditionsGrid> createState() => _OLEditionsGridState();
}

class _OLEditionsGridState extends State<OLEditionsGrid> {
  // the first edition not looked at yet
  int _next = 0;

  // a page is one edition, and its key where to look for it from
  late final _pagingController = PagingController<int, OLEditionResult>(
    fetchPage: _fetchPage,
    getNextPageKey: (state) => state.keys == null
        ? 0
        : _next < widget.editions.length
            ? _next
            : null,
  );

  // an error is shown with a button to go on from the edition it was at
  Future<List<OLEditionResult>> _fetchPage(int pageKey) async {
    for (var index = pageKey; index < widget.editions.length; index++) {
      _next = index;
      final edition = await _getEdition(widget.editions[index]);
      _next = index + 1;
      if (!widget.onlyEditionsWithCovers ||
          (edition.covers?.isNotEmpty ?? false)) {
        return [edition];
      }
      if (!mounted) break;
    }
    return [];
  }

  Future<OLEditionResult> _getEdition(String key) async {
    try {
      return await (widget.getEdition ?? OpenLibraryService().getEdition)(key)
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      // the list shows only exceptions, not errors of an odd answer
      throw Exception('The edition could not be loaded: $error');
    }
  }

  Widget _buildError({required VoidCallback onRetry}) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              LocaleKeys.editions_load_failed.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 15),
            FilledButton.tonal(
              onPressed: onRetry,
              child: Text(LocaleKeys.try_again.tr()),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Scrollbar(
        child: PagingListener(
          controller: _pagingController,
          builder: (context, state, fetchNextPage) =>
              PagedGridView<int, OLEditionResult>(
            state: state,
            fetchNextPage: fetchNextPage,
            padding: const EdgeInsets.all(10.0),
            showNewPageProgressIndicatorAsGridChild: false,
            showNewPageErrorIndicatorAsGridChild: false,
            showNoMoreItemsIndicatorAsGridChild: false,
            builderDelegate: PagedChildBuilderDelegate<OLEditionResult>(
              invisibleItemsThreshold: 12,
              firstPageProgressIndicatorBuilder: (_) => Center(
                child: Platform.isIOS
                    ? CupertinoActivityIndicator(
                        radius: 20,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : LoadingAnimationWidget.staggeredDotsWave(
                        color: Theme.of(context).colorScheme.primary,
                        size: 50,
                      ),
              ),
              firstPageErrorIndicatorBuilder: (_) =>
                  _buildError(onRetry: _pagingController.refresh),
              newPageErrorIndicatorBuilder: (_) =>
                  _buildError(onRetry: _pagingController.fetchNextPage),
              noItemsFoundIndicatorBuilder: (_) => Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  LocaleKeys.no_search_results.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
              newPageProgressIndicatorBuilder: (_) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Platform.isIOS
                      ? CupertinoActivityIndicator(
                          radius: 20,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : LoadingAnimationWidget.staggeredDotsWave(
                          color: Theme.of(context).colorScheme.primary,
                          size: 50,
                        ),
                ),
              ),
              itemBuilder: (context, item, index) => BookCardOLEdition(
                publishers: item.publishers,
                publicationDate: item.publishDate,
                title: item.title ?? '',
                pages: item.numberOfPages,
                cover: item.covers != null && item.covers!.isNotEmpty
                    ? item.covers![0]
                    : null,
                onPressed: () => widget.saveEdition(
                  result: item,
                  cover: item.covers != null && item.covers!.isNotEmpty
                      ? item.covers![0]
                      : null,
                  work: item.works != null && item.works!.isNotEmpty
                      ? item.works![0].key
                      : null,
                ),
              ),
            ),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              childAspectRatio: 5 / 8.0,
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              mainAxisExtent: 225,
            ),
          ),
        ),
      ),
    );
  }
}
