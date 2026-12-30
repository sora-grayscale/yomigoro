import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';

class SimiliarBooksScreen extends StatefulWidget {
  const SimiliarBooksScreen({
    super.key,
    this.tag,
    this.author,
    this.publisher,
    this.label,
  });

  final String? tag;
  final String? author;
  final String? publisher;

  // e.g. "ジャンプ・コミックス"
  final String? label;

  @override
  State<SimiliarBooksScreen> createState() => _SimiliarBooksScreenState();
}

class _SimiliarBooksScreenState extends State<SimiliarBooksScreen> {
  // e.g. "ジャンプ・コミックス" and "ジャンプコミックス" are the same label
  late final Stream<List<Book>> _booksWithSameLabel = bookCubit.allBooks.map(
    (books) => books
        .where((e) => _labelKey(e.label) == _labelKey(widget.label))
        .toList(),
  );

  // however the name is written, and with others or not
  late final Stream<List<Book>> _booksOfAuthor = bookCubit.allBooks.map((all) {
    final books =
        all.where((e) => !e.deleted && isBy(e, widget.author!)).toList();
    // the volumes of a series in order
    final keys = titleSortKeys(books, false);
    return books..sort((a, b) => keys[a]!.compareTo(keys[b]!));
  });

  // of this screen alone: another of them can be open over it
  late final Stream<List<Book>> _booksWithSameTag = bookCubit.allBooks
      .map((all) => _byYear(all.where((e) => hasTag(e, widget.tag!))));

  late final Stream<List<Book>> _booksWithSamePublisher =
      bookCubit.allBooks.map((all) {
    final name = normalizeForSearch(widget.publisher!);
    return _byYear(all.where((e) =>
        e.publisher != null && normalizeForSearch(e.publisher!) == name));
  });

  // those of no year first, then as they were added
  static List<Book> _byYear(Iterable<Book> books) =>
      books.where((e) => !e.deleted).toList()
        ..sort((a, b) {
          final byYear =
              (a.publicationYear ?? -1).compareTo(b.publicationYear ?? -1);
          return byYear != 0 ? byYear : (a.id ?? 0).compareTo(b.id ?? 0);
        });

  String _labelKey(String? label) =>
      label != null ? kanaFold(normalizeForSearch(label)) : '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            widget.tag != null
                ? const SizedBox()
                : widget.author != null
                    ? Text(
                        '${LocaleKeys.author.tr()}: ',
                        style: const TextStyle(fontSize: 18),
                      )
                    : widget.publisher != null
                        ? Text(
                            '${LocaleKeys.publisher.tr()}: ',
                            style: const TextStyle(fontSize: 18),
                          )
                        : widget.label != null
                            ? Text(
                                '${LocaleKeys.label.tr()}: ',
                                style: const TextStyle(fontSize: 18),
                              )
                            : const SizedBox(),
            widget.tag != null
                ? _buildTag(widget.tag!)
                : widget.author != null
                    ? Flexible(
                        child: Text(
                          widget.author!,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    : widget.publisher != null || widget.label != null
                        ? Flexible(
                            child: Text(
                              widget.publisher ?? widget.label!,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : const SizedBox(),
          ],
        ),
      ),
      body: StreamBuilder(
          stream: widget.tag != null
              ? _booksWithSameTag
              : widget.author != null
                  ? _booksOfAuthor
                  : widget.label != null
                      ? _booksWithSameLabel
                      : _booksWithSamePublisher,
          builder: (context, AsyncSnapshot<List<Book>?> snapshot) {
            if (snapshot.hasData) {
              return BlocBuilder<DisplayCubit, DisplayState>(
                builder: (context, displayState) {
                  if (displayState.type == DisplayType.grid ||
                      displayState.type == DisplayType.detailedGrid) {
                    return BooksGrid(
                      books: snapshot.data!,
                      listNumber: 6,
                      allBooksCount: snapshot.data!.length,
                      gridType: displayState.type,
                      gridSize: displayState.gridSize,
                      titleOverCover: displayState.showTitleOverCover,
                      // the bar to act on selected books is only on the
                      // home screen
                      enableSelection: false,
                    );
                  }

                  return BooksList(
                    books: snapshot.data!,
                    listNumber: 6,
                    selectedTag: widget.tag,
                    enableSelection: false,
                  );
                },
              );
            } else if (snapshot.hasError) {
              return Text(
                snapshot.error.toString(),
              );
            } else {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }
          }),
    );
  }

  Widget _buildTag(String tag) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: FilterChip(
        label: Text(
          tag,
          overflow: TextOverflow.ellipsis,
          softWrap: true,
          maxLines: 1,
        ),
        clipBehavior: Clip.none,
        onSelected: (_) {},
      ),
    );
  }
}
