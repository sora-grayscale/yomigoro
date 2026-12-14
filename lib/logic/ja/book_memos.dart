import 'package:flutter/foundation.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/resources/repository.dart';

/// The notes on books (読書メモ), loaded with [load] and kept up to date
class BookMemos {
  BookMemos._();

  static Repository? _repository;
  static Repository get _repo => _repository ??= Repository();

  @visibleForTesting
  static set repository(Repository repository) => _repository = repository;

  /// All of them, by book, each book's in order (see [BookMemo.compare])
  static final byBook = ValueNotifier<Map<int, List<BookMemo>>>(const {});

  // the text of each book's memos, for the shelf search: the same string
  // while they don't change, so the search doesn't fold them again
  static Map<int, String> _texts = const {};
  static Map<int, String> get texts => _texts;

  // a load answered late isn't shown over the one after it
  static int _loads = 0;

  static Future<void> load() async {
    final load = ++_loads;
    final memos = await _repo.getMemos();
    if (load == _loads) _set(memos);
  }

  static void _set(List<BookMemo> memos) {
    final grouped = <int, List<BookMemo>>{};
    for (final memo in memos) {
      (grouped[memo.bookId] ??= []).add(memo);
    }
    for (final list in grouped.values) {
      list.sort(BookMemo.compare);
    }
    final old = _texts;
    _texts = {
      for (final entry in grouped.entries)
        entry.key: _sameOr(old[entry.key], textOf(entry.value)),
    };
    byBook.value = grouped;
  }

  static String _sameOr(String? old, String text) =>
      old != null && old == text ? old : text;

  /// The memos as searched, one on each line: their text only, so a page
  /// number isn't found when a volume or a year is searched
  static String textOf(List<BookMemo> memos) =>
      [for (final memo in memos) memo.text.replaceAll('\n', ' ')].join('\n');

  static List<BookMemo> of(int? bookId) =>
      bookId == null ? const [] : byBook.value[bookId] ?? const [];

  static Future<void> save(BookMemo memo) async {
    await _repo.saveMemo(memo);
    await load();
  }

  static Future<void> delete(BookMemo memo) async {
    final id = memo.id;
    if (id == null) return;
    await _repo.deleteMemo(id);
    await load();
  }

  /// A memo deleted, put back as it was, unless its book is gone too
  static Future<void> restore(BookMemo memo) async {
    if (await _repo.getBook(memo.bookId) == null) return;
    await save(memo.copyWith());
  }
}
