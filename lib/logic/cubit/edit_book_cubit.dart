import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_time.dart';

class EditBookCubit extends Cubit<Book> {
  EditBookCubit() : super(Book.empty());

  setBook(Book book) => emit(book);

  void updateBook(Uint8List? cover, BuildContext context) {
    if (state.id == null) return;

    bookCubit.updateBook(state, cover: cover, context: context);
  }

  Future<int> addNewBook(Uint8List? cover) async {
    final book = state;
    final bookID = await bookCubit.addBook(book, cover: cover);
    BookCubit.added.value = book.copyWith(id: bookID);

    return bookID;
  }

  /// 積読 is a book I have: choosing it again for a wanted book means it
  /// was bought
  void setStatus(BookStatus status) {
    final book = state.copyWith(status: status);
    if (hasTag(book, wantTag)) {
      book.tags = tagsWith(book, wantTag, added: false);
    }
    // the page read is of the reading in progress
    if (status == BookStatus.read || status == BookStatus.forLater) {
      book.currentPage = null;
    }
    book.readings = _readingsFor(book, status);
    emit(book);
  }

  // the user set or removed dates of the book being added: they're kept
  bool _datesTouched = false;

  /// A new book that's read or being read is so from today, unless its
  /// dates are set: the year's books are counted by the day they're read.
  /// Called when the add screen opens.
  /// A duplicate, which has no dates, isn't given any by [fill] false.
  void setTodayForNewBook({bool fill = true}) {
    _datesTouched = false;
    if (!fill) return;
    final book = state.copyWith();
    book.readings = _readingsFor(book, book.status);
    emit(book);
  }

  List<Reading> _readingsFor(Book book, BookStatus status) {
    if (book.id != null || _datesTouched) return book.readings;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final readings = book.readings;

    // no dates, or only the ones set here (a duplicate keeps its own)
    final untouched = readings.isEmpty ||
        (readings.length == 1 &&
            readings.first.customReadingTime == null &&
            ((readings.first.startDate == null &&
                    readings.first.finishDate == today) ||
                (readings.first.startDate == today &&
                    readings.first.finishDate == null)));
    if (!untouched) return readings;

    switch (status) {
      case BookStatus.read:
        return [Reading(finishDate: today)];
      case BookStatus.inProgress:
        return [Reading(startDate: today)];
      default:
        return [];
    }
  }

  /// A book I want and don't have yet: for later, with the ほしい tag
  void setWanted() {
    final book = state.copyWith(status: BookStatus.forLater);
    book.tags = tagsWith(state, wantTag, added: true);
    book.currentPage = null;
    book.readings = _readingsFor(book, BookStatus.forLater);
    emit(book);
  }

  void setRating(double rating) {
    emit(state.copyWith(rating: (rating * 10).toInt()));
  }

  void setBookFormat(BookFormat bookFormat) {
    emit(state.copyWith(bookFormat: bookFormat));
  }

  void setTitle(String title) {
    final book = state.copyWith(title: title);
    // the reading from NDL Search or openBD is of the old title
    if (title.trim() != state.title.trim()) book.titleReading = null;
    emit(book);
  }

  void setSubtitle(String subtitle) {
    final book = state.copyWith();
    book.subtitle = subtitle.isNotEmpty ? subtitle : null;
    emit(book);
  }

  void setAuthor(String author) {
    final book = state.copyWith(author: author);
    // the reading from NDL Search or openBD is of the old author
    if (author.trim() != state.author.trim()) book.authorReading = null;
    emit(book);
  }

  void setPages(String pages) {
    final book = state.copyWith();
    book.pages = pages.isEmpty ? null : int.parse(pages);
    emit(book);
  }

  void setDescription(String description) {
    final book = state.copyWith();
    book.description = description.isNotEmpty ? description : null;
    emit(book);
  }

  void setISBN(String isbn) {
    final book = state.copyWith();
    book.isbn = isbn.isNotEmpty ? isbn : null;
    // the codes were of another book
    if (book.isbn != state.isbn) book.classification = null;
    emit(book);
  }

  void setOLWorkId(String olWorkId) {
    final book = state.copyWith();
    book.olWorkId = olWorkId.isNotEmpty ? olWorkId.toUpperCase() : null;
    emit(book);
  }

