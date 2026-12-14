import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/model/book.dart';

class CurrentBookCubit extends Cubit<Book> {
  CurrentBookCubit() : super(Book.empty()) {
    // a cover got after the book was saved: the book shown has it, and
    // isn't saved again without it
    _covers = CoverFetcher.covered.listen((book) {
      if (book.id != null && book.id == state.id) {
        emit(state.copyWith(hasCover: true, blurHash: book.blurHash));
      }
    });
  }

  late final StreamSubscription<Book> _covers;

  setBook(Book book) => emit(book);

  @override
  Future<void> close() {
    _covers.cancel();
    return super.close();
  }
}
