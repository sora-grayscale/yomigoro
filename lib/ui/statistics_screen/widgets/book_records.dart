import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// A book that stands out: the longest, read in the fewest days
class BookRecord {
  const BookRecord(this.label, this.value, this.book);

  final String label;
  final String value;
  final Book book;
}

/// The covers of the books that stand out, side by side
class BookRecords extends StatelessWidget {
  const BookRecords(this.records, {super.key, required this.heroTag});

  final List<BookRecord> records;

  /// Tells the covers of a year from those of the others
  final String heroTag;

  Future<void> _open(BuildContext context, Book shown, String tag) async {
    // the statistics can have a copy of the book with only its finished
    // readings: the book itself is opened, as it's edited there
    final book = await bookCubit.repository.getBook(shown.id!);
    if (book == null || !context.mounted) return;
    context.read<CurrentBookCubit>().setBook(book);

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => BookScreen(heroTag: tag)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    const gap = 12.0;
    return LayoutBuilder(builder: (context, constraints) {
      // on a wide screen the covers stay small
      final needed = MediaQuery.textScalerOf(context).scale(1) * 60;
      final columns = constraints.maxWidth >= needed * 4 + gap * 3 ? 4 : 2;
      final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
          .floorToDouble()
          .clamp(0.0, 132.0);

      Widget record(int i) {
        final record = records[i];
        final tag = '$heroTag-$i-${record.book.id}';
        final open = record.book.id == null
            ? null
            : () => _open(context, record.book, tag);
        return SizedBox(
          width: width,
          child: Semantics(
            container: true,
            button: open != null,
            label: '${record.label}、${BookCover.label(record.book)}、'
                '${record.value}',
            onTap: open,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 2 / 3,
                    child: BookCover(book: record.book, heroTag: tag),
                  ),
                  const SizedBox(height: 6),
                  if (record.value.isNotEmpty)
                    Text(record.value, style: style.caption),
                  Text(record.label, style: style.meta),
                ],
              ),
            ),
          ),
        );
      }

      return Wrap(
        spacing: gap,
        runSpacing: 16,
        children: [for (var i = 0; i < records.length; i++) record(i)],
      );
    });
  }
}
