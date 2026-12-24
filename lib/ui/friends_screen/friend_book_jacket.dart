import 'dart:io';

import 'package:flutter/material.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';

/// The covers of my books by ISBN. A friend's book shows a cover only
/// when I have the same book: fetching one would tell cover services
/// what my friends read.
class LibraryCovers {
  LibraryCovers._(Iterable<Book> books) {
    for (final book in books) {
      final isbn = book.isbn;
      if (book.deleted || isbn == null || isbn.isEmpty) continue;
      (_byIsbn[normalizeISBN(isbn) ?? isbn] ??= []).add(book);
    }
  }

  /// The same for the same list: the screen is built again on every
  /// change of the sync and the friends
  factory LibraryCovers(List<Book> books) =>
      _cache[books] ??= LibraryCovers._(books);

  static final _cache = Expando<LibraryCovers>();

  static final empty = LibraryCovers._(const []);

  final _byIsbn = <String, List<Book>>{};
  final _files = <String, File?>{};

  File? coverOf(CardBook book) {
    final isbn = book.isbn;
    if (isbn == null) return null;
    final mine = _byIsbn[isbn];
    if (mine == null) return null;
    // of two copies of a book, the one that has a cover
    return _files.putIfAbsent(isbn, () {
      for (final book in mine) {
        final file = book.getCoverFile();
        if (file != null) return file;
      }
      return null;
    });
  }
}

/// A cover of a friend's book: mine of the same book, or one made of its
/// title
class FriendBookJacket extends StatelessWidget {
  const FriendBookJacket({
    super.key,
    required this.book,
    required this.covers,
    this.width = 40,
    this.marked = false,
  });

  final CardBook book;
  final LibraryCovers covers;
  final double width;

  /// Whether a mark is over its top, which a made title is kept clear of
  final bool marked;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.5;
    final cover = covers.coverOf(book);
    final made = TitleCover(
      title: book.title,
      // the volume first, books of a series differ by it alone
      foot: [
        if (book.subtitle?.isNotEmpty == true) book.subtitle!,
        if (book.author.isNotEmpty) book.author,
      ].join(' · '),
      top: marked ? 24 : 0,
    );

    // the title is told beside every one of them
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(diaryCoverRadius),
          child: cover == null
              ? made
              : Image.file(
                  cover,
                  fit: BoxFit.cover,
                  // not decoded at the size of the photo
                  cacheWidth:
                      (width * MediaQuery.devicePixelRatioOf(context)).round(),
                  errorBuilder: (_, __, ___) => made,
                ),
        ),
      ),
    );
  }
}
