import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/shelf_search.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/main.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/ui/barcode_scanner_screen/barcode_scanner_screen.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/common/keyboard_dismissable.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchController = TextEditingController();
  final _focus = FocusNode();

  // one subscription, not a new one at every letter
  late final _results = bookCubit.searchBooks;

  bool get _canScan => Platform.isAndroid || Platform.isIOS;

  // searched again when the text changes, not the cursor or selection
  String _searched = '';

  @override
  void initState() {
    // ready before the first letter is typed
    final books = bookCubit.allBooksNow;
    if (books != null) prepareShelfSearch(books, memos: BookMemos.texts);

    _searchController.addListener(() {
      final text = _searchController.text;
      if (text == _searched) return;
      _searched = text;
      bookCubit.getSearchBooks(text);
    });

    super.initState();
  }

  // the search isn't done again when books change after it's left
  @override
  void dispose() {
    bookCubit.getSearchBooks('');
    _searchController.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _clear() {
    _searchController.clear();
    // the keyboard can be closed while the field keeps the focus
    if (_focus.hasFocus) {
      SystemChannels.textInput.invokeMethod('TextInput.show');
    } else {
      _focus.requestFocus();
    }
  }

  // e.g. at a bookshop: is this book on the shelf already?
  Future<void> _scan() async {
    final isbn = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (isbn == null || !mounted) return;
    _searchController.text = isbn;
  }

  // not on the shelf: looked for in NDL Search to be added, by its ISBN
  // if one was typed or scanned. It's added as not read yet, e.g. bought
  // at the bookshop where it was scanned, whichever list was open.
  void _searchToAdd(String query) {
    const status = BookStatus.forLater;
    final format = context.read<DefaultBooksFormatCubit>().state;
    context
        .read<EditBookCubit>()
        .setBook(Book.empty(status: status, bookFormat: format));

    // full width or with hyphens and spaces too
    final isbn = isISBN(query) ? normalizeISBN(query) : null;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SearchOLScreen(
        status: status,
        isbn: isbn,
        query: isbn == null ? query.trim() : null,
      ),
    ));
  }

  void _open(Book book, String heroTag) {
    if (book.id == null) return;
    context.read<CurrentBookCubit>().setBook(book);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => BookScreen(heroTag: heroTag)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDismissible(
      child: Scaffold(
        appBar: AppBar(
          title: Text(LocaleKeys.search_in_books.tr()),
          actions: [
            if (_canScan)
              IconButton(
                tooltip: LocaleKeys.scan_barcode.tr(),
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: _scan,
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, value, _) => TextField(
                  controller: _searchController,
                  focusNode: _focus,
                  autofocus: true,
                  keyboardType: TextInputType.name,
                  maxLength: 99,
                  textInputAction: TextInputAction.search,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: LocaleKeys.shelf_search_hint.tr(),
                    counterText: '',
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide.none,
                    ),
                    suffixIcon: value.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: LocaleKeys.clear_field.tr(),
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: _clear,
                          ),
                  ),
                ),
              ),
            ),
            Expanded(
              // also when a conversion ends without changing the text
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, value, _) => _buildResults(context, value),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext context, TextEditingValue value) {
    return StreamBuilder<List<ShelfMatch>>(
      stream: _results,
      builder: (context, snapshot) {
        final query = value.text;
        final found = snapshot.data;
        // nothing to search for: spaces, or only symbols
        if (found == null || (shelfFold(query).isEmpty && !isISBN(query))) {
          return const SizedBox();
        }
        if (found.isEmpty) {
          // not while the text is still being converted (むらk)
          if (value.composing.isValid) return const SizedBox();
          return _buildNotFound(context, query);
        }
        return _buildFound(context, found, value);
      },
    );
  }

  Widget _buildFound(
      BuildContext context, List<ShelfMatch> found, TextEditingValue value) {
    final style = DiaryText(context);
    return ListView.builder(
      key: ValueKey(value.text),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: found.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    LocaleKeys.books_found.plural(found.length),
                    style: style.meta,
                  ),
                  if (!value.composing.isValid && !isISBN(value.text))
                    TextButton.icon(
                      icon: const Icon(Icons.travel_explore, size: 18),
                      label: Text(LocaleKeys.search_to_add.tr()),
                      onPressed: () => _searchToAdd(value.text),
                    ),
                ]),
          );
        }
        final match = found[index - 1];
        final heroTag = 'search_${match.book.id}_$index';
        final card = BookCardList(
          book: match.book,
          heroTag: heroTag,
          addBottomPadding: false,
          onPressed: () => _open(match.book, heroTag),
        );
        final snippet = match.snippet;
        if (snippet == null) return card;

        // found in the notes: where, as the card doesn't show them
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            card,
            Padding(
              // under the words of the card, beside its cover
              padding: const EdgeInsets.fromLTRB(115, 0, 20, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.notes,
                    size: 16,
                    color: style.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      snippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: style.meta,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNotFound(BuildContext context, String query) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        Text(
          LocaleKeys.not_on_shelf.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.travel_explore),
            label: Text(LocaleKeys.search_to_add.tr()),
            onPressed: () => _searchToAdd(query),
          ),
        ),
      ],
    );
  }
}