  void setOLEditionId(String olEditionId) {
    final book = state.copyWith();
    book.olEditionId =
        olEditionId.isNotEmpty ? olEditionId.toUpperCase() : null;
    emit(book);
  }

  // the series set by hand, empty for the one found in the title
  void setSeriesName(String name) {
    emit(state.withSeries(name: name, volume: state.seriesVolume));
  }

  void setSeriesVolume(String volume) {
    emit(state.withSeries(
      name: state.seriesName,
      volume: double.tryParse(volume.trim()),
    ));
  }

  void setPublisher(String publisher) {
    final book = state.copyWith();
    book.publisher = publisher.isNotEmpty ? publisher : null;
    emit(book);
  }

  void setPublicationYear(String publicationYear) {
    final book = state.copyWith();
    book.publicationYear =
        publicationYear.isEmpty ? null : int.tryParse(publicationYear);

    emit(book);
  }

  void setOriginalPublicationYear(String originalPublicationYear) {
    final book = state.copyWith();
    book.originalPublicationYear = originalPublicationYear.isEmpty
        ? null
        : int.tryParse(originalPublicationYear);

    emit(book);
  }

  void setMyReview(String myReview) {
    final book = state.copyWith();
    book.myReview = myReview.isNotEmpty ? myReview : null;

    emit(book);
  }

  void setNotes(String notes) {
    final book = state.copyWith();
    book.notes = notes.isNotEmpty ? notes : null;

    emit(book);
  }

  void setBlurHash(String? blurHash) {
    final book = state.copyWith();
    book.blurHash = blurHash;

    emit(book);
  }

  void setHasCover(bool hasCover) {
    final book = state.copyWith();
    book.hasCover = hasCover;

    emit(book);
  }

  void addNewTag(String tag) {
    // Remove space at the end of the string if exists
    if (tag.substring(tag.length - 1) == ' ') {
      tag = tag.substring(0, tag.length - 1);
    }

    // Remove illegal characters
    tag = tag.replaceAll('|', ''); //TODO: add same for @ in all needed places

    List<String> tags = state.tags == null ? [] : state.tags!.split('|||||');

    if (tags.contains(tag)) return;
    tags.add(tag);

    final book = state.copyWith();
    book.tags = tags.join('|||||');

    emit(book);
  }

  void removeTag(String tag) {
    List<String> tags = state.tags == null ? [] : state.tags!.split('|||||');

    if (!tags.contains(tag)) return;
    tags.remove(tag);

    final book = state.copyWith();
    book.tags = tags.isEmpty ? null : tags.join('|||||');

    emit(book);
  }

  // the readings are copied, not changed in place: they're shared with the
  // book as it's shown and saved until the edit is saved
  List<Reading> _copyOfReadings() => [
        for (final r in state.readings)
          Reading(
            startDate: r.startDate,
            finishDate: r.finishDate,
            customReadingTime: r.customReadingTime,
          ),
      ];

  void _setReadings(List<Reading> readings) {
    _datesTouched = true;
    final book = state.copyWith();
    book.readings = readings;
    emit(book);
  }

  void addNewReading(Reading reading) =>
      _setReadings(_copyOfReadings()..add(reading));

  void removeReading(int index) =>
      _setReadings(_copyOfReadings()..removeAt(index));

  void setReadingStartDate(DateTime? startDate, int index) =>
      _setReadings(_copyOfReadings()..[index].startDate = startDate);

  void setReadingFinishDate(DateTime? finishDate, int index) =>
      _setReadings(_copyOfReadings()..[index].finishDate = finishDate);

  void setCustomReadingTime(ReadingTime? readingTime, int index) =>
      _setReadings(_copyOfReadings()..[index].customReadingTime = readingTime);
}

class EditBookCoverCubit extends Cubit<Uint8List?> {
  EditBookCoverCubit() : super(null);

  setCover(Uint8List? cover) {
    imageCache.clear();

    emit(cover);
  }

  deleteCover(int? bookID) async {
    if (bookID == null) return;

    emit(null);

    final coverExists = await File(
      '${appDocumentsDirectory.path}/$bookID.jpg',
    ).exists();

    if (coverExists) {
      await File(
        '${appDocumentsDirectory.path}/$bookID.jpg',
      ).delete();
    }
  }
}
