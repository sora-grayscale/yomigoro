import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';

/// A read-only snapshot. Reuse the shelf's real cards without subscribing
/// to the database or allowing a preview tap to edit a book.
class DisplayPreview extends StatelessWidget {
  const DisplayPreview({super.key, required this.library, required this.state});

  final List<Book> library;
  final DisplayState state;

  List<Book> _sample(BuildContext context) {
    final candidates = library
        .take(50)
        .where((book) =>
            !book.deleted &&
            !hasTag(book, privateTag) &&
            !hasTag(book, wantTag))
        .toList();
    if (candidates.isNotEmpty) {
      return [
        ...candidates.where((b) => b.hasCover),
        ...candidates.where((b) => !b.hasCover),
      ].take(8).toList();
    }
    final ja = Localizations.localeOf(context).languageCode == 'ja';
    final examples = ja
        ? const {
            '銀河鉄道の夜': '宮沢 賢治',
            'こころ': '夏目 漱石',
            '羅生門': '芥川 龍之介',
            '雪国': '川端 康成'
          }
        : const {
            'Pride and Prejudice': 'Jane Austen',
            'Jane Eyre': 'Charlotte Brontë',
            'Moby-Dick': 'Herman Melville',
            'Frankenstein': 'Mary Shelley'
          };
    var id = 0;
    return [
      for (final e in examples.entries)
        Book(
            id: --id,
            title: e.key,
            author: e.value,
            status: BookStatus.forLater,
            readings: [],
            tags: ja ? '小説' : 'Fiction',
            dateAdded: DateTime(2000),
            dateModified: DateTime(2000)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final books = _sample(context);
    final grid = state.type == DisplayType.grid ||
        state.type == DisplayType.detailedGrid;
    final shelf = grid
        ? BooksGrid(
            books: books,
            listNumber: -1,
            allBooksCount: books.length,
            gridType: state.type,
            gridSize: state.gridSize,
            titleOverCover: state.showTitleOverCover,
            enableSelection: false,
          )
        : BooksList(
            books: books,
            listNumber: -1,
            allBooksCount: books.length,
            enableSelection: false,
          );
    final preview = BlocProvider(
      create: (_) => SelectedBooksCubit(),
      child: PrimaryScrollController.none(
          child: HeroMode(enabled: false, child: shelf)),
    );
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(LocaleKeys.shelf_preview.tr(),
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: theme.colorScheme.primary))),
        SizedBox(
          height: 220,
          child: ExcludeSemantics(
            child: ExcludeFocus(
              child: IgnorePointer(
                child: grid ? _gridPreview(context, preview) : preview,
              ),
            ),
          ),
        ),
      ]),
    );
  }

  /// Fit a whole row, even with two large covers. Keep the controls in
  /// place while dragging the column count slider.
  Widget _gridPreview(BuildContext context, Widget preview) {
    final header = state.showNumberOfBooks
        ? 22 + MediaQuery.textScalerOf(context).scale(13) * 1.5
        : 28.0;
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      final across = BooksGrid.across(context, state.gridSize,
          titlesUnder: state.type == DisplayType.detailedGrid &&
              !state.showTitleOverCover);
      final cell = (width - 16 - 4 * (across - 1)) / across;
      final height = header +
          (state.type == DisplayType.detailedGrid
              ? BookCardGridDetailed.extent(context, cell,
                  titleOverCover: state.showTitleOverCover)
              : cell * 1.5);
      return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(width: width, height: height, child: preview));
    });
  }
}
